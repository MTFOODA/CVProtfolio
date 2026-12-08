import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/core/utils/entry_order.dart';
import 'package:cv_portfolio_maker/data/repositories.dart';

void main() {
  test('projects and project pages render newest first even with an old saved order', () {
    const profile = UserProfile(
      id: 'owner',
      projects: [
        ProjectEntry(
          id: 'old',
          title: 'Old',
          dateRange: DateRange(endIso: '2020-03-01'),
          featured: true,
        ),
        ProjectEntry(id: 'undated', title: 'Undated'),
        ProjectEntry(
          id: 'new',
          title: 'New',
          dateRange: DateRange(endIso: '2025-01-01'),
        ),
        ProjectEntry(
          id: 'current',
          title: 'Current',
          dateRange: DateRange(startIso: '2023-01-01', isCurrent: true),
        ),
      ],
      customSections: [
        CustomSection(
          id: 'custom',
          title: 'Mobile',
          category: CustomSectionCategory.projects,
          entries: [
            CustomEntry(
              id: 'a',
              title: 'Older',
              dateRange: DateRange(endIso: '2021-01-01'),
            ),
            CustomEntry(
              id: 'b',
              title: 'Newer',
              dateRange: DateRange(endIso: '2025-01-01'),
            ),
          ],
        ),
      ],
    );
    final resolved = ResolvedDocument.resolve(
      document: const CvDocument(
        id: 'd',
        ownerId: 'owner',
        title: 'CV',
        design: DocumentDesign(
          sections: [
            SectionConfig(
              id: 'p',
              kind: SectionKind.projects,
              entryOrder: ['old', 'new'],
            ),
          ],
        ),
      ),
      profile: profile,
      defaultTitle: defaultTitleEn,
    );
    expect(resolved.allProjects.map((p) => p.id), [
      'current',
      'new',
      'old',
      'undated',
    ]);
    expect(resolved.sections.first.projects.map((p) => p.id), [
      'current',
      'new',
      'old',
      'undated',
    ]);
    expect(resolved.sections.last.projects.map((e) => e.id), ['b', 'a']);
  });
  test('rich custom entries and selected page survive JSON round trips', () {
    final entry = customEntryOfProject(
      const ProjectEntry(
        id: 'e',
        title: 'App',
        summary: 'Summary',
        technologies: ['Dart'],
        sourceUrl: 'https://github.com/example/app',
        media: ['owner/cover.mp4'],
      ),
    );
    final draft = CvBuilderDraft(
      profile: UserProfile(
        id: 'owner',
        customSections: [
          CustomSection(id: 's', title: 'Mobile', entries: [entry]),
        ],
      ),
      step: 6,
      activeCustomSectionId: 's',
      sectionTitles: const {'projects': 'Work'},
      removedSections: const ['education'],
    );
    final restored = CvBuilderDraft.fromJson(draft.toJson());
    expect(restored.activeCustomSectionId, 's');
    expect(restored.sectionTitles['projects'], 'Work');
    expect(restored.removedSections, ['education']);
    expect(
      projectOfCustomEntry(
        restored.profile.customSections.single.entries.single,
      ).toJson(),
      entry.project!.toJson(),
    );
  });
}
