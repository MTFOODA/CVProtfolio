import 'package:flutter/material.dart';

import '../../core/domain/document_models.dart';
import '../../core/domain/profile_models.dart';
import '../../core/l10n/app_strings.dart';
import 'design_controls.dart';

class SkillsLayoutControls extends StatelessWidget {
  const SkillsLayoutControls({
    super.key,
    required this.skills,
    required this.design,
    required this.onChanged,
  });
  final List<SkillEntry> skills;
  final DocumentDesign design;
  final ValueChanged<DocumentDesign> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = design.presentation;
    void update(PresentationConfig value) =>
        onChanged(design.copyWith(presentation: value));
    final groups = {
      'Personal Skills',
      'Tools',
      'Technical Skills',
      ...skills.map(
        (skill) => (p.skillGroups[skill.id] ?? skill.category).trim(),
      ),
    }.where((name) => name.isNotEmpty).toList();
    return DesignCard(
      title: context.tr('skillsDisplay'),
      children: [
        DesignChoices<String>(
          value: p.skillsStyle,
          options: {
            'chips': context.tr('skillsChips'),
            'grouped': context.tr('skillsGrouped'),
            'comma': context.tr('skillsComma'),
            'columns': context.tr('skillsColumns'),
          },
          onChanged: (value) => update(p.copyWith(skillsStyle: value)),
        ),
        if (p.skillsStyle == 'columns') ...[
          DesignLabel(context.tr('skillsColumnCount')),
          DesignChoices<int>(
            value: p.skillsColumns.clamp(2, 3),
            options: {
              2: context.tr('skillsTwoColumns'),
              3: context.tr('skillsThreeColumns'),
            },
            onChanged: (value) => update(p.copyWith(skillsColumns: value)),
          ),
        ],
        if (p.skillsStyle == 'grouped') ...[
          const SizedBox(height: 16),
          Text(context.tr('skillGroupHint')),
          for (final skill in skills)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: _SkillGroupField(
                key: ValueKey(skill.id),
                skill: skill,
                value: p.skillGroups[skill.id] ?? skill.category,
                options: groups,
                onChanged: (name) => update(
                  p.copyWith(skillGroups: {...p.skillGroups, skill.id: name}),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _SkillGroupField extends StatefulWidget {
  const _SkillGroupField({
    super.key,
    required this.skill,
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final SkillEntry skill;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  @override
  State<_SkillGroupField> createState() => _SkillGroupFieldState();
}

class _SkillGroupFieldState extends State<_SkillGroupField> {
  late final _text = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(_SkillGroupField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: ValueKey('skill-group:${widget.skill.id}'),
    controller: _text,
    maxLength: 60,
    onChanged: widget.onChanged,
    decoration: InputDecoration(
      labelText: widget.skill.name,
      counterText: '',
      suffixIcon: PopupMenuButton<String>(
        tooltip: context.tr('skillChooseGroup'),
        icon: const Icon(Icons.arrow_drop_down),
        onSelected: (value) {
          _text.text = value;
          widget.onChanged(value);
        },
        itemBuilder: (_) => [
          for (final option in widget.options)
            PopupMenuItem(value: option, child: Text(option)),
        ],
      ),
    ),
  );
}
