import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/session.dart';
import '../../core/ai/job_match_models.dart';
import '../../core/ai/cv_ai_service.dart';
import '../../core/ai/cv_ai_errors.dart';
import '../../core/domain/document_entity.dart';
import '../../core/domain/enums.dart';
import '../../core/domain/profile_models.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/ui_text.dart';
import '../../core/widgets/app_surfaces.dart';
import '../cv_builder/cv_ai_change_preview.dart';
import '../cv_builder/cv_import_flow.dart';
import 'job_match_controller.dart';
import 'job_match_persistence.dart';

part 'job_match_panels.dart';

class JobMatchScreen extends ConsumerStatefulWidget {
  const JobMatchScreen({super.key, this.active = true});
  final bool active;
  @override
  ConsumerState<JobMatchScreen> createState() => _JobMatchScreenState();
}

class _JobMatchScreenState extends ConsumerState<JobMatchScreen> {
  late final JobMatchController _controller;
  final _job = TextEditingController(),
      _title = TextEditingController(),
      _company = TextEditingController(),
      _request = TextEditingController();
  final _scroll = ScrollController();
  final _requestFocus = FocusNode();
  final _scaffold = GlobalKey<ScaffoldState>();
  String? _owner, _conversationId;
  bool _historyVisible = true, _setupExpanded = true, _importing = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(jobMatchProvider.notifier);
  }

  @override
  void didUpdateWidget(JobMatchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      final owner = _owner;
      Future<void>.microtask(() {
        if (!mounted || !widget.active) _controller.cancelForOwner(owner);
      });
    }
  }

  @override
  void dispose() {
    final owner = _owner;
    Future<void>.microtask(() => _controller.cancelForOwner(owner));
    for (final controller in [_job, _title, _company, _request]) {
      controller.dispose();
    }
    _scroll.dispose();
    _requestFocus.dispose();
    super.dispose();
  }

  void _afterFrame(VoidCallback action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) action();
      });

  Future<void> _importCv() async {
    final owner = ref.read(sessionProvider2).value?.id;
    final state = ref.read(jobMatchProvider);
    if (_importing || state.busy || owner == null) return;
    final oldIds = (ref.read(documentsProvider(owner)).value ?? [])
        .map((doc) => doc.id)
        .toSet();
    final conversation = state.conversationId;
    setState(() => _importing = true);
    try {
      await runCvImport(
        context,
        ref,
        owner,
        onWizardClosed: () async {
          if (!mounted || ref.read(sessionProvider2).value?.id != owner) return;
          try {
            final docs = await ref.refresh(documentsProvider(owner).future);
            if (!mounted ||
                ref.read(sessionProvider2).value?.id != owner ||
                ref.read(jobMatchProvider).conversationId != conversation) {
              return;
            }
            final imported = docs
                .where(
                  (doc) =>
                      doc.type == DocumentType.cv && !oldIds.contains(doc.id),
                )
                .firstOrNull;
            if (imported != null) {
              _controller.select(imported.id);
              setState(() => _setupExpanded = true);
            }
          } catch (_) {
            /* Import errors are handled by the shared import flow. */
          }
        },
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _chooseCv(List<CvDocument> cvs) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: UiText(
                  'Select a CV',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final cv in cvs)
                ListTile(
                  key: ValueKey('job-match-select:${cv.id}'),
                  leading: const Icon(Icons.description_outlined),
                  title: Text(
                    cv.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    cv.profileSnapshot?.details.professionalTitle ?? '',
                  ),
                  onTap: () => Navigator.pop(context, cv.id),
                ),
              ListTile(
                key: const ValueKey('job-match-import-option'),
                leading: const Icon(Icons.attach_file),
                title: const UiText('Import existing CV'),
                onTap: () => Navigator.pop(context, '__import__'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (selected == '__import__') {
      await _importCv();
    } else {
      _controller.select(selected);
    }
  }

  Future<void> _pasteJob() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || data?.text == null) return;
      final text = data!.text!;
      _job.text = text.length > 12000 ? text.substring(0, 12000) : text;
      _controller.setJobDescription(_job.text);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: UiText('Paste the job description into the field.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(jobMatchProvider);
    final owner = ref.watch(sessionProvider2).value?.id;
    if (_owner != owner || _conversationId != state.conversationId) {
      _owner = owner;
      _conversationId = state.conversationId;
      _job.text = state.jobDescription;
      _title.text = state.jobTitle;
      _company.text = state.company;
      _request.clear();
      _setupExpanded = state.assessment == null;
    }
    if (!widget.active || owner == null) return const SizedBox.shrink();
    final docs = ref.watch(documentsProvider(owner));
    final cvs = (docs.value ?? const <CvDocument>[])
        .where((doc) => doc.type == DocumentType.cv && doc.ownerId == owner)
        .toList();
    final document = cvs.where((doc) => doc.id == state.documentId).firstOrNull;
    final fallback = ref.watch(profileProvider(owner));
    final profile = document?.profileSnapshot ?? fallback.value;
    final ai = ref.watch(cvAiProvider);
    ref.listen(jobMatchProvider, (before, next) {
      if (next.conversationId != state.conversationId) return;
      if (next.assessment != null && next.assessment != before?.assessment) {
        _afterFrame(() {
          setState(() => _setupExpanded = false);
          if (_scroll.hasClients) _scroll.jumpTo(0);
        });
      } else if (next.messages.length != before?.messages.length ||
          next.proposal != before?.proposal) {
        _afterFrame(() {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            );
          }
        });
      }
    });
    return ListenableBuilder(
      listenable: ai,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1050;
          final blocked =
              state.busy || state.historyLoading || ai.busy || _importing;
          final currentAssessment =
              document != null &&
              profile != null &&
              state.assessment != null &&
              state.analysisFingerprint ==
                  jobMatchAnalysisFingerprint(document, profile);
          Widget history() => _HistoryPane(
            state: state,
            cvs: cvs,
            blocked: blocked,
            onNew: () {
              _controller.newChat();
              _scaffold.currentState?.closeDrawer();
            },
            onSelect: (id) {
              _controller.openConversation(id);
              _scaffold.currentState?.closeDrawer();
            },
            onDelete: _controller.deleteConversation,
          );
          return Scaffold(
            key: _scaffold,
            drawer: wide ? null : Drawer(child: history()),
            appBar: AppBar(
              leading: IconButton(
                key: const ValueKey('job-match-history-toggle'),
                tooltip: context.ui('Conversations'),
                icon: const Icon(Icons.chat_bubble_outline),
                onPressed: () {
                  if (wide) {
                    setState(() => _historyVisible = !_historyVisible);
                  } else {
                    _scaffold.currentState?.openDrawer();
                  }
                },
              ),
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UiText(
                    'AI Career Assistant',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (constraints.maxWidth >= 500)
                    UiText(
                      'Your personal guide to a stronger application',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: context.ui('Gemini AI'),
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      title: const UiText('Gemini AI'),
                      content: const _AiConnectionInfo(),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(context.tr('close')),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: context.ui('Refresh CVs'),
                  icon: const Icon(Icons.refresh),
                  onPressed: blocked
                      ? null
                      : () {
                          ref.invalidate(documentsProvider(owner));
                          ref.invalidate(profileProvider(owner));
                        },
                ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (wide && _historyVisible)
                    SizedBox(width: 260, child: history()),
                  Expanded(
                    child: Column(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1000),
                              child: SingleChildScrollView(
                                controller: _scroll,
                                key: const PageStorageKey('job-match-page'),
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (state.historyLoading ||
                                        docs.isLoading && cvs.isEmpty)
                                      const LinearProgressIndicator(),
                                    if (docs.hasError && cvs.isEmpty)
                                      const UiText(
                                        'Could not load your CVs. Try refreshing.',
                                      ),
                                    if (!_setupExpanded)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                [state.jobTitle, state.company]
                                                    .where(
                                                      (text) => text
                                                          .trim()
                                                          .isNotEmpty,
                                                    )
                                                    .join(' · '),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium,
                                              ),
                                            ),
                                            TextButton.icon(
                                              onPressed: () => setState(
                                                () => _setupExpanded = true,
                                              ),
                                              icon: const Icon(Icons.tune),
                                              label: const UiText(
                                                'Edit job details',
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    if (_setupExpanded) ...[
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const UiText(
                                              'Ask about any app feature. Select a CV for personalized advice. Gemini receives your question and the selected CV text when you send.',
                                            ),
                                            const SizedBox(height: 8),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 6,
                                              children: [
                                                for (final (label, question) in [
                                                  if (document == null) ...[
                                                    (
                                                      'Import and export',
                                                      'How do I import an existing CV, check the result and export it as a PDF?',
                                                    ),
                                                    (
                                                      'Share my portfolio',
                                                      'How do I publish a password-protected portfolio and share its link?',
                                                    ),
                                                  ] else ...[
                                                    (
                                                      'Review my experience',
                                                      'Suggest three improvements based on my actual experience and projects. Quote the entry behind each suggestion and ask about any missing results.',
                                                    ),
                                                    (
                                                      'Organize my skills',
                                                      'How should I group my existing skills based on my projects and experience? Explain where to set the groups.',
                                                    ),
                                                    (
                                                      'Improve my portfolio',
                                                      'Which of my projects should I highlight in my portfolio and how can I present them better?',
                                                    ),
                                                  ],
                                                ])
                                                  ActionChip(
                                                    label: UiText(label),
                                                    onPressed:
                                                        blocked ||
                                                            !ai.ready ||
                                                            document?.id !=
                                                                state
                                                                    .documentId ||
                                                            document != null &&
                                                                profile == null
                                                        ? null
                                                        : () => _controller.guide(
                                                            context.ui(
                                                              question,
                                                            ),
                                                            language: context
                                                                .languageCode,
                                                            document: document,
                                                            profile: profile,
                                                          ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      _setupCard(state, cvs, document, blocked),
                                    ],
                                    if (state.error != null)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: UiText(
                                          cvAiErrorText(state.error!),
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error,
                                          ),
                                        ),
                                      ),
                                    if (state.error == 'draft_conflict' &&
                                        document != null)
                                      OutlinedButton(
                                        onPressed: blocked
                                            ? null
                                            : () => context.push(
                                                '/wizard/${document.id}',
                                              ),
                                        child: const UiText('Open CV Builder'),
                                      ),
                                    if (state.assessment != null &&
                                        !currentAssessment)
                                      const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: UiText(
                                          'This CV has changed. Analyze again to refresh the comparison.',
                                        ),
                                      ),
                                    if (currentAssessment)
                                      _ResultPanels(
                                        assessment: state.assessment!,
                                        document: document,
                                        profile: profile,
                                        dismissed: state.dismissedSuggestions,
                                        blocked: blocked,
                                        onDismiss:
                                            _controller.dismissSuggestion,
                                        onDraft: (suggestion) {
                                          _request.text =
                                              '${context.ui('Improve my CV wording for this role using only existing facts. Focus on:')}\n$suggestion';
                                          _requestFocus.requestFocus();
                                        },
                                      ),
                                    for (final message in state.messages)
                                      _MessageBubble(message: message),
                                    if (state.proposal
                                        case final proposal?) ...[
                                      const UiText(
                                        'Review proposed changes',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                      for (final change in proposal.changes)
                                        CvAiChangePreview(
                                          change: change,
                                          profile: state.proposalProfile!,
                                        ),
                                      Wrap(
                                        spacing: 10,
                                        children: [
                                          FilledButton(
                                            key: const ValueKey(
                                              'job-match-apply',
                                            ),
                                            onPressed: blocked
                                                ? null
                                                : _controller.apply,
                                            child: const UiText(
                                              'Apply and save to this CV',
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: blocked
                                                ? null
                                                : _controller.dismissProposal,
                                            child: const UiText('Dismiss'),
                                          ),
                                        ],
                                      ),
                                    ],
                                    if (state.undo != null)
                                      TextButton.icon(
                                        key: const ValueKey('job-match-undo'),
                                        onPressed: blocked
                                            ? null
                                            : _controller.undo,
                                        icon: const Icon(Icons.undo),
                                        label: const UiText(
                                          'Undo last AI edit',
                                        ),
                                      ),
                                    if (state.busy || ai.busy)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                        ),
                                        child: Column(
                                          children: [
                                            const LinearProgressIndicator(),
                                            const SizedBox(height: 8),
                                            UiText(
                                              state.busy && !ai.busy
                                                  ? 'Saving your CV…'
                                                  : 'Generating suggestions with Gemini...',
                                            ),
                                            if (_controller.ownsInference)
                                              TextButton(
                                                onPressed: _controller.cancel,
                                                child: Text(
                                                  context.tr('cancel'),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 16),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        _ChatComposer(
                          document: document,
                          request: _request,
                          focus: _requestFocus,
                          blocked: blocked,
                          canSend:
                              ai.ready &&
                              (state.documentId == null ||
                                  document != null &&
                                      profile != null &&
                                      state.documentId == document.id),
                          onAttach: _importCv,
                          onChange: () => _chooseCv(cvs),
                          onRemove: _controller.clearSelection,
                          onSend: () async {
                            if (_request.text.trim().isEmpty) return;
                            final request = _request.text;
                            _request.clear();
                            if (document == null) {
                              await _controller.guide(
                                request,
                                language: context.languageCode,
                              );
                            } else if (profile != null) {
                              await _controller.send(
                                document,
                                profile,
                                request,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _setupCard(
    JobMatchState state,
    List<CvDocument> cvs,
    CvDocument? document,
    bool blocked,
  ) {
    final profile =
        document?.profileSnapshot ??
        ref.watch(profileProvider(state.owner!)).value;
    return AppGlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepHeading(
            number: 1,
            title: 'Select a CV',
            subtitle: 'Choose the CV you would like to compare with a job.',
          ),
          const SizedBox(height: 14),
          _SelectedCvCard(
            document: document,
            blocked: blocked,
            onChange: () => _chooseCv(cvs),
            onPreview: document == null
                ? null
                : () => context.push('/doc/${document.id}'),
          ),
          if (cvs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: blocked ? null : _importCv,
                    icon: const Icon(Icons.attach_file),
                    label: const UiText('Import existing CV'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      ref.read(dashboardTabProvider.notifier).select(1);
                      context.go('/');
                    },
                    child: const UiText('Build CV'),
                  ),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(),
          ),
          const _StepHeading(
            number: 2,
            title: 'Add a job description',
            subtitle: 'Tell us about the opportunity you are targeting.',
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget title() => TextField(
                key: const ValueKey('job-match-job-title'),
                controller: _title,
                enabled: !blocked,
                maxLength: 160,
                decoration: InputDecoration(
                  labelText: context.ui('Job title (optional)'),
                  counterText: '',
                ),
                onChanged: (value) =>
                    _controller.setJobMetadata(jobTitle: value),
              );
              Widget company() => TextField(
                key: const ValueKey('job-match-company'),
                controller: _company,
                enabled: !blocked,
                maxLength: 160,
                decoration: InputDecoration(
                  labelText: context.ui('Company (optional)'),
                  counterText: '',
                ),
                onChanged: (value) =>
                    _controller.setJobMetadata(company: value),
              );
              return constraints.maxWidth < 550
                  ? Column(
                      children: [
                        title(),
                        const SizedBox(height: 14),
                        company(),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(child: title()),
                        const SizedBox(width: 14),
                        Expanded(child: company()),
                      ],
                    );
            },
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('job-match-description'),
            controller: _job,
            minLines: 5,
            maxLines: 9,
            maxLength: 12000,
            enabled: !blocked,
            onChanged: _controller.setJobDescription,
            decoration: InputDecoration(
              labelText: context.ui('Job description'),
              hintText: context.ui(
                'Paste the role, responsibilities and requirements.',
              ),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: blocked ? null : _pasteJob,
              icon: const Icon(Icons.content_paste, size: 18),
              label: const UiText('Paste'),
            ),
          ),
          const SizedBox(height: 10),
          const _AiConnectionInfo(),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('job-match-analyze'),
            icon: const Icon(Icons.auto_awesome),
            label: const UiText('Analyze CV match'),
            onPressed:
                blocked ||
                    document == null ||
                    profile == null ||
                    !ref.read(cvAiProvider).ready ||
                    state.jobDescription.trim().length < 20
                ? null
                : () => _controller.analyze(
                    document,
                    profile,
                    language: context.languageCode,
                  ),
          ),
        ],
      ),
    );
  }
}
