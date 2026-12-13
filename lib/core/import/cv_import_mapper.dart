/// Maps classified CV content onto the application's real profile models.
///
/// Nothing here writes to storage. [planCvImport] produces a reviewable plan;
/// [buildImportDraft] turns the user's reviewed choices into a [UserProfile]
/// that the existing CV wizard opens as a draft.
library;

import '../domain/profile_models.dart';
import '../utils/utils.dart';
import '../utils/entry_order.dart';
import '../utils/input_validation.dart';
import 'arabic_text_recovery.dart';
import 'cv_text_parser.dart';
import 'import_models.dart';
import 'import_text.dart';

/// Imports are new CVs, never a merge with a saved profile/CV. All extracted
/// entries remain selected, including similar titles from different periods.
/// Supplementary content uses the builder's editable custom entry model.
UserProfile buildNewCvImportDraft(
  ParsedCv cv, {
  required String userId,
  required String notesSectionTitle,
}) {
  final empty = UserProfile(id: userId);
  final plan = planCvImport(
    cv,
    empty,
    notesSectionTitle: notesSectionTitle,
    forBuilder: true,
  );
  return buildImportDraft(
    existing: empty,
    plan: plan,
    includedIds: plan.items.map((item) => item.id).toSet(),
    useImported: const {},
    notesSectionTitle: notesSectionTitle,
  );
}

/// Comparison key for duplicate detection. Case, diacritics, Arabic letter
/// variants, Arabic presentation glyphs, digit script, punctuation and spacing
/// are ignored, so "Acme, Inc." and "acme inc" compare equal while different
/// words never do.
String identityText(String value) {
  final folded = normalizeForMatch(
    normalizeArabicPresentation(normalizeDigits(value)),
  );
  return folded.replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');
}

/// Scalar profile fields that can conflict with existing values.
enum ImportConflictField {
  fullName,
  professionalTitle,
  email,
  phone,
  location,
  website,
  militaryStatus,
  summary,
}

/// An imported scalar value that differs from the existing profile.
/// The default resolution keeps the existing value.
class ImportConflict {
  const ImportConflict({
    required this.field,
    required this.existing,
    required this.imported,
  });

  final ImportConflictField field;
  final String existing;
  final String imported;
}

/// Something the reviewer should know about an item.
enum ImportNote {
  dateKeptAsText,
  separatorMissing,
  unknownLanguageLevel,
  unrecognizedContent,
  lowConfidenceSection,
}

/// One reviewable entry. [entry] is a real profile model (or a [CustomEntry]).
class ImportItem {
  const ImportItem({
    required this.id,
    required this.section,
    required this.sectionTitle,
    required this.title,
    required this.subtitle,
    required this.confidence,
    required this.isDuplicate,
    required this.notes,
    required this.entry,
    this.isUnrecognized = false,
  });

  final String id;
  final CvSectionKind section;

  /// The heading as written in the source (used for custom sections).
  final String sectionTitle;
  final String title;
  final String subtitle;
  final ImportConfidence confidence;

  /// True when an equivalent entry already exists or repeats earlier in the
  /// import. Duplicates are excluded by default.
  final bool isDuplicate;
  final List<ImportNote> notes;
  final Object entry;

  /// True for content kept in the "imported notes" custom section.
  final bool isUnrecognized;
}

class ImportPlan {
  const ImportPlan({
    required this.importedDetails,
    required this.conflicts,
    required this.items,
    this.warnings = const <ImportWarning>[],
    this.sourceText = '',
  });

  final ProfileDetails importedDetails;
  final List<ImportConflict> conflicts;
  final List<ImportItem> items;

  /// Extraction warnings to show above the review list.
  final List<ImportWarning> warnings;

  /// Extracted text in reading order, for review.
  final String sourceText;
}

/// Builds the review plan for [cv] against the user's [existing] profile.
///
/// [notesSectionTitle] names the custom section that keeps unrecognised
/// content; it is passed in so the UI can localise it.
ImportPlan planCvImport(
  ParsedCv cv,
  UserProfile existing, {
  required String notesSectionTitle,
  bool forBuilder = false,
}) {
  final header = cv.header;
  final summary = cv.sections
      .where((s) => s.kind == CvSectionKind.summary)
      .expand((s) => s.summaryLines)
      .join('\n\n');
  final imported = ProfileDetails(
    fullName: header.fullName?.value,
    professionalTitle: header.professionalTitle?.value,
    email: header.email?.value,
    phone: internationalPhone(header.phone?.value) ?? header.phone?.value,
    location: header.location?.value,
    website: header.website?.value,
    links: header.links.map((l) => l.value).toList(),
    linkLabels: header.linkLabels,
    militaryStatus: header.militaryStatus?.value,
    additionalPhones: [
      for (final phone in header.additionalPhones)
        internationalPhone(phone) ?? phone,
    ],
    summary: summary.isEmpty ? null : summary,
  );

  final conflicts = <ImportConflict>[];
  void checkConflict(
    ImportConflictField field,
    String? existingValue,
    String? importedValue,
  ) {
    if (importedValue == null || importedValue.trim().isEmpty) return;
    final current = existingValue?.trim() ?? '';
    if (current.isEmpty) return;
    if (normalizeForMatch(current) == normalizeForMatch(importedValue)) return;
    conflicts.add(
      ImportConflict(
        field: field,
        existing: current,
        imported: importedValue.trim(),
      ),
    );
  }

  final old = existing.details;
  checkConflict(ImportConflictField.fullName, old.fullName, imported.fullName);
  checkConflict(
    ImportConflictField.professionalTitle,
    old.professionalTitle,
    imported.professionalTitle,
  );
  checkConflict(ImportConflictField.email, old.email, imported.email);
  checkConflict(
    ImportConflictField.phone,
    old.phone,
    imported.phone == null ? null : normalizeDigits(imported.phone!),
  );
  checkConflict(ImportConflictField.location, old.location, imported.location);
  checkConflict(ImportConflictField.website, old.website, imported.website);
  checkConflict(
    ImportConflictField.militaryStatus,
    old.militaryStatus,
    imported.militaryStatus,
  );
  checkConflict(ImportConflictField.summary, old.summary, imported.summary);

  final keys = <String>{};
  for (final key in _existingKeys(existing)) {
    keys.add(key);
  }

  final items = <ImportItem>[];
  final unrecognized = <ImportItem>[];

  for (final section in cv.sections) {
    if (section.kind == CvSectionKind.summary) continue;
    final built = _itemsForSection(section, forBuilder: forBuilder);
    for (final item in built.items) {
      items.add(_withDuplicate(item, keys));
    }
    for (final item in built.extras) {
      unrecognized.add(_withDuplicate(item, keys));
    }
  }

  for (final line in header.unmatchedLines) {
    unrecognized.add(
      ImportItem(
        id: newId(),
        section: CvSectionKind.custom,
        sectionTitle: notesSectionTitle,
        title: line.length > 60 ? '${line.substring(0, 57)}...' : line,
        subtitle: '',
        confidence: ImportConfidence.low,
        isDuplicate: false,
        notes: const [ImportNote.unrecognizedContent],
        entry: CustomEntry(
          id: newId(),
          title: line.length > 60 ? '${line.substring(0, 57)}...' : line,
          content: line.length > 60 ? line : null,
        ),
        isUnrecognized: true,
      ),
    );
  }

  return ImportPlan(
    importedDetails: imported,
    conflicts: conflicts,
    items: [...items, ...unrecognized],
    warnings: cv.warnings,
    sourceText: cv.sourceText,
  );
}

/// Builds the draft profile opened by the wizard.
///
/// Personal fields are seeded from the existing profile (or the imported value
/// when the user chose it) so the wizard's merge on Generate does not change
/// anything the user did not choose. Only [includedIds] become entries.
UserProfile buildImportDraft({
  required UserProfile existing,
  required ImportPlan plan,
  required Set<String> includedIds,
  required Set<ImportConflictField> useImported,
  required String notesSectionTitle,
  List<ImportItem>? items,
}) {
  String? pick(ImportConflictField field, String? current, String? imported) {
    final hasConflict = plan.conflicts.any((c) => c.field == field);
    if (hasConflict) return useImported.contains(field) ? imported : current;
    final keep = current?.trim();
    if (keep != null && keep.isNotEmpty) return current;
    return imported;
  }

  final old = existing.details;
  final imported = plan.importedDetails;
  final links = <String>[
    ...old.links,
    for (final link in imported.links)
      if (!old.links.contains(link)) link,
  ];
  final details = ProfileDetails(
    fullName: pick(
      ImportConflictField.fullName,
      old.fullName,
      imported.fullName,
    ),
    professionalTitle: pick(
      ImportConflictField.professionalTitle,
      old.professionalTitle,
      imported.professionalTitle,
    ),
    email: pick(ImportConflictField.email, old.email, imported.email),
    phone: pick(ImportConflictField.phone, old.phone, imported.phone),
    location: pick(
      ImportConflictField.location,
      old.location,
      imported.location,
    ),
    website: pick(ImportConflictField.website, old.website, imported.website),
    militaryStatus: pick(
      ImportConflictField.militaryStatus,
      old.militaryStatus,
      imported.militaryStatus,
    ),
    summary: pick(ImportConflictField.summary, old.summary, imported.summary),
    links: links,
    linkLabels: {...old.linkLabels, ...imported.linkLabels},
    additionalPhones: {
      ...old.additionalPhones,
      ...imported.additionalPhones,
    }.toList(),
    avatarUrl: old.avatarUrl,
  );

  final chosen = (items ?? plan.items)
      .where((i) => includedIds.contains(i.id))
      .toList();
  final experiences = <ExperienceEntry>[];
  final education = <EducationEntry>[];
  final skills = <SkillEntry>[];
  final languages = <LanguageEntry>[];
  final certificates = <CertificateEntry>[];
  final courses = <CourseEntry>[];
  final awards = <AwardEntry>[];
  final volunteer = <VolunteerEntry>[];
  final publications = <PublicationEntry>[];
  final references = <ReferenceEntry>[];
  final projects = <ProjectEntry>[];
  final customGroups = <String, List<CustomEntry>>{};
  final customCategories = <String, CustomSectionCategory>{};

  for (final item in chosen) {
    final entry = item.entry;
    if (item.isUnrecognized) {
      customGroups
          .putIfAbsent(notesSectionTitle, () => [])
          .add(entry as CustomEntry);
      continue;
    }
    switch (entry) {
      case ExperienceEntry():
        experiences.add(entry);
      case EducationEntry():
        education.add(entry);
      case SkillEntry():
        skills.add(entry);
      case LanguageEntry():
        languages.add(entry);
      case CertificateEntry():
        certificates.add(entry);
      case CourseEntry():
        courses.add(entry);
      case AwardEntry():
        awards.add(entry);
      case VolunteerEntry():
        volunteer.add(entry);
      case PublicationEntry():
        publications.add(entry);
      case ReferenceEntry():
        references.add(entry);
      case ProjectEntry():
        projects.add(entry);
      case CustomEntry():
        customGroups.putIfAbsent(item.sectionTitle, () => []).add(entry);
        customCategories[item.sectionTitle] =
            CustomSectionCategory.values
                .where((category) => category.name == item.section.name)
                .firstOrNull ??
            CustomSectionCategory.custom;
    }
  }

  final customSections = [
    for (final title in customGroups.keys)
      CustomSection(
        id: newId(),
        title: title,
        entries: customGroups[title]!,
        category: customCategories[title] ?? CustomSectionCategory.custom,
      ),
  ];

  return UserProfile(
    id: existing.id,
    details: details,
    experiences: experiences,
    education: education,
    skills: skills,
    languages: languages,
    certificates: certificates,
    courses: courses,
    awards: awards,
    volunteer: volunteer,
    publications: publications,
    references: references,
    projects: projects,
    customSections: customSections,
  );
}

class _SectionItems {
  const _SectionItems(this.items, this.extras);
  final List<ImportItem> items;
  final List<ImportItem> extras;
}

_SectionItems _itemsForSection(
  ParsedSection section, {
  bool forBuilder = false,
}) {
  final items = <ImportItem>[];
  final extras = <ImportItem>[];

  if (section.kind == CvSectionKind.skills ||
      section.kind == CvSectionKind.languages) {
    for (final entry in section.entries) {
      final lines = [
        ...entry.headerLines,
        ...entry.bodyLines,
        ...entry.bullets,
      ];
      for (final line in lines) {
        final skillPrefix = section.kind == CvSectionKind.skills
            ? RegExp(r'^([^:：]{2,50})[:：]\s*(.+)$').firstMatch(line)
            : null;
        final category = skillPrefix?.group(1)?.trim() ?? entry.groupTitle;
        final value = skillPrefix?.group(2)?.trim() ?? line;
        final parts = section.kind == CvSectionKind.skills
            ? _skillListItems(value)
            : _listItems(value);
        for (final part in parts) {
          if (section.kind == CvSectionKind.skills) {
            items.add(_skillItem(part, section, group: category));
          } else {
            items.add(_languageItem(part, section));
          }
        }
      }
    }
    return _SectionItems(items, extras);
  }

  for (final entry in section.entries) {
    final notes = <ImportNote>[];
    if (section.confidence == ImportConfidence.low) {
      notes.add(ImportNote.lowConfidenceSection);
    }
    final dateText = _dateText(entry, notes);
    final headers = entry.headerLines
        .map(_stripDates)
        .where((l) => l.isNotEmpty)
        .toList();
    final h0 = headers.isNotEmpty
        ? headers[0]
        : (entry.bullets.isNotEmpty ? entry.bullets.first : '');
    final h1 = headers.length > 1 ? headers[1] : '';
    final bodyAndBullets = [...entry.bodyLines, ...entry.bullets];
    final dateRange = _dateRange(entry);
    final urls = {
      ..._urls([...entry.headerLines, ...bodyAndBullets]),
      ...entry.links,
    }.toList();

    ImportItem build(
      Object value,
      String title,
      String subtitle, {
      List<ImportNote> extraNotes = const [],
    }) {
      if (forBuilder) {
        value = switch (value) {
          AwardEntry e => CustomEntry(
            id: e.id,
            title: e.name ?? '',
            issuer: e.issuer,
            dateRange: e.dateRange,
            content: e.description,
          ),
          VolunteerEntry e => CustomEntry(
            id: e.id,
            title: e.role ?? e.organization ?? '',
            issuer: e.organization,
            dateRange: e.dateRange,
            content: [
              if (e.location != null) e.location!,
              ...e.descriptions,
            ].join('\n'),
            url: urls.firstOrNull,
          ),
          ReferenceEntry e => CustomEntry(
            id: e.id,
            title: e.name ?? '',
            issuer: e.relationship,
            content: e.notes,
          ),
          _ => value,
        };
      }
      return ImportItem(
        id: newId(),
        section: section.kind,
        sectionTitle: section.title,
        title: title,
        subtitle: subtitle,
        confidence: _downgrade(entry.confidence, notes),
        isDuplicate: false,
        notes: [...notes, ...extraNotes],
        entry: value,
      );
    }

    switch (section.kind) {
      case CvSectionKind.experience:
        final split = _splitOrganization(h0);
        final position = split?.$1 ?? h0;
        final company = split?.$2 ?? h1;
        if (split == null && h1.isEmpty) notes.add(ImportNote.separatorMissing);
        final descriptions = [
          if (dateText != null) 'Dates: $dateText',
          ..._withoutLinkLines(bodyAndBullets, urls),
        ];
        items.add(
          build(
            ExperienceEntry(
              id: newId(),
              position: position.isEmpty ? null : position,
              company: company.isEmpty ? null : company,
              location: entry.location,
              dateRange: dateRange,
              descriptions: descriptions,
              links: urls,
            ),
            position.isEmpty ? company : position,
            [company, dateText ?? ''].where((s) => s.isNotEmpty).join(' · '),
          ),
        );
      case CvSectionKind.education:
        final split = _splitOrganization(h0);
        var institution = h1;
        var qualification = h0;
        if (split != null) {
          final firstIsInstitution =
              _institution.hasMatch(split.$1) &&
              !_institution.hasMatch(split.$2);
          qualification = firstIsInstitution ? split.$2 : split.$1;
          institution = firstIsInstitution ? split.$1 : split.$2;
        } else if (_institution.hasMatch(h0) && h1.isNotEmpty) {
          institution = h0;
          qualification = h1;
        } else if (h1.isEmpty) {
          notes.add(ImportNote.separatorMissing);
        }
        final gradeLine = [...entry.headerLines, ...bodyAndBullets]
            .map(_stripDates)
            .where(
              (l) => RegExp(
                r'\b(GPA|CGPA|grade|honou?rs?|المعدل|التقدير|الدرجة)\b|\d+(\.\d+)?\s*/\s*\d+|\d+(\.\d+)?\s*%',
                caseSensitive: false,
              ).hasMatch(l),
            )
            .firstOrNull;
        final gradeMatch = gradeLine == null
            ? null
            : RegExp(
                r'\b(?:CGPA|GPA|grade)\s*[:=]\s*([^,;\r\n]+)',
                caseSensitive: false,
              ).firstMatch(gradeLine);
        final fieldMatch = RegExp(
          r'\b(?:department|field(?: of study)?)\s*:\s*([^,;\r\n]+)',
          caseSensitive: false,
        ).firstMatch([...entry.headerLines, ...bodyAndBullets].join('\n'));
        final educationDetail = [
          if (dateText != null) 'Dates: $dateText',
          ..._withoutLinkLines(bodyAndBullets, urls).where(
            (line) =>
                gradeLine == null ||
                identityText(line) != identityText(gradeLine),
          ),
        ];
        items.add(
          build(
            EducationEntry(
              id: newId(),
              institution: institution.isEmpty ? null : institution,
              qualification: qualification.isEmpty ? null : qualification,
              dateRange: dateRange,
              grade: gradeMatch?.group(1)?.trim() ?? gradeLine,
              fieldOfStudy: fieldMatch?.group(1)?.trim(),
              location: entry.location,
              links: urls,
              description: educationDetail.isEmpty
                  ? null
                  : educationDetail.join('\n'),
            ),
            qualification.isEmpty ? institution : qualification,
            [
              institution,
              dateText ?? '',
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        );
      case CvSectionKind.certificates:
      case CvSectionKind.courses:
        final split = _splitSeparator(h0);
        final name = split?.$1 ?? h0;
        final issuer = split?.$2 ?? h1;
        final credentialId = _credentialId([
          ...entry.headerLines,
          ...entry.bodyLines,
        ]);
        final url = urls.isEmpty ? null : urls.first;
        // Header lines used for name/issuer are not repeated as leftovers.
        final usedHeaders = split != null ? 1 : (h1.isNotEmpty ? 2 : 1);
        final leftovers = [
          for (final line in [
            ...headers.skip(usedHeaders),
            if (dateText != null) 'Dates: $dateText',
            ...bodyAndBullets,
          ])
            if ((url == null || !line.contains(url)) &&
                (credentialId == null || !line.contains(credentialId)))
              line,
        ];
        if (name.isEmpty) continue;
        if (forBuilder) {
          items.add(
            build(
              CustomEntry(
                id: newId(),
                title: name,
                issuer: issuer.isEmpty ? null : issuer,
                dateRange: dateRange,
                credentialId: credentialId,
                url: url,
                content: leftovers.isEmpty ? null : leftovers.join('\n'),
              ),
              name,
              issuer,
            ),
          );
          continue;
        }
        if (section.kind == CvSectionKind.certificates) {
          items.add(
            build(
              CertificateEntry(
                id: newId(),
                name: name,
                issuer: issuer.isEmpty ? null : issuer,
                dateRange: dateRange,
                credentialId: credentialId,
                credentialUrl: url,
              ),
              name,
              issuer,
            ),
          );
        } else {
          items.add(
            build(
              CourseEntry(
                id: newId(),
                name: name,
                institution: issuer.isEmpty ? null : issuer,
                dateRange: dateRange,
                credentialUrl: url,
              ),
              name,
              issuer,
            ),
          );
        }
        if (leftovers.isNotEmpty) {
          extras.add(_extraItem(section, name, leftovers));
        }
      case CvSectionKind.awards:
        final split = _splitSeparator(h0);
        final name = split?.$1 ?? h0;
        final issuer = split?.$2 ?? h1;
        if (name.isEmpty) continue;
        final detailLines = [
          if (dateText != null) 'Dates: $dateText',
          ...bodyAndBullets,
        ];
        items.add(
          build(
            AwardEntry(
              id: newId(),
              name: name,
              issuer: issuer.isEmpty ? null : issuer,
              dateRange: dateRange,
              description: detailLines.isEmpty ? null : detailLines.join('\n'),
            ),
            name,
            [issuer, dateText ?? ''].where((s) => s.isNotEmpty).join(' · '),
          ),
        );
      case CvSectionKind.volunteer:
        final split = _splitOrganization(h0);
        final roleFirst = RegExp(
          r'\b(head|member|volunteer|coordinator|president|instructor|mentor)\b',
          caseSensitive: false,
        ).hasMatch(split?.$1 ?? '');
        final organization = (roleFirst ? split?.$2 : split?.$1) ?? h0;
        final role = (roleFirst ? split?.$1 : split?.$2) ?? h1;
        if (organization.isEmpty) continue;
        items.add(
          build(
            VolunteerEntry(
              id: newId(),
              organization: organization,
              role: role.isEmpty ? null : role,
              location: entry.location,
              dateRange: dateRange,
              descriptions: [
                if (dateText != null) 'Dates: $dateText',
                ...bodyAndBullets,
              ],
            ),
            organization,
            role,
          ),
        );
      case CvSectionKind.publications:
        if (h0.isEmpty) continue;
        final url = urls.isEmpty ? null : urls.first;
        if (forBuilder) {
          final content = [
            if (dateText != null) 'Dates: $dateText',
            ...bodyAndBullets,
          ];
          items.add(
            build(
              CustomEntry(
                id: newId(),
                title: h0,
                issuer: h1.isEmpty ? null : h1,
                dateRange: dateRange,
                url: url,
                content: content.isEmpty ? null : content.join('\n'),
              ),
              h0,
              h1,
            ),
          );
          continue;
        }
        items.add(
          build(
            PublicationEntry(
              id: newId(),
              title: h0,
              venue: h1.isEmpty ? null : h1,
              dateRange: dateRange,
              credentialUrl: url,
            ),
            h0,
            h1,
          ),
        );
        final leftovers = [
          if (dateText != null) 'Dates: $dateText',
          ...bodyAndBullets.where((l) => url == null || !l.contains(url)),
        ];
        if (leftovers.isNotEmpty) {
          extras.add(_extraItem(section, h0, leftovers));
        }
      case CvSectionKind.references:
        if (h0.isEmpty) continue;
        final detailLines = [
          if (dateText != null) 'Dates: $dateText',
          ...bodyAndBullets,
        ];
        items.add(
          build(
            ReferenceEntry(
              id: newId(),
              name: h0,
              relationship: h1.isEmpty ? null : h1,
              notes: detailLines.isEmpty ? null : detailLines.join('\n'),
            ),
            h0,
            h1,
          ),
        );
      case CvSectionKind.projects:
        if (h0.isEmpty) continue;
        final bodyText = _withoutLinkLines([
          if (h1.isNotEmpty) h1,
          ...entry.bodyLines,
        ], urls);
        final summaryLine = bodyText.isEmpty ? null : bodyText.join(' ');
        final sourceUrl = urls
            .where((u) => u.contains('github.com') || u.contains('gitlab.com'))
            .firstOrNull;
        final otherUrls = urls.where((u) => u != sourceUrl).toList();
        final demoUrl = otherUrls
            .where(
              (url) =>
                  RegExp(
                    r'drive\.google\.com|youtu\.?be|vimeo\.com',
                    caseSensitive: false,
                  ).hasMatch(url) ||
                  [...entry.headerLines, ...bodyAndBullets].any(
                    (line) =>
                        line.contains(url) &&
                        RegExp(
                          r'\b(demo|video|preview)\b|عرض|فيديو',
                          caseSensitive: false,
                        ).hasMatch(line),
                  ),
            )
            .firstOrNull;
        final websiteUrl = otherUrls.where((url) => url != demoUrl).firstOrNull;
        final project = ProjectEntry(
          id: newId(),
          title: h0,
          summary: summaryLine,
          description: [
            if (dateText != null) 'Dates: $dateText',
            ...urls.where(
              (url) =>
                  url != sourceUrl &&
                  url != demoUrl &&
                  url != websiteUrl &&
                  !bodyAndBullets.any((line) => line.contains(url)),
            ),
          ].where((line) => line.isNotEmpty).join('\n'),
          descriptionItems: entry.bullets.isEmpty
              ? null
              : [
                  for (final bullet in entry.bullets)
                    DescriptionItem(text: bullet),
                  if (dateText != null)
                    DescriptionItem(text: 'Dates: $dateText'),
                  for (final url in urls.where(
                    (url) =>
                        url != sourceUrl &&
                        url != demoUrl &&
                        url != websiteUrl &&
                        !bodyAndBullets.any((line) => line.contains(url)),
                  ))
                    DescriptionItem(text: url),
                ],
          dateRange: dateRange,
          sourceUrl: sourceUrl,
          demoUrl: demoUrl,
          websiteUrl: websiteUrl,
        );
        items.add(
          build(
            forBuilder && isSpecializedCvHeading(section.title)
                ? customEntryOfProject(project)
                : project,
            h0,
            dateText ?? '',
          ),
        );
      case CvSectionKind.custom:
        final title = h0.isEmpty ? section.title : h0;
        final content = [
          if (h1.isNotEmpty) h1,
          ...bodyAndBullets,
          if (dateText != null) 'Dates: $dateText',
        ].join('\n');
        items.add(
          build(
            CustomEntry(
              id: newId(),
              title: title,
              content: content.isEmpty ? null : content,
              dateRange: dateRange,
              url: urls.isEmpty ? null : urls.first,
            ),
            title,
            section.title,
          ),
        );
      case CvSectionKind.summary:
      case CvSectionKind.skills:
      case CvSectionKind.languages:
        break;
    }
  }
  return _SectionItems(items, extras);
}

final _institution = RegExp(
  r'university|college|school|institute|academy|جامعة|كلية|معهد|مدرسة|أكاديمية|اكاديمية',
  caseSensitive: false,
);

final _urlRegex = RegExp(
  r'(?:https?://|www\.)[^\s|,]+|(?:linkedin\.com|github\.com|gitlab\.com)/[^\s|,]+',
  caseSensitive: false,
);

List<String> _urls(List<String> lines) => [
  for (final line in lines)
    for (final match in _urlRegex.allMatches(line)) match.group(0)!,
];

List<String> _withoutLinkLines(List<String> lines, List<String> urls) => [
  for (var line in lines)
    if (!urls.any(
      (url) =>
          line.trim() == url ||
          RegExp(
            r'^(?:website|link|certificate|demo|source)\s*:\s*$',
            caseSensitive: false,
          ).hasMatch(line.replaceAll(url, '').trim()),
    ))
      line,
];

String? _credentialId(List<String> lines) {
  for (final line in lines) {
    final match = RegExp(
      r'(?:credential|certificate|license|licence|id|رقم|معرف)\s*(?:id|number|no\.?)?\s*[:#]\s*([A-Za-z0-9\-]{4,})',
      caseSensitive: false,
    ).firstMatch(line);
    if (match != null) return match.group(1);
  }
  return null;
}

/// Splits "A - B", "A at B", "A | B" once. Returns null when no separator.
(String, String)? _splitSeparator(String text) {
  final match = RegExp(
    r'\s+(?:at|@|-|–|—|\|)\s+|\s+في\s+',
    caseSensitive: false,
  ).firstMatch(text);
  if (match == null) return null;
  final left = text.substring(0, match.start).trim();
  final right = text.substring(match.end).trim();
  if (left.isEmpty || right.isEmpty) return null;
  return (left, right);
}

(String, String)? _splitOrganization(String text) {
  final separated = _splitSeparator(text);
  if (separated != null) return separated;
  final comma = text.indexOf(',');
  if (comma <= 0 || comma == text.length - 1) return null;
  return (text.substring(0, comma).trim(), text.substring(comma + 1).trim());
}

List<String> _skillListItems(String text) {
  if (RegExp(
    r'^(?:practical\s+configuration|familiarity\s+with|experience\s+(?:in|with))\b',
    caseSensitive: false,
  ).hasMatch(text)) {
    return [text.replaceFirst(RegExp(r'\.$'), '')];
  }
  return _listItems(text)
      .map(
        (part) => part
            .replaceFirst(RegExp(r'^and\s+', caseSensitive: false), '')
            .replaceFirst(RegExp(r'\.$'), '')
            .trim(),
      )
      .where((s) => s.isNotEmpty)
      .toList();
}

List<String> _listItems(String line) => line
    .split(line.contains('\t') ? RegExp(r'\t') : RegExp(r'[,،;|•]'))
    .map((s) => s.replaceFirst(RegExp(r'^[•·▪\-–*]\s*'), '').trim())
    .where((s) => s.isNotEmpty)
    .toList();

ImportItem _skillItem(String part, ParsedSection section, {String? group}) {
  final label = RegExp(r'^([^:：]{2,30})[:：]\s*(.+)$').firstMatch(part);
  final name = label == null ? part : label.group(2)!.trim();
  final category = group ?? label?.group(1)?.trim() ?? 'general';
  final long = name.length > 60;
  return ImportItem(
    id: newId(),
    section: section.kind,
    sectionTitle: section.title,
    title: name,
    subtitle: category == 'general' ? '' : category,
    confidence: long ? ImportConfidence.low : section.confidence,
    isDuplicate: false,
    notes: long ? const [ImportNote.lowConfidenceSection] : const [],
    entry: SkillEntry(id: newId(), name: name, category: category),
  );
}

ImportItem _languageItem(String part, ParsedSection section) {
  final match = RegExp(r'^(.+?)\s*[\(\-–—:]\s*(.+?)\)?$').firstMatch(part);
  if (match != null) {
    final level = _proficiency(match.group(2)!);
    if (level != null) {
      final name = match.group(1)!.trim();
      return ImportItem(
        id: newId(),
        section: section.kind,
        sectionTitle: section.title,
        title: name,
        subtitle: match.group(2)!.trim(),
        confidence: section.confidence,
        isDuplicate: false,
        notes: const [],
        entry: LanguageEntry(id: newId(), name: name, proficiency: level),
      );
    }
    return ImportItem(
      id: newId(),
      section: section.kind,
      sectionTitle: section.title,
      title: part,
      subtitle: '',
      confidence: ImportConfidence.medium,
      isDuplicate: false,
      notes: const [ImportNote.unknownLanguageLevel],
      entry: LanguageEntry(id: newId(), name: part),
    );
  }
  return ImportItem(
    id: newId(),
    section: section.kind,
    sectionTitle: section.title,
    title: part,
    subtitle: '',
    confidence: section.confidence,
    isDuplicate: false,
    notes: const [],
    entry: LanguageEntry(id: newId(), name: part),
  );
}

/// Maps explicit level words to [Proficiency] indices (1 = Beginner ... 5 =
/// Native). Unrecognised wording is never guessed.
int? _proficiency(String text) {
  final value = normalizeForMatch(text);
  if (RegExp(
    r'native|mother tongue|first language|لغة ام|اللغة الام|اصلي|اللغة الأم',
  ).hasMatch(value)) {
    return 5;
  }
  if (RegExp(r'expert|fluent|proficient|خبير|بطلاقة').hasMatch(value)) return 4;
  if (RegExp(r'advanced|متقدم').hasMatch(value)) return 3;
  if (RegExp(r'intermediate|متوسط').hasMatch(value)) return 2;
  if (RegExp(r'beginner|basic|elementary|مبتدئ|اساسي').hasMatch(value)) {
    return 1;
  }
  return null;
}

DateRange _dateRange(ParsedEntry entry) {
  final span = entry.dates;
  if (span == null || !span.isPrecise) return const DateRange();
  return DateRange(
    startIso: span.startIso,
    endIso: span.endIso,
    isCurrent: span.isCurrent,
  );
}

/// Returns the raw date text when a date could not be stored as a date, so it
/// is kept in the description instead of being lost or guessed.
String? _dateText(ParsedEntry entry, List<ImportNote> notes) {
  final span = entry.dates;
  if (span == null) return null;
  if (span.isPrecise) return null;
  notes.add(ImportNote.dateKeptAsText);
  return span.raw;
}

String _stripDates(String line) {
  final span = findDateSpan(line);
  if (span == null) return line.trim();
  return removeDateSpan(line, span);
}

ImportConfidence _downgrade(ImportConfidence base, List<ImportNote> notes) {
  if (notes.contains(ImportNote.lowConfidenceSection)) {
    return ImportConfidence.low;
  }
  if (notes.contains(ImportNote.separatorMissing) ||
      notes.contains(ImportNote.dateKeptAsText)) {
    return base == ImportConfidence.high ? ImportConfidence.medium : base;
  }
  return base;
}

ImportItem _extraItem(
  ParsedSection section,
  String title,
  List<String> lines,
) => ImportItem(
  id: newId(),
  section: section.kind,
  sectionTitle: section.title,
  title: title,
  subtitle: '',
  confidence: ImportConfidence.low,
  isDuplicate: false,
  notes: const [ImportNote.unrecognizedContent],
  isUnrecognized: true,
  entry: CustomEntry(id: newId(), title: title, content: lines.join('\n')),
);

ImportItem _withDuplicate(ImportItem item, Set<String> keys) {
  final key = _keyOfEntry(item.entry, item.sectionTitle);
  if (key == null) return item;
  final duplicate = keys.contains(key);
  keys.add(key);
  if (!duplicate) return item;
  return ImportItem(
    id: item.id,
    section: item.section,
    sectionTitle: item.sectionTitle,
    title: item.title,
    subtitle: item.subtitle,
    confidence: item.confidence,
    isDuplicate: true,
    notes: item.notes,
    entry: item.entry,
    isUnrecognized: item.isUnrecognized,
  );
}

Iterable<String> _existingKeys(UserProfile profile) sync* {
  for (final entry in [
    ...profile.experiences,
    ...profile.education,
    ...profile.skills,
    ...profile.languages,
    ...profile.certificates,
    ...profile.courses,
    ...profile.awards,
    ...profile.volunteer,
    ...profile.publications,
    ...profile.references,
    ...profile.projects,
  ]) {
    final key = _keyOfEntry(entry, '');
    if (key != null) yield key;
  }
}

/// Normalised identity for duplicate detection. Two entries with the same key
/// describe the same thing even when spacing, case or Arabic letter variants
/// differ. Returns null when the entry has too little identity to compare.
String? _keyOfEntry(Object entry, String sectionTitle) {
  String n(String? value) => identityText(value ?? '');
  String? compose(String kind, List<String> parts) {
    if (parts.every((p) => p.isEmpty)) return null;
    return '$kind|${parts.join('|')}';
  }

  return switch (entry) {
    ExperienceEntry() => compose('exp', [n(entry.company), n(entry.position)]),
    EducationEntry() => compose('edu', [
      n(entry.institution),
      n(entry.qualification),
    ]),
    SkillEntry() => compose('skill', [n(entry.name)]),
    LanguageEntry() => compose('lang', [n(entry.name)]),
    CertificateEntry() => compose('cert', [n(entry.name)]),
    CourseEntry() => compose('course', [n(entry.name)]),
    AwardEntry() => compose('award', [n(entry.name)]),
    VolunteerEntry() => compose('vol', [n(entry.organization), n(entry.role)]),
    PublicationEntry() => compose('pub', [n(entry.title)]),
    ReferenceEntry() => compose('ref', [n(entry.name)]),
    ProjectEntry() => compose('proj', [n(entry.title)]),
    CustomEntry() =>
      sectionTitle.isEmpty
          ? null
          : compose('custom', [n(sectionTitle), n(entry.title)]),
    _ => null,
  };
}
