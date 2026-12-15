import 'package:flutter/material.dart';

import '../../core/ai/cv_ai_models.dart';
import '../../core/domain/profile_models.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/ui_text.dart';

class CvAiChangePreview extends StatelessWidget {
  const CvAiChangePreview({
    super.key,
    required this.change,
    required this.profile,
  });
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
