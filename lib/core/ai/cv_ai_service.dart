import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/providers.dart';
import '../domain/document_entity.dart';
import '../domain/profile_models.dart';
import 'cv_ai_models.dart';
import 'cv_ai_prompts.dart';
import 'job_match_models.dart';

final cvAiProvider = Provider<CvAiService>((ref) {
  final config = ref.watch(appConfigProvider);
  final ai = CvAiService(
    endpoint: Uri.parse(config.shareBaseUrl).resolve('/api/cv-ai'),
    accessToken: () async {
      if (!config.isSupabaseConfigured) {
        throw const CvAiFailure('sign_in_required');
      }
      final auth = Supabase.instance.client.auth;
      var session = auth.currentSession;
      if (session != null && session.isExpired) {
        session = (await auth.refreshSession()).session;
      }
      return session?.accessToken;
    },
  );
  ref.onDispose(ai.dispose);
  return ai;
});

/// Both assistant surfaces use the authenticated server gateway. The Gemini
/// credential is never downloaded, persisted or included in the app bundle.
class CvAiService extends ChangeNotifier {
  CvAiService({this._endpoint, this._accessToken, http.Client? client})
    : _client = client ?? http.Client();

  final Uri? _endpoint;
  final Future<String?> Function()? _accessToken;
  final http.Client _client;
  Completer<void>? _abort;
  bool generating = false, _disposed = false;
  bool get ready => _endpoint != null && _accessToken != null;
  bool get busy => generating;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<Map<String, dynamic>> _generate(
    String mode,
    String prompt,
    Map<String, dynamic> format,
  ) async {
    if (!ready || busy) throw const CvAiFailure('not_ready');
    if (prompt.length > 100000) throw const CvAiFailure('context_size');
    final abort = Completer<void>();
    _abort = abort;
    generating = true;
    _notify();
    final timer = Timer(const Duration(seconds: 70), () {
      if (!abort.isCompleted) abort.complete();
    });
    try {
      final token = await _accessToken!();
      if (token == null || token.isEmpty) {
        throw const CvAiFailure('sign_in_required');
      }
      if (abort.isCompleted || _disposed) throw const CvAiFailure('cancelled');
      final request =
          http.AbortableRequest('POST', _endpoint!, abortTrigger: abort.future)
            ..headers.addAll({
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            })
            ..body = jsonEncode({
              'mode': mode,
              'prompt': prompt,
              'schema': format['json_schema']['schema'],
            });
      final response = await http.Response.fromStream(
        await _client.send(request),
      );
      if (abort.isCompleted || _disposed) throw const CvAiFailure('cancelled');
      Map<String, dynamic> body;
      try {
        body =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      } catch (_) {
        throw const CvAiFailure('service_unavailable');
      }
      if (response.statusCode != 200) {
        const errors = {
          'not_configured',
          'rate_limited',
          'provider_timeout',
          'provider_busy',
          'provider_configuration',
          'provider_request_rejected',
          'invalid_response',
          'context_size',
        };
        throw CvAiFailure(
          response.statusCode == 401
              ? 'sign_in_required'
              : errors.contains(body['error'])
              ? body['error'] as String
              : 'service_unavailable',
        );
      }
      if (body['result'] is! Map) throw const CvAiFailure('invalid_response');
      return Map<String, dynamic>.from(body['result'] as Map);
    } on CvAiFailure {
      rethrow;
    } on http.RequestAbortedException {
      throw const CvAiFailure('cancelled');
    } catch (_) {
      throw const CvAiFailure('network_error');
    } finally {
      timer.cancel();
      if (identical(_abort, abort)) _abort = null;
      generating = false;
      _notify();
    }
  }

  Future<String> guide(
    String request, {
    required String language,
    CvDocument? document,
    UserProfile? profile,
    String discussion = '',
  }) async {
    if (request.trim().isEmpty || request.length > 2000) {
      throw const CvAiFailure('request_size');
    }
    final facts = document != null && profile != null
        ? jobMatchCvContext(document, profile)
        : null;
    final decoded = await _generate('edit', '''$appAssistantGuide
Read-only guidance. Set changes=[] and inScope=true only for app-related requests.
Reply in ${language == 'ar' ? 'Arabic' : 'English'} unless asked for a different language.
Give up to three prioritized improvements or short steps. If no CV is attached, give app guidance only. Ask the user to select a CV before personalized feedback.
When there are CV facts, copy one relevant excerpt (up to 160 characters) VERBATIM from one visible CV value into evidence. Keep the original spelling and language. Base your reply on this excerpt. Give a suggested CV sentence or portfolio caption, not product development advice. If there are no facts use evidence="".
If the request is unrelated to the app, set inScope=false and changes=[].
SELECTED CV: ${jsonEncode(facts)}
PREVIOUS DISCUSSION (reference only): ${jsonEncode(discussion)}
USER REQUEST: ${jsonEncode(request)}''', guidanceFormat);
    if (decoded['inScope'] == false) throw const CvAiFailure('app_only');
    final proposal = CvAiProposal.fromJson(decoded);
    if (decoded['inScope'] != true ||
        proposal.changes.isNotEmpty ||
        proposal.reply.trim().isEmpty) {
      throw const CvAiFailure('invalid_response');
    }
    final evidence = decoded['evidence'];
    if (evidence is! String || evidence.length > 200) {
      throw const CvAiFailure('invalid_response');
    }
    final values = facts == null ? const <String>[] : cvEvidenceFacts(facts);
    if (values.isEmpty) {
      if (evidence.isNotEmpty) throw const CvAiFailure('invalid_response');
      return proposal.reply.trim();
    }
    if (evidence.trim().isEmpty ||
        !values.any((fact) => fact.contains(evidence))) {
      throw const CvAiFailure('invalid_response');
    }
    final label = language == 'ar' ? 'من سيرتك' : 'From your CV';
    final reply = '$label: «$evidence»\n\n${proposal.reply.trim()}';
    if (reply.length > 6000) throw const CvAiFailure('invalid_response');
    return reply;
  }

  Future<CvAiProposal> suggest(
    UserProfile profile,
    CvAiScope scope,
    String request, {
    String? jobDescription,
    String? conversationContext,
  }) async {
    if (request.trim().isEmpty || request.length > 2000) {
      throw const CvAiFailure('request_size');
    }
    final decoded = await _generate(
      'edit',
      cvAiPrompt(
        profile,
        scope,
        request,
        jobDescription: jobDescription,
        conversationContext: conversationContext,
      ),
      cvAiResponseFormat(
        scope,
        request: request,
        allowAdditions: cvAiAllowsAdditions(request),
      ),
    );
    if (decoded['inScope'] == false) throw const CvAiFailure('app_only');
    if (decoded['inScope'] != true) throw const CvAiFailure('invalid_response');
    final proposal = CvAiProposal.fromJson(decoded);
    if (proposal.changes.any(
      (change) =>
          change.data.keys.any(
            (field) =>
                !cvAiAllowedFields(change.section, request).contains(field),
          ) ||
          change.action == 'add' && !cvAiAllowsAdditions(request) ||
          change.action == 'remove' && !cvAiAllowsRemoval(request),
    )) {
      throw const CvAiFailure('invalid_proposal');
    }
    if (jobDescription != null &&
        jobEditIntroducesUnverifiedFact(
          profile,
          jobDescription,
          request,
          proposal,
        )) {
      throw const CvAiFailure('invalid_proposal');
    }
    final updated = proposal.apply(profile, scope);
    if (proposal.changes.isNotEmpty &&
        jsonEncode(updated.toJson()) == jsonEncode(profile.toJson())) {
      throw const CvAiFailure('invalid_proposal');
    }
    return proposal;
  }

  Future<JobMatchAssessment> analyzeJob(
    CvDocument document,
    UserProfile profile,
    String jobDescription, {
    String language = 'en',
  }) async {
    if (jobDescription.trim().length < 20 || jobDescription.length > 12000) {
      throw const CvAiFailure('job_description_size');
    }
    final context = jobMatchCvContext(document, profile);
    final decoded = await _generate(
      'analyze',
      jobMatchPrompt(context, jobDescription, language),
      jobMatchResponseFormatFor(context, jobDescription),
    );
    return JobMatchAssessment.fromJson(
      decoded,
      jobDescription: jobDescription,
      cvContext: context,
      language: language,
    );
  }

  void cancel() {
    if (_abort case final abort? when !abort.isCompleted) abort.complete();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    _client.close();
    super.dispose();
  }
}
