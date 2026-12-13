/// Flattens a [ResolvedDocument] into an ordered list of text lines.
///
/// This is the reading order of the document, independent of any presentation:
/// the PDF exporters, the DOCX writer, the ATS text export, the validation
/// pass and the tests all consume it. Because it works on a *resolved*
/// document, hidden sections, hidden entries and empty sections are already
/// gone, so no caller can accidentally export them.
library;

import 'package:cv_portfolio_maker/core/domain/enums.dart';

import '../domain/document_models.dart';
import '../design/entry_heading.dart';
import '../design/skills_layout.dart';
import '../utils/project_links.dart';

import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';

/// One logical line of a resolved document.
class DocumentLine {
  const DocumentLine(
    this.text, {
    this.isHeading = false,
    this.level = 0,
    this.url,
    this.isBullet = false,
    this.role,
    this.contactLabel,
    this.boldPrefix,
    this.inlineLinks = const [],
    this.skillColumns = const [],
  });

  final String text;

  /// `true` for the document title and section headings.
  final bool isHeading;

  /// `0` document title, `1` section heading, `2` entry title, `3` body.
  final int level;

  /// Clickable target when the line represents a link.
  final String? url;

  /// `true` for free-text description lines, which export as list items.
  final bool isBullet;
  final String? role;
  final String? contactLabel;
  final String? boldPrefix;
  final List<ProjectHeadingLink> inlineLinks;
  final List<List<String>> skillColumns;

  @override
  String toString() => text;
}

/// Joins the non-empty parts of [parts] with `' · '`.
String joinParts(Iterable<String?> parts, {String separator = ' · '}) {
  final kept = <String>[];
  for (final part in parts) {
    final trimmed = part?.trim();
    if (trimmed != null && trimmed.isNotEmpty) kept.add(trimmed);
  }
  return kept.join(separator);
}

/// `true` when [text] contains Arabic-block code points (either logical or
/// already-shaped presentation forms).
bool containsArabicScript(String text) {
  for (final code in text.runes) {
    if ((code >= 0x0600 && code <= 0x06FF) ||
        (code >= 0x0750 && code <= 0x077F) ||
        (code >= 0xFB50 && code <= 0xFEFF)) {
      return true;
    }
  }
  return false;
}

/// Flattens [resolved] into reading order.
List<DocumentLine> flattenDocument(
  ResolvedDocument resolved, {
  String languageCode = 'en',
}) {
  final lines = <DocumentLine>[];
  final details = resolved.details;

  final name = details.fullName?.trim();
  if (name != null && name.isNotEmpty) {
    lines.add(DocumentLine(name, isHeading: true, level: 0));
  }
  final title = details.professionalTitle?.trim();
  if (title != null && title.isNotEmpty) {
    lines.add(DocumentLine(title, level: 1, role: 'professionalTitle'));
  }
  for (final contact in resolved.contacts) {
    lines.add(
      DocumentLine(
        contact.text(),
        url: contact.url,
        level: 3,
        role: 'contact',
        contactLabel: contact.label,
      ),
    );
  }
  final summary = resolved.summary.trim();
  if (summary.isNotEmpty) {
    lines.add(DocumentLine(resolved.summaryTitle, isHeading: true, level: 1));
    lines.add(DocumentLine(summary, level: 3, role: 'profileSummary'));
  }

  for (final section in resolved.sections) {
    if (section.isPageBreak) continue;
    lines.add(DocumentLine(section.title, isHeading: true, level: 1));
    final start = lines.length;
    _appendSection(lines, section, languageCode, resolved.design.presentation);
    if ({
      SectionKind.experience,
      SectionKind.education,
      SectionKind.certificates,
      SectionKind.courses,
      SectionKind.awards,
      SectionKind.volunteer,
      SectionKind.publications,
    }.contains(section.config.kind)) {
      for (var i = start + 1; i < lines.length; i++) {
        final line = lines[i];
        if (lines[i - 1].level == 2 &&
            line.level == 3 &&
            !line.isBullet &&
            line.role == null) {
          lines[i] = DocumentLine(
            line.text,
            level: line.level,
            url: line.url,
            role: 'entryMeta',
          );
        }
      }
    }
  }
  return lines
      .where((l) => l.text.trim().isNotEmpty || l.role == 'customImage')
      .toList();
}

/// Appends the entries of one resolved section.
void _appendSection(
  List<DocumentLine> lines,
  ResolvedSection section,
  String languageCode,
  PresentationConfig presentation,
) {
  void entryHeading(
    String title,
    String metadata, {
    String organization = '',
    List<ProjectHeadingLink> links = const [],
  }) {
    final content = EntryHeadingContent.resolve(
      title: title,
      metadata: metadata,
      organization: organization,
      presentation: presentation,
    );
    lines.add(
      DocumentLine(
        content.title,
        isHeading: true,
        level: 2,
        inlineLinks: presentation.showEntryLinkIcons ? links : const [],
      ),
    );
    if (content.metadata.isNotEmpty) {
      lines.add(DocumentLine(content.metadata, level: 3, role: 'entryMeta'));
    }
    if (content.organization.isNotEmpty) {
      lines.add(
        DocumentLine(content.organization, level: 3, role: 'entryOrganization'),
      );
    }
  }

  switch (section.config.kind) {
    case SectionKind.experience:
      for (final e in section.experiences) {
        entryHeading(
          e.position ?? '',
          joinParts([e.dateRange.format(), e.location, e.employmentType]),
          organization: e.company ?? '',
          links: entryHeadingLinks(e.links),
        );
        for (final d in e.resolvedDescriptions) {
          if (d.text.trim().isNotEmpty) {
            lines.add(
              DocumentLine(
                d.formatted,
                level: 3,
                isBullet: true,
                boldPrefix: d.label.trim().isEmpty
                    ? null
                    : '${d.label.trim()}: ',
              ),
            );
          }
        }
      }

    case SectionKind.education:
      for (final e in section.education) {
        entryHeading(
          joinParts([e.qualification, e.fieldOfStudy]),
          joinParts([e.dateRange.format(), e.location]),
          organization: e.institution ?? '',
          links: entryHeadingLinks(e.links),
        );
        if (e.grade != null && e.grade!.trim().isNotEmpty) {
          lines.add(DocumentLine(e.grade!.trim(), level: 3));
        }
        if (e.description != null && e.description!.trim().isNotEmpty) {
          lines.add(DocumentLine(e.description!.trim(), level: 3));
        }
      }

    case SectionKind.skills:
      for (final group in skillsLayout(section.skills, presentation)) {
        final columns = [
          for (final column in group.columns)
            [for (final skill in column) skill.name!.trim()],
        ];
        final names = columns.expand((c) => c).join(', ');
        lines.add(
          DocumentLine(
            group.title == null ? names : '${group.title}: $names',
            level: 3,
            boldPrefix: group.title == null ? null : '${group.title}: ',
            role: presentation.skillsStyle == 'columns'
                ? 'skillColumns'
                : 'skillRow',
            skillColumns: presentation.skillsStyle == 'columns'
                ? columns
                : const [],
          ),
        );
      }

    case SectionKind.languages:
      final columns = [
        for (final column in languageColumns(section.languages, presentation))
          [
            for (final language in column)
              joinParts([
                language.name,
                proficiencyLabel(
                  language.proficiency,
                  languageCode: languageCode,
                ),
              ]),
          ],
      ];
      if (columns.isNotEmpty) {
        lines.add(
          DocumentLine(
            columns.expand((c) => c).join(', '),
            level: 3,
            role: 'skillColumns',
            skillColumns: columns,
          ),
        );
      }

    case SectionKind.certificates:
      for (final c in section.certificates) {
        entryHeading(
          joinParts([c.name, c.issuer]),
          c.dateRange.format(),
          links: entryHeadingLinks([c.credentialUrl ?? '']),
        );
      }

    case SectionKind.courses:
      for (final c in section.courses) {
        entryHeading(
          joinParts([c.name, c.institution]),
          c.dateRange.format(),
          links: entryHeadingLinks([c.credentialUrl ?? '']),
        );
      }

    case SectionKind.awards:
      for (final a in section.awards) {
        lines.add(DocumentLine(joinParts([a.name, a.issuer]), level: 2));
        lines.add(DocumentLine(a.dateRange.format(), level: 3));
        if (a.description != null && a.description!.trim().isNotEmpty) {
          lines.add(DocumentLine(a.description!.trim(), level: 3));
        }
      }

    case SectionKind.volunteer:
      for (final v in section.volunteer) {
        lines.add(DocumentLine(joinParts([v.role, v.organization]), level: 2));
        lines.add(
          DocumentLine(joinParts([v.location, v.dateRange.format()]), level: 3),
        );
        for (final d in v.descriptions) {
          if (d.trim().isNotEmpty) lines.add(DocumentLine(d.trim(), level: 3));
        }
      }

    case SectionKind.publications:
      for (final p in section.publications) {
        entryHeading(
          p.title ?? '',
          joinParts([p.venue, p.dateRange.format()]),
          links: entryHeadingLinks([p.credentialUrl ?? '']),
        );
      }

    case SectionKind.references:
      for (final r in section.references) {
        lines.add(DocumentLine(r.name ?? '', level: 2));
        lines.add(DocumentLine(r.relationship ?? '', level: 3));
        if (r.notes != null && r.notes!.trim().isNotEmpty) {
          lines.add(DocumentLine(r.notes!.trim(), level: 3));
        }
      }

    case SectionKind.projects:
      for (final p in section.projects) {
        lines.add(
          DocumentLine(
            p.title ?? '',
            level: 2,
            inlineLinks: presentation.showEntryLinkIcons
                ? projectHeadingLinks(p)
                : const [],
          ),
        );
        if (!p.dateRange.isEmpty) {
          lines.add(
            DocumentLine(
              p.dateRange.format(languageCode: languageCode),
              level: 3,
              role: 'entryMeta',
            ),
          );
        }
        if (p.summary != null && p.summary!.trim().isNotEmpty) {
          lines.add(DocumentLine(p.summary!.trim(), level: 3));
        }
        for (final d in p.resolvedDescriptions) {
          if (d.text.trim().isNotEmpty) {
            lines.add(
              DocumentLine(
                d.formatted,
                level: 3,
                isBullet: true,
                boldPrefix: d.label.trim().isEmpty
                    ? null
                    : '${d.label.trim()}: ',
              ),
            );
          }
        }
        if (p.technologies.isNotEmpty) {
          lines.add(DocumentLine(p.technologies.join(', '), level: 3));
        }
      }

    case SectionKind.custom:
      for (final e in section.customEntries) {
        lines.add(
          DocumentLine(
            e.title,
            level: 2,
            inlineLinks: presentation.showEntryLinkIcons
                ? entryHeadingLinks([e.url ?? ''])
                : const [],
          ),
        );
        if (e.formatMetadata(languageCode: languageCode).isNotEmpty) {
          lines.add(
            DocumentLine(
              e.formatMetadata(languageCode: languageCode),
              level: 3,
              role: 'entryMeta',
            ),
          );
        }
        if ((e.imageUrl ?? '').isNotEmpty) {
          lines.add(
            DocumentLine('', level: 3, role: 'customImage', url: e.imageUrl),
          );
        }
        if (e.content != null && e.content!.trim().isNotEmpty) {
          lines.add(DocumentLine(e.content!.trim(), level: 3));
        }
      }

    case SectionKind.personalDetails:
    case SectionKind.profile:
    case SectionKind.pageBreak:
      break;
  }
}

/// The flattened document as a single block of text.
String plainText(ResolvedDocument resolved, {String languageCode = 'en'}) =>
    flattenDocument(resolved, languageCode: languageCode)
        .where((l) => l.role != 'customImage')
        .map(
          (l) => [l.text, ...l.inlineLinks.map((link) => link.url)].join(' '),
        )
        .join('\n');

/// `true` when the document contains Arabic text that needs a shaping font.
bool documentNeedsArabicFont(
  ResolvedDocument resolved, {
  String languageCode = 'en',
}) => containsArabicScript(plainText(resolved, languageCode: languageCode));

/// Whether the document contains any renderable content at all.
bool documentHasContent(ResolvedDocument resolved) =>
    flattenDocument(resolved).isNotEmpty;
