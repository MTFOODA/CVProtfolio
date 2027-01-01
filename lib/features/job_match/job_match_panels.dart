part of 'job_match_screen.dart';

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
        child: _ReportText(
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

class _AiConnectionInfo extends StatelessWidget {
  const _AiConnectionInfo();
  @override
  Widget build(BuildContext context) => const UiText(
    'Gemini processes the CV context and job description you send. An internet connection is required; no model download is needed. The API key stays on our server.',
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
                          document == null
                              ? 'Ask how to use the app…'
                              : 'Ask anything about your CV or application…',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const ValueKey('job-match-send'),
                    tooltip: context.ui('Send to Gemini'),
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
                      'Gemini processes the context you send. Conversation history is saved on this device.',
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

/// Plain text has a natural height inside expanded reports. Unlike an editable
/// selection surface, it never reserves a viewport for a short evidence quote.
class _ReportText extends StatelessWidget {
  const _ReportText(this.text, {this.style, this.textDirection});
  final String text;
  final TextStyle? style;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) => SelectionArea(
    child: Text(
      text,
      style: style,
      textDirection:
          textDirection ??
          (RegExp(r'[\u0600-\u06ff]').hasMatch(text)
              ? TextDirection.rtl
              : TextDirection.ltr),
    ),
  );
}

class _ReportExpansion extends StatelessWidget {
  const _ReportExpansion({
    required super.key,
    required this.title,
    this.badge,
    this.progress,
    required this.children,
  });
  final String title;
  final Widget? badge;
  final double? progress;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final border = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: colors.outlineVariant),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        shape: border,
        collapsedShape: border,
        backgroundColor: colors.surface,
        collapsedBackgroundColor: colors.surface,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        title: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Expanded(
                child: UiText(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              if (progress != null && constraints.maxWidth > 430) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 76,
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(8),
                    backgroundColor: colors.primaryContainer,
                  ),
                ),
              ],
              if (badge != null) ...[const SizedBox(width: 10), badge!],
            ],
          ),
        ),
        children: [
          Divider(height: 1, color: colors.outlineVariant),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _ReportBadge extends StatelessWidget {
  const _ReportBadge(this.label, {this.color});
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final ink = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(8),
      ),
      child: UiText(
        label,
        style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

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
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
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
        Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
          ),
          child: _ReportText(
            item.jobEvidence,
            style: const TextStyle(height: 1.5),
          ),
        ),
        if (item.cvEvidence.isNotEmpty) ...[
          const SizedBox(height: 6),
          const UiText(
            'From your CV',
            style: TextStyle(fontWeight: FontWeight.w500),
          ),
          _ReportText(item.cvEvidence, style: const TextStyle(height: 1.5)),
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
        padding: const EdgeInsets.all(18),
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
                    _ReportText(assessment.summary),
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
            _ReportExpansion(
              key: PageStorageKey('job-breakdown:${category.name}'),
              title: _categoryLabel(category),
              progress: assessment.coverage(category) == null
                  ? null
                  : assessment.coverage(category)! / 100,
              badge: _ReportBadge(
                assessment.coverage(category) == null
                    ? 'N/A'
                    : '${assessment.coverage(category)}%',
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
            _ReportExpansion(
              key: PageStorageKey('job-gap:${status.name}'),
              title: switch (status) {
                JobRequirementStatus.matched => 'Matched',
                JobRequirementStatus.partial => 'Partially matched',
                JobRequirementStatus.missing => 'Missing / unverified',
              },
              badge: _ReportBadge(
                '${assessment.requirements.where((item) => item.status == status).length}',
                color: switch (status) {
                  JobRequirementStatus.matched => colors.primary,
                  JobRequirementStatus.partial => colors.tertiary,
                  JobRequirementStatus.missing => colors.error,
                },
              ),
              children: [
                if (!assessment.requirements.any(
                  (item) => item.status == status,
                ))
                  const UiText('No requirements assessed in this category.'),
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
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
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
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              minimumSize: const Size(48, 44),
                            ),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: const UiText('Recommendation details'),
                                content: SingleChildScrollView(
                                  child: _ReportText(assessment.suggestions[i]),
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
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              minimumSize: const Size(48, 44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: blocked
                                ? null
                                : () => onDraft(assessment.suggestions[i]),
                            child: const UiText('Draft this edit'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              minimumSize: const Size(48, 44),
                            ),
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
  ) => _ReportExpansion(
    key: PageStorageKey('job-ats:$title'),
    title: title,
    badge: _ReportBadge(
      verified == null
          ? 'Not verified'
          : verified
          ? 'Checked'
          : 'Review needed',
      color: verified == null
          ? Theme.of(context).colorScheme.onSurfaceVariant
          : verified
          ? Theme.of(context).colorScheme.primary
          : Theme.of(context).colorScheme.error,
    ),
    children: [UiText(detail)],
  );
}
