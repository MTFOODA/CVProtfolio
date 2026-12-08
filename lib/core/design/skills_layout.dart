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
  final count = columns.clamp(1, visible.length);
  var offset = 0;
  final split = <List<SkillEntry>>[];
  for (var column = 0; column < count; column++) {
    final size =
        visible.length ~/ count + (column < visible.length % count ? 1 : 0);
    split.add(visible.sublist(offset, offset + size));
    offset += size;
  }
  return [SkillDisplayGroup(null, split)];
}
