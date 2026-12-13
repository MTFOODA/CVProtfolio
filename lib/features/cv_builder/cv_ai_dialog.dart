import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/cv_ai_models.dart';
import '../../core/ai/local_cv_ai.dart';
import '../../core/domain/profile_models.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/ui_text.dart';

class CvAiDialog extends ConsumerStatefulWidget {
  const CvAiDialog({
    super.key,
    required this.profile,
    required this.scope,
    required this.onApply,
  });
  final UserProfile profile;
  final CvAiScope scope;
  final ValueChanged<UserProfile> onApply;
  @override
  ConsumerState<CvAiDialog> createState() => _CvAiDialogState();
}

class _CvAiDialogState extends ConsumerState<CvAiDialog> {
  late final LocalCvAi _ai = ref.read(localCvAiProvider);
  final _request = TextEditingController();
  late UserProfile _profile = widget.profile;
  UserProfile? _undo;
  CvAiProposal? _proposal;
  String? _error;
  bool _wholeCv = false, _cancelled = false;
  CvAiScope get _scope => _wholeCv ? const CvAiScope('all') : widget.scope;
  @override
  void dispose() {
    if (_ai.busy) _ai.cancel();
    _request.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _error = null;
      _cancelled = false;
    });
    try {
      await action();
    } on CvAiFailure catch (e) {
      if (mounted && !_cancelled) {
        setState(
          () => _error = switch (e.code) {
            'context_size' => 'This section is too long. Work on a smaller section or shorten the request.',
            'load_failed' => 'Could not load the local model. Check free storage, memory and the download connection, then retry. No cloud service is used.',
            'request_size' => 'Write a request between 1 and 2000 characters.',
            _ => 'The local model could not produce a valid edit. Try one specific change at a time. Your CV has not changed.',
          },
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ai = _ai;
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) => PopScope(
        canPop: !ai.busy,
        child: Dialog(
          child: SizedBox(
            width: 720,
            height: MediaQuery.sizeOf(context).height * .88,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: UiText(
                          'CV writing assistant',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 20,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('close'),
                        onPressed: ai.busy
                            ? null
                            : () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const UiText(
                            'Runs on your device. CV text stays on your device. Review every suggestion before applying it.',
                          ),
                          if (!ai.ready) ...[
                            const SizedBox(height: 16),
                            const UiText(
                              'Qwen2.5 1.5B · 1.12 GB download. Allow extra storage and preferably at least 4 GB RAM. Performance depends on your device. The model is cached for later use; clearing app or browser data removes it.',
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: ai.busy ? null : () => _run(ai.load),
                              icon: const Icon(Icons.download),
                              label: const UiText(
                                'Download / load local model',
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 12),
                            if (widget.scope.section != 'all')
                              SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: const UiText('Use the whole CV'),
                                subtitle: const UiText(
                                  'Off: edit the current builder page only.',
                                ),
                                value: _wholeCv,
                                onChanged: ai.busy || _proposal != null
                                    ? null
                                    : (value) =>
                                          setState(() => _wholeCv = value),
                              ),
                            TextField(
                              key: const Key('cv-ai-request'),
                              controller: _request,
                              enabled: !ai.busy,
                              minLines: 3,
                              maxLines: 6,
                              maxLength: 2000,
                              decoration: InputDecoration(
                                labelText: context.ui(
                                  'What would you like to change?',
                                ),
                                hintText: context.ui(
                                  'Improve my summary using only the experience I provided.',
                                ),
                              ),
                            ),
                            FilledButton.icon(
                              onPressed: ai.busy
                                  ? null
                                  : () => _run(() async {
                                      setState(() => _proposal = null);
                                      final proposal = await ai.suggest(
                                        _profile,
                                        _scope,
                                        _request.text,
                                      );
                                      if (mounted && !_cancelled) {
                                        setState(() => _proposal = proposal);
                                      }
                                    }),
                              icon: const Icon(Icons.auto_awesome),
                              label: const UiText('Suggest changes'),
                            ),
                          ],
                          if (ai.busy) ...[
                            const SizedBox(height: 16),
                            LinearProgressIndicator(
                              value: ai.loading ? ai.progress : null,
                            ),
                            const SizedBox(height: 8),
                            UiText(
                              ai.loading
                                  ? 'Downloading / loading the model…'
                                  : 'Writing on your device…',
                            ),
                            TextButton(
                              onPressed: () {
                                _cancelled = true;
                                ai.cancel();
                              },
                              child: Text(context.tr('cancel')),
                            ),
                          ],
                          if (_error != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: UiText(
                                _error!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ),
                          if (_proposal case final proposal?) ...[
                            const SizedBox(height: 16),
                            SelectableText(proposal.reply),
                            for (final change in proposal.changes)
                              _ChangePreview(change: change, profile: _profile),
                            if (proposal.changes.isNotEmpty)
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: ai.busy
                                          ? null
                                          : () {
                                              final updated = proposal.apply(
                                                _profile,
                                                _scope,
                                              );
                                              widget.onApply(updated);
                                              setState(() {
                                                _undo = _profile;
                                                _profile = updated;
                                                _proposal = null;
                                              });
                                            },
                                      child: const UiText('Apply changes'),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        setState(() => _proposal = null),
                                    child: const UiText('Dismiss'),
                                  ),
                                ],
                              ),
                          ],
                          if (_undo != null)
                            TextButton.icon(
                              onPressed: ai.busy
                                  ? null
                                  : () {
                                      widget.onApply(_undo!);
                                      setState(() {
                                        _profile = _undo!;
                                        _undo = null;
                                        _proposal = null;
                                      });
                                    },
                              icon: const Icon(Icons.undo),
                              label: const UiText('Undo last AI edit'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (ai.ready)
                    TextButton.icon(
                      onPressed: ai.busy ? null : ai.unload,
                      icon: const Icon(Icons.memory),
                      label: const UiText('Unload model to free memory'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChangePreview extends StatelessWidget {
  const _ChangePreview({required this.change, required this.profile});
  final CvAiChange change;
  final UserProfile profile;
  @override
  Widget build(BuildContext context) {
    final json = profile.toJson();
    final Map<dynamic, dynamic>? before;
    if (change.section == 'details') {
      before = json['details'] as Map;
    } else if (change.section == 'custom_entries') {
      final parent = (json['custom_sections'] as List)
          .where((p) => p['id'] == change.parentId)
          .firstOrNull;
      before =
          (parent?['entries'] as List? ?? [])
                  .where((e) => e['id'] == change.id)
                  .firstOrNull
              as Map?;
    } else {
      before =
          (json[change.section] as List)
                  .where((e) => e['id'] == change.id)
                  .firstOrNull
              as Map?;
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiText(switch (change.action) {
              'add' => 'Add entry',
              'remove' => 'Remove entry',
              _ => 'Update entry',
            }, style: const TextStyle(fontWeight: FontWeight.bold)),
            SelectableText(
              _display(
                change.data['title'] ??
                    change.data['name'] ??
                    before?['title'] ??
                    before?['name'] ??
                    before?['position'] ??
                    before?['qualification'] ??
                    before?['role'] ??
                    before?['company'] ??
                    '',
              ),
            ),
            for (final field in change.data.entries) ...[
              const SizedBox(height: 8),
              Text(
                context.ui(_fieldLabel(field.key)),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (before?[field.key] != null)
                SelectableText(
                  _display(before![field.key]),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              SelectableText(_display(field.value)),
            ],
          ],
        ),
      ),
    );
  }

  String _fieldLabel(String key) {
    if (key.isEmpty) return '';
    final label = key
        .replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}')
        .replaceAll('_', ' ');
    return const {
          'fullName': 'Full name',
          'professionalTitle': 'Professional title',
          'summary': 'Summary',
          'description': 'Description',
          'descriptions': 'Description',
          'descriptionItems': 'Description',
          'content': 'Description',
          'dateRange': 'Dates',
          'fieldOfStudy': 'Field of study',
          'credentialUrl': 'Website',
          'sourceUrl': 'Source',
          'demoUrl': 'Demo',
          'websiteUrl': 'Website',
          'url': 'Website',
          'linkLabels': 'Link display names',
          'credentialId': 'Credential ID',
        }[key] ??
        '${label[0].toUpperCase()}${label.substring(1)}';
  }

  String _display(dynamic value) => switch (value) {
    null => '',
    List values => values.map(_display).where((s) => s.isNotEmpty).join('\n'),
    Map fields when fields.containsKey('text') =>
      '${fields['label'] == null || fields['label'] == '' ? '' : '${fields['label']}: '}${fields['text']}',
    Map fields
        when fields.keys.any({'startIso', 'endIso', 'isCurrent'}.contains) =>
      DateRange.fromJson(Map<String, dynamic>.from(fields)).format(),
    Map fields =>
      fields.entries
          .where((e) => e.key != 'id')
          .map((e) => '${_fieldLabel('${e.key}')}: ${_display(e.value)}')
          .join('\n'),
    _ => '$value',
  };
}
