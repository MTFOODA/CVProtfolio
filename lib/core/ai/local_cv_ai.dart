import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:llamadart/llamadart.dart';

import '../domain/profile_models.dart';
import 'cv_ai_models.dart';

final localCvAiProvider = Provider<LocalCvAi>((ref) {
  final ai = LocalCvAi();
  ref.onDispose(ai.dispose);
  return ai;
});

/// Only the model file is fetched. CV text is passed directly to an on-device
/// inference engine; there is no HTTP chat endpoint, API key or cloud fallback.
class LocalCvAi extends ChangeNotifier {
  static const modelUrl =
      'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/91cad51170dc346986eccefdc2dd33a9da36ead9/qwen2.5-1.5b-instruct-q4_k_m.gguf';
  static const modelSha256 =
      '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e';
  LlamaEngine? _engine;
  ModelDownloadCancelToken? _download;
  bool loading = false, generating = false, _disposed = false;
  double? progress;
  bool get ready => _engine != null;
  bool get busy => loading || generating;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    if (ready || busy) return;
    loading = true;
    progress = null;
    _download = ModelDownloadCancelToken();
    _notify();
    try {
      final engine = await LlamaEngine.load(
        LlamaModel(ModelSource.parse(modelUrl)),
        params: const LlamaCppModelParams(
          contextSize: 8192,
          batchSize: 128,
          microBatchSize: 64,
        ),
        download: ModelLoadOptions(
          cancelToken: _download,
          sha256: kIsWeb ? null : modelSha256,
        ),
        onProgress: (value) {
          progress = value.fraction;
          _notify();
        },
      );
      if (_disposed || _download!.isCancelled) {
        await engine.dispose();
        return;
      }
      _engine = engine;
    } catch (_) {
      if (!_disposed && !_download!.isCancelled) {
        throw const CvAiFailure('load_failed');
      }
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<CvAiProposal> suggest(
    UserProfile profile,
    CvAiScope scope,
    String request,
  ) async {
    final engine = _engine;
    if (engine == null || busy) throw const CvAiFailure('not_ready');
    if (request.trim().isEmpty || request.length > 2000) {
      throw const CvAiFailure('request_size');
    }
    generating = true;
    _notify();
    try {
      final prompt = cvAiPrompt(profile, scope, request);
      // Leave room for the model's chat template and a complete JSON reply.
      if ((await engine.tokenize(prompt)).length > 6500) {
        throw const CvAiFailure('context_size');
      }
      final raw = await engine
          .create(
            [LlamaChatMessage.fromText(role: LlamaChatRole.user, text: prompt)],
            params: const GenerationParams(
              maxTokens: 1100,
              temp: 0.4,
              seed: 42,
            ),
            responseFormat: cvAiResponseFormat(scope, request: request),
          )
          .text();
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const CvAiFailure('invalid_proposal');
      }
      final proposal = CvAiProposal.fromJson(decoded);
      final updated = proposal.apply(profile, scope);
      if (proposal.changes.isNotEmpty &&
          jsonEncode(updated.toJson()) == jsonEncode(profile.toJson())) {
        throw const CvAiFailure('invalid_proposal');
      }
      return proposal;
    } on CvAiFailure {
      rethrow;
    } catch (_) {
      throw const CvAiFailure('generation_failed');
    } finally {
      generating = false;
      _notify();
    }
  }

  void cancel() {
    _download?.cancel();
    _engine?.cancelGeneration();
  }

  Future<void> unload() async {
    if (busy) return;
    final engine = _engine;
    _engine = null;
    _notify();
    await engine?.dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    _engine?.dispose();
    super.dispose();
  }
}

Map<String, dynamic> cvAiResponseFormat(
  CvAiScope scope, {
  String request = '',
}) {
  final sections = scope.section == 'all' ? cvAiFields.keys : [scope.section];
  final canRemove = RegExp(
    r'\b(remove|delete|erase|clear)\b|احذف|أحذف|حذف|امسح|مسح|شيل|أزل|ازل',
    caseSensitive: false,
  ).hasMatch(request);
  return {
    'type': 'json_schema',
    'json_schema': {
      'schema': {
        'type': 'object',
        'required': ['reply', 'changes'],
        'additionalProperties': false,
        'properties': {
          'reply': {'type': 'string'},
          'changes': {
            'type': 'array',
            'maxItems': 6,
            'items': {
              'oneOf': [
                for (final section in sections)
                  {
                    'type': 'object',
                    'additionalProperties': false,
                    'required': [
                      'action',
                      'section',
                      'id',
                      if (section == 'custom_entries') 'parentId',
                      'data',
                    ],
                    'properties': {
                      'action': {
                        'enum': section == 'details'
                            ? ['update']
                            : _addingSkill(section, request)
                            ? ['add']
                            : ['add', 'update', if (canRemove) 'remove'],
                      },
                      'section': {'const': section},
                      'id': {'type': 'string'},
                      if (section == 'custom_entries')
                        'parentId': scope.parentId == null
                            ? {'type': 'string'}
                            : {'const': scope.parentId},
                      'data': _dataSchema(section, request),
                    },
                  },
              ],
            },
          },
        },
      },
    },
  };
}

bool _addingSkill(String section, String request) =>
    {'skills', 'languages'}.contains(section) &&
    RegExp(
      r'\badd\b|أضف|اضف|ضيف|زود',
      caseSensitive: false,
    ).hasMatch(request) &&
    !RegExp(
      r'\b(update|edit|rewrite|remove|delete)\b|عدّل|عدل|حسّن|حسن|احذف|امسح|شيل',
      caseSensitive: false,
    ).hasMatch(request);

Iterable<String> _allowedFields(String section, String request) =>
    cvAiFields[section]!.where(
      (field) =>
          field != 'proficiency' ||
          RegExp(
            r'proficien|level|native|fluent|beginner|intermediate|advanced|expert|مستوى|مستوي|مبتدئ|متوسط|متقدم|بطلاقة|لغة أم|لغة ام|[0-5]\s*/\s*5',
            caseSensitive: false,
          ).hasMatch(request),
    );

Map<String, dynamic> _dataSchema(String section, String request) => {
  'type': 'object',
  'additionalProperties': false,
  'properties': {
    for (final key in _allowedFields(section, request))
      key: switch (key) {
        'proficiency' => {'type': 'integer', 'minimum': 0, 'maximum': 5},
        'links' || 'additionalPhones' || 'technologies' || 'descriptions' => {
          'type': 'array',
          'items': {'type': 'string'},
        },
        'linkLabels' => {
          'type': 'object',
          'additionalProperties': {'type': 'string'},
        },
        'dateRange' => {
          'type': 'object',
          'additionalProperties': false,
          'properties': {
            'startIso': {
              'type': ['string', 'null'],
            },
            'endIso': {
              'type': ['string', 'null'],
            },
            'isCurrent': {'type': 'boolean'},
          },
        },
        'descriptionItems' => {
          'type': 'array',
          'items': {
            'type': 'object',
            'required': ['label', 'text'],
            'additionalProperties': false,
            'properties': {
              'label': {'type': 'string'},
              'text': {'type': 'string'},
            },
          },
        },
        'project' => _dataSchema('projects', request),
        'entries' => {
          'type': 'array',
          'items': _dataSchema('custom_entries', request),
        },
        _ => {'type': 'string'},
      },
  },
};

String cvAiPrompt(UserProfile profile, CvAiScope scope, String request) {
  final context = cvAiContext(profile);
  if (scope.section == 'custom_entries') {
    context.removeWhere((key, value) => key != 'custom_sections');
    context['custom_sections'] = (context['custom_sections'] as List)
        .where((s) => s['id'] == scope.parentId)
        .toList();
  } else if (scope.section != 'all') {
    context.removeWhere((key, value) => key != scope.section);
  }
  final allowed = scope.section == 'all' ? cvAiFields.keys : [scope.section];
  final example = switch (scope.section) {
    'details' => 'Example: old summary "I write code. I test apps." -> {"reply":"Rewritten professionally","changes":[{"action":"update","section":"details","id":"","data":{"summary":"Software developer focused on application development and testing."}}]}',
    'skills' => 'Example request "??? ????? Flutter": {"reply":"????? ????? ????? ?? ?????? ??? ???????? ???????","changes":[{"action":"add","section":"skills","id":"","data":{"name":"Flutter"}}]}',
    'projects' => 'Example request "Delete project with id demo": {"reply":"Remove the requested project","changes":[{"action":"remove","section":"projects","id":"demo","data":{}}]}',
    _ => 'Example update: {"reply":"Improved wording","changes":[{"action":"update","section":"projects","id":"EXISTING_ID","data":{"description":"Replacement text"}}]}',
  };
  return '''You are a CV editor. Perform the USER REQUEST on the CURRENT CV below.
Return only JSON: {"reply":"brief explanation or question in the user's language","changes":[...]}. No markdown.
Each change has action, section, id, data. action="add" creates a NEW entry with id="". action="update" changes an EXISTING entry using its EXACT id. action="remove" deletes an explicitly requested entry with data={}. Details always use update with id="".
When asked to improve/rewrite, write genuinely different professional wording. Do NOT copy the old text unchanged. Preserve its facts. Never invent employers, qualifications, dates, achievements or numbers. If facts are missing, ask a question in reply with changes=[].
For adding (???/???), use add and KEEP existing entries. For rewriting (????/????), use update. For deleting (????/????), use remove only on the requested entry. Include only the fields that change. Maximum 6 changes.
$example
SCOPE: ${jsonEncode(scope.toJson())}. Do not edit outside it. custom_entries changes must include parentId="${scope.parentId ?? ''}".
Allowed section/field names: ${jsonEncode({for (final key in allowed) key: _allowedFields(key, request).toList()})}
Dates use dateRange={"startIso":"YYYY-MM-DD","endIso":"YYYY-MM-DD","isCurrent":false}. descriptions/technologies/links are string arrays. descriptionItems=[{"label":"","text":""}]. proficiency is 0..5. Never change IDs, visibility, media or design.
CURRENT CV: ${jsonEncode(context)}
${RegExp(r'[\u0600-\u06ff]').hasMatch(request) ? 'اكتب reply باللغة العربية فقط. نفّذ طلب المستخدم التالي بدون تعديل أي بيانات أخرى.' : 'Write reply in English. Perform the request below without unrelated edits.'}
USER REQUEST: ${jsonEncode(request)}
JSON:''';
}
