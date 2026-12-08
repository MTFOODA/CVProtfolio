import '../domain/profile_models.dart';

bool hasProjectContent(ProjectEntry entry) => [
  entry.title,
  entry.summary,
  entry.description,
  entry.demoUrl,
  entry.sourceUrl,
  entry.websiteUrl,
  ...entry.technologies,
  ...entry.media,
  ...entry.resolvedDescriptions.map((item) => item.text),
].any((value) => value?.trim().isNotEmpty ?? false);

bool hasCustomEntryContent(CustomEntry entry) =>
    [
      entry.title,
      entry.content,
      entry.issuer,
      entry.credentialId,
      entry.url,
      entry.imageUrl,
    ].any((value) => value?.trim().isNotEmpty ?? false) ||
    (entry.project != null && hasProjectContent(entry.project!));

/// Latest dated work first; ongoing work leads, undated work stays last.
/// Equal dates retain the source order.
List<T> newestEntriesFirst<T>(
  Iterable<T> entries,
  DateRange Function(T) range,
) {
  final indexed = entries.toList().asMap().entries.toList();
  indexed.sort((a, b) {
    final ar = range(a.value), br = range(b.value);
    if (ar.isCurrent != br.isCurrent) return ar.isCurrent ? -1 : 1;
    final ad = ar.endIso ?? ar.startIso ?? '';
    final bd = br.endIso ?? br.startIso ?? '';
    final compared = bd.compareTo(ad);
    return compared != 0 ? compared : a.key.compareTo(b.key);
  });
  return indexed.map((e) => e.value).toList();
}

ProjectEntry projectOfCustomEntry(CustomEntry entry) =>
    entry.project ??
    ProjectEntry(
      id: entry.id,
      title: entry.title,
      description: entry.content,
      dateRange: entry.dateRange,
      demoUrl: RegExp(r'github\.com|gitlab\.com').hasMatch(entry.url ?? '')
          ? null
          : entry.url,
      sourceUrl: RegExp(r'github\.com|gitlab\.com').hasMatch(entry.url ?? '')
          ? entry.url
          : null,
      media: (entry.imageUrl ?? '').isEmpty ? const [] : [entry.imageUrl!],
      visible: entry.visible,
    );

CustomEntry customEntryOfProject(ProjectEntry project) => CustomEntry(
  id: project.id,
  title: project.title ?? '',
  dateRange: project.dateRange,
  content: [
    if ((project.summary ?? '').isNotEmpty) project.summary!,
    ...project.resolvedDescriptions.map((e) => e.formatted),
    if (project.technologies.isNotEmpty) project.technologies.join(', '),
    if ((project.sourceUrl ?? '').isNotEmpty) project.sourceUrl!,
  ].join('\n'),
  url: [
    project.demoUrl,
    project.websiteUrl,
    project.sourceUrl,
  ].whereType<String>().where((url) => url.trim().isNotEmpty).firstOrNull,
  imageUrl: project.media.isEmpty ? null : project.media.first,
  visible: project.visible,
  project: project,
);
