import '../domain/document_models.dart';
import '../domain/profile_models.dart';

class SkillDisplayGroup {
  const SkillDisplayGroup(this.title, this.columns);
  final String? title;
  final List<List<SkillEntry>> columns;
}

/// A shared plan for preview, PDF and Word. Keeps source order and every skill.
List<SkillDisplayGroup> skillsLayout(
  List<SkillEntry> skills,
  PresentationConfig config,
) {
  final visible = skills
      .where((s) => s.visible && (s.name ?? '').trim().isNotEmpty)
      .toList();
  if (visible.isEmpty) return [];
  if (config.skillsStyle == 'grouped') {
    final groups = <String, List<SkillEntry>>{};
    for (final skill in visible) {
      final group = (config.skillGroups[skill.id] ?? skill.category).trim();
      (groups[group.isEmpty ? 'General' : group] ??= []).add(skill);
    }
    return [
      for (final group in groups.entries)
        SkillDisplayGroup(group.key, [group.value]),
    ];
  }
  final columns = config.skillsStyle == 'columns'
      ? config.skillsColumns.clamp(2, 3)
      : 1;
  return [SkillDisplayGroup(null, balancedColumns(visible, columns))];
}

/// Fill columns vertically while preserving source order and every entry.
List<List<T>> balancedColumns<T>(List<T> values, int columns) {
  if (values.isEmpty) return [];
  final count = columns.clamp(1, values.length);
  var offset = 0;
  final split = <List<T>>[];
  for (var column = 0; column < count; column++) {
    final size =
        values.length ~/ count + (column < values.length % count ? 1 : 0);
    split.add(values.sublist(offset, offset + size));
    offset += size;
  }
  return split;
}

List<List<LanguageEntry>> languageColumns(
  List<LanguageEntry> languages,
  PresentationConfig config,
) => balancedColumns(
  languages.where((l) => l.visible && l.name.trim().isNotEmpty).toList(),
  config.languagesColumns.clamp(2, 3),
);
