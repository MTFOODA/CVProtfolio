part of 'job_match_screen.dart';

String _errorText(String code) => switch (code) {
  'job_description_size' =>
    'Paste a job description between 20 and 12000 characters.',
  'request_size' => 'Write a request between 1 and 2000 characters.',
  'context_size' => 'The CV and job description exceed the local model context. Shorten the description or work on a shorter CV.',
  'load_failed' => 'Could not load the local model. Check free storage, memory and the download connection, then retry. No cloud service is used.',
  'cv_changed' => 'This CV changed after the suggestion. Refresh the CV and ask again before applying changes.',
  'draft_conflict' => 'This CV has an unfinished builder draft. Save or discard that draft in CV Builder before applying AI changes.',
  'cv_unavailable' =>
    'The selected CV is no longer available. Choose another CV.',
  'account_changed' => 'The signed-in account changed. Please try again.',
  'not_ready' => 'Load the local model and wait for other AI work to finish.',
  'invalid_assessment' => 'The model could not produce a grounded comparison. Try a clearer or shorter job description.',
  'invalid_proposal' => 'The local model could not produce a valid edit. Try one specific change at a time. Your CV has not changed.',
  'history_load_failed' =>
    'Could not load local conversations. You can start a new chat.',
  'history_save_failed' =>
    'Could not save conversation history on this device.',
  _ => 'The operation could not finish. Your proposed changes are still available; check your connection and try again.',
};

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});
  final JobMatchMessage message;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: message.isUser
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        constraints: const BoxConstraints(maxWidth: 720),
        decoration: BoxDecoration(
          color: message.isUser
              ? colors.primaryContainer
              : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: SelectableText(
          message.text,
          textDirection: RegExp(r'[\u0600-\u06ff]').hasMatch(message.text)
              ? TextDirection.rtl
              : TextDirection.ltr,
          style: TextStyle(
            height: 1.5,
            color: message.isUser
                ? colors.onPrimaryContainer
                : colors.onSurface,
          ),
        ),
      ),
    );
  }
}

class _StepHeading extends StatelessWidget {
  const _StepHeading({
    required this.number,
    required this.title,
    required this.subtitle,
  });
  final int number;
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          '$number',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UiText(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 4),
            UiText(subtitle),
          ],
        ),
      ),
    ],
  );
}

class _SelectedCvCard extends StatelessWidget {
  const _SelectedCvCard({
    required this.document,
    required this.blocked,
    required this.onChange,
    this.onPreview,
  });
  final CvDocument? document;
  final bool blocked;
  final VoidCallback onChange;
  final VoidCallback? onPreview;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.description_outlined),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                document?.title ?? context.ui('Choose a CV'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if ((document?.profileSnapshot?.details.professionalTitle ?? '')
                  .isNotEmpty)
                Text(
                  document!.profileSnapshot!.details.professionalTitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (document != null)
          IconButton(
            tooltip: context.ui('Preview CV'),
            onPressed: blocked ? null : onPreview,
            icon: const Icon(Icons.visibility_outlined),
          ),
        IconButton(
          key: const ValueKey('job-match-change-cv'),
          tooltip: context.ui('Change CV'),
          onPressed: blocked ? null : onChange,
          icon: const Icon(Icons.swap_horiz),
        ),
      ],
    ),
  );
}

class _LocalModelPanel extends StatelessWidget {
  const _LocalModelPanel({required this.ai, required this.controller});
  final LocalCvAi ai;
  final JobMatchController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ai,
    builder: (context, _) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const UiText(
          'AI analysis runs on your device. Your CV and job description are not sent to an AI service.',
        ),
        const SizedBox(height: 12),
        if (!ai.ready) ...[
          const UiText(
            'Download the model once (1.12 GB). It is reused by the CV writing assistant. No AI subscription or API key is needed.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('job-match-load-model'),
            onPressed: ai.busy ? null : controller.loadModel,
            icon: const Icon(Icons.download),
            label: const UiText('Download / load local model'),
          ),
        ] else
          TextButton.icon(
            onPressed: ai.busy ? null : ai.unload,
            icon: const Icon(Icons.memory),
            label: const UiText('Unload model to free memory'),
          ),
        if (ai.busy)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LinearProgressIndicator(
              value: ai.loading ? ai.progress : null,
            ),
          ),
      ],
    ),
  );
}

class _ChatComposer extends StatelessWidget {
  const _ChatComposer({
    required this.document,
    required this.request,
    required this.focus,
    required this.blocked,
    required this.canSend,
    required this.onAttach,
    required this.onChange,
    required this.onRemove,
    required this.onSend,
  });
  final CvDocument? document;
  final TextEditingController request;
  final FocusNode focus;
  final bool blocked, canSend;
  final VoidCallback onAttach, onChange, onRemove, onSend;
  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('job-match-composer'),
    color: Theme.of(context).colorScheme.surface,
    child: Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.description_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      document?.title ?? context.ui('Choose a CV'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.ui('Change CV'),
                    onPressed: blocked ? null : onChange,
                    icon: const Icon(Icons.swap_horiz, size: 20),
                  ),
                  if (document != null)
                    IconButton(
                      tooltip: context.ui('Remove selected CV'),
                      onPressed: blocked ? null : onRemove,
                      icon: const Icon(Icons.close, size: 20),
                    ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    key: const ValueKey('job-match-attach'),
                    tooltip: context.ui('Import existing CV'),
                    onPressed: blocked ? null : onAttach,
                    icon: const Icon(Icons.attach_file),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('job-match-chat-request'),
                      controller: request,
                      focusNode: focus,
                      enabled: !blocked,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 2000,
                      decoration: InputDecoration(
                        counterText: '',
                        hintText: context.ui(
                          'Ask anything about your CV or application…',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('job-match-send'),
                    tooltip: context.ui('Send to local AI'),
                    onPressed: blocked || !canSend ? null : onSend,
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              UiText(
                'Review AI suggestions before applying them.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _HistoryPane extends StatefulWidget {
  const _HistoryPane({
    required this.state,
    required this.cvs,
    required this.blocked,
    required this.onNew,
    required this.onSelect,
    required this.onDelete,
  });
  final JobMatchState state;
  final List<CvDocument> cvs;
  final bool blocked;
  final VoidCallback onNew;
  final ValueChanged<String> onSelect, onDelete;
  @override
  State<_HistoryPane> createState() => _HistoryPaneState();
}

class _HistoryPaneState extends State<_HistoryPane> {
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.state.conversations
        .where(
          (conversation) =>
              '${conversation.title} ${conversation.company} ${conversation.jobDescription}'
                  .toLowerCase()
                  .contains(_search.text.toLowerCase()),
        )
        .toList();
    final today = DateUtils.dateOnly(DateTime.now());
    String bucket(JobMatchConversation conversation) {
      final days = today
          .difference(
            DateUtils.dateOnly(
              DateTime.parse(conversation.updatedAt).toLocal(),
            ),
          )
          .inDays;
      return days <= 0
          ? 'Today'
          : days == 1
          ? 'Yesterday'
          : days < 7
          ? 'Previous 7 days'
          : 'Earlier';
    }

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: UiText(
                'Conversations',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FilledButton.tonalIcon(
                key: const ValueKey('job-match-new-chat'),
                onPressed: widget.blocked ? null : widget.onNew,
                icon: const Icon(Icons.add),
                label: const UiText('New chat'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                key: const ValueKey('job-match-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: context.ui('Search conversations'),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                children: [
                  for (final group in [
                    'Today',
                    'Yesterday',
                    'Previous 7 days',
                    'Earlier',
                  ])
                    if (filtered.any(
                      (conversation) => bucket(conversation) == group,
                    )) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                        child: UiText(
                          group,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      for (final conversation in filtered.where(
                        (conversation) => bucket(conversation) == group,
                      ))
                        ListTile(
                          key: ValueKey(
                            'job-match-conversation:${conversation.id}',
                          ),
                          selected:
                              conversation.id == widget.state.conversationId,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          leading: const Icon(
                            Icons.chat_bubble_outline,
                            size: 18,
                          ),
                          title: Text(
                            conversation.title == 'New chat'
                                ? context.ui('New chat')
                                : conversation.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              conversation.company,
                              widget.cvs
                                      .where(
                                        (cv) =>
                                            cv.id == conversation.documentId,
                                      )
                                      .firstOrNull
                                      ?.title ??
                                  '',
                              if (conversation.assessment != null)
                                '${conversation.assessment!.coverage() ?? 0}%',
                            ].where((text) => text.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: widget.blocked
                              ? null
                              : () => widget.onSelect(conversation.id),
                          trailing: PopupMenuButton<String>(
                            enabled: !widget.blocked,
                            tooltip: context.ui('Conversation options'),
                            onSelected: (_) => widget.onDelete(conversation.id),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'delete',
                                child: UiText('Delete conversation'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: UiText('No conversations yet.'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: AppGlassCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.lock_outline, size: 18),
                        SizedBox(width: 8),
                        UiText(
                          'Privacy first',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const UiText(
                      'Analysis runs on your device. Conversations are saved on this device.',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _categoryLabel(JobRequirementCategory category) => switch (category) {
  JobRequirementCategory.technicalSkills => 'Technical skills',
  JobRequirementCategory.experience => 'Experience',
  JobRequirementCategory.education => 'Education',
  JobRequirementCategory.certifications => 'Certifications',
  JobRequirementCategory.softSkills => 'Soft skills',
  JobRequirementCategory.other => 'Other requirements',
};

class _ResultPanels extends StatelessWidget {
  const _ResultPanels({
    required this.assessment,
    required this.document,
    required this.profile,
    required this.dismissed,
    required this.blocked,
    required this.onDismiss,
    required this.onDraft,
  });
  final JobMatchAssessment assessment;
  final CvDocument document;
  final UserProfile profile;
  final List<int> dismissed;
  final bool blocked;
  final ValueChanged<int> onDismiss;
  final ValueChanged<String> onDraft;

  Widget _evidence(BuildContext context, JobRequirementMatch item) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          item.requirement,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        UiText(switch (item.status) {
          JobRequirementStatus.matched => 'Supported by your CV',
          JobRequirementStatus.partial => 'Partly supported by your CV',
          JobRequirementStatus.missing => 'Not shown in your CV',
        }),
        const SizedBox(height: 8),
        const UiText(
          'From the job description',
          style: TextStyle(fontWeight: FontWeight.w500),
        ),
        SelectableText(item.jobEvidence),
        if (item.cvEvidence.isNotEmpty) ...[
          const SizedBox(height: 6),
          const UiText(
            'From your CV',
            style: TextStyle(fontWeight: FontWeight.w500),
          ),
          SelectableText(item.cvEvidence),
        ],
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final percent = assessment.coverage() ?? 0;
    Widget panel(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AppGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiText(
              title,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
            const SizedBox(height: 16),
            ...children,
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel('Overall job match', [
          Row(
            children: [
              SizedBox(
                width: 86,
                height: 86,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: percent / 100,
                        strokeWidth: 7,
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ),
                    Text(
                      '$percent%',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UiText(
                      switch (assessment.suitability) {
                        JobSuitability.strong => 'Strong CV match',
                        JobSuitability.partial => 'Partial CV match',
                        JobSuitability.weak => 'Limited CV match',
                      },
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(assessment.summary),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const UiText(
            'This estimate reflects documented overlap, not the probability of being hired.',
          ),
        ]),
        panel('Detailed breakdown', [
          for (final category in JobRequirementCategory.values)
            ExpansionTile(
              key: PageStorageKey('job-breakdown:${category.name}'),
              title: Row(
                children: [
                  Expanded(child: UiText(_categoryLabel(category))),
                  const SizedBox(width: 8),
                  Text(
                    assessment.coverage(category) == null
                        ? 'N/A'
                        : '${assessment.coverage(category)}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              children: [
                if (assessment.coverage(category) == null)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: UiText('No requirements assessed in this category.'),
                  ),
                for (final item in assessment.requirements.where(
                  (item) => item.category == category,
                ))
                  _evidence(context, item),
              ],
            ),
        ]),
        panel('ATS review', [
          const UiText(
            'Checks use the saved CV content and settings. They do not certify results in an employer’s ATS.',
          ),
          const SizedBox(height: 12),
          _check(
            context,
            'Structure',
            document.design.layoutMode == LayoutMode.one,
            'The CV uses one main column for its reading order.',
          ),
          _check(
            context,
            'Headings',
            document.design.sections.any((section) => section.visible),
            'Use clear section headings for your saved CV content.',
          ),
          _check(
            context,
            'Readability',
            null,
            'Review the CV text for clear wording and complete sentences.',
          ),
          _check(
            context,
            'Formatting',
            null,
            'Preview the final PDF to check spacing, dates and text placement.',
          ),
          _check(
            context,
            'Parsing',
            null,
            'The employer’s ATS parser has not been tested.',
          ),
        ]),
        panel('Skills gap', [
          for (final status in JobRequirementStatus.values)
            ExpansionTile(
              key: PageStorageKey('job-gap:${status.name}'),
              title: Row(
                children: [
                  Expanded(
                    child: UiText(switch (status) {
                      JobRequirementStatus.matched => 'Matched',
                      JobRequirementStatus.partial => 'Partially matched',
                      JobRequirementStatus.missing => 'Missing / unverified',
                    }),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${assessment.requirements.where((item) => item.status == status).length}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              children: [
                for (final item in assessment.requirements.where(
                  (item) => item.status == status,
                ))
                  _evidence(context, item),
              ],
            ),
        ]),
        panel('Personalized recommendations', [
          for (var i = 0; i < assessment.suggestions.length; i++)
            if (!dismissed.contains(i))
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        assessment.suggestions[i],
                        style: const TextStyle(height: 1.5),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: const UiText('Recommendation details'),
                                content: SelectableText(
                                  assessment.suggestions[i],
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: Text(context.tr('close')),
                                  ),
                                ],
                              ),
                            ),
                            child: const UiText('View details'),
                          ),
                          OutlinedButton(
                            onPressed: blocked
                                ? null
                                : () => onDraft(assessment.suggestions[i]),
                            child: const UiText('Draft this edit'),
                          ),
                          TextButton(
                            onPressed: blocked ? null : () => onDismiss(i),
                            child: const UiText('Dismiss'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          if (assessment.suggestions.isEmpty ||
              dismissed.length >= assessment.suggestions.length)
            const UiText('No pending recommendations.'),
        ]),
      ],
    );
  }

  Widget _check(
    BuildContext context,
    String title,
    bool? verified,
    String detail,
  ) => ExpansionTile(
    key: PageStorageKey('job-ats:$title'),
    title: UiText(title),
    subtitle: UiText(
      verified == null
          ? 'Not verified'
          : verified
          ? 'Checked'
          : 'Review needed',
    ),
    children: [
      Padding(padding: const EdgeInsets.all(16), child: UiText(detail)),
    ],
  );
}
