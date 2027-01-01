import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/cv_ai_models.dart';
import 'cv_ai_change_preview.dart';
import '../../core/ai/cv_ai_service.dart';
import '../../core/ai/cv_ai_errors.dart';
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
  late final CvAiService _ai = ref.read(cvAiProvider);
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
        setState(() => _error = cvAiErrorText(e.code));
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
                            'Gemini processes the CV context you send through our secure server. Review suggestions before applying them.',
                          ),
                          ...[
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
                            const LinearProgressIndicator(),
                            const SizedBox(height: 8),
                            const UiText(
                              'Generating suggestions with Gemini...',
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
                              CvAiChangePreview(
                                change: change,
                                profile: _profile,
                              ),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
