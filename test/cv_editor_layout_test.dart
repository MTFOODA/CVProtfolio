import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/session.dart';
import 'package:cv_portfolio_maker/core/design/skills_layout.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/export_fonts.dart';
import 'package:cv_portfolio_maker/core/export/export_service.dart';
import 'package:cv_portfolio_maker/core/render/document_view.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/data/auth/auth_service.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:cv_portfolio_maker/features/cv_design/design_controls.dart';
import 'package:cv_portfolio_maker/features/editor/document_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/arabic_font.dart';
import 'support/pdf_text.dart';

class _Session extends SessionController {
  @override
  Future<AuthUser?> build() async =>
      const AuthUser(id: 'owner', email: 'ada@example.test');
}

const _profile = UserProfile(
  id: 'owner',
  details: ProfileDetails(fullName: 'Ada'),
  experiences: [
    ExperienceEntry(
      id: 'job',
      position: 'Engineer',
      dateRange: DateRange(startIso: '2026-09-01', endIso: '2026-10-01'),
    ),
  ],
  skills: [
    SkillEntry(id: 'dart', name: 'Dart', category: 'Technical Skills'),
    SkillEntry(id: 'flutter', name: 'Flutter', category: 'Technical Skills'),
    SkillEntry(id: 'git', name: 'Git', category: 'Tools'),
    SkillEntry(id: 'sql', name: 'SQL', category: 'Technical Skills'),
    SkillEntry(id: 'team', name: 'Teamwork', category: 'Personal Skills'),
    SkillEntry(id: 'hidden', name: 'Invisible skill', visible: false),
  ],
  customSections: [
    CustomSection(
      id: 'mobile',
      title: 'Mobile Work',
      category: CustomSectionCategory.projects,
      entries: [CustomEntry(id: 'app', title: 'App')],
    ),
  ],
);
const _document = CvDocument(
  id: 'cv',
  ownerId: 'owner',
  title: 'Ada CV',
  profileSnapshot: _profile,
  design: DocumentDesign(
    sections: [
      SectionConfig(id: 'experience', kind: SectionKind.experience),
      SectionConfig(id: 'education', kind: SectionKind.education),
      SectionConfig(id: 'projects', kind: SectionKind.projects),
      SectionConfig(id: 'skills', kind: SectionKind.skills),
      SectionConfig(
        id: 'mobile',
        kind: SectionKind.custom,
        customSectionId: 'mobile',
      ),
    ],
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 35; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  test('skill columns paginate without leaving the heading behind or dropping items', () async {
    final exporter = DocumentExporter(
      fonts: GoogleFontSource(
        assetBundle: DiskAssetBundle(),
        arabicCandidates: const [],
      ),
    );
    final profile = UserProfile(
      id: 'owner',
      details: ProfileDetails(
        fullName: 'Alex Morgan',
        summary: List.filled(
          8,
          'Builds reliable applications with clear architecture and dependable operations.',
        ).join(' '),
      ),
      skills: [
        for (var i = 0; i < 90; i++)
          SkillEntry(
            id: 'skill-$i',
            name: 'Skill ${i.toString().padLeft(2, '0')} networking technology',
          ),
      ],
    );
    const document = CvDocument(
      id: 'pagination',
      ownerId: 'owner',
      title: 'CV',
      design: DocumentDesign(
        sections: [
          SectionConfig(id: 'profile', kind: SectionKind.profile),
          SectionConfig(id: 'skills', kind: SectionKind.skills),
        ],
        presentation: PresentationConfig(
          skillsStyle: 'columns',
          skillsColumns: 3,
        ),
      ),
    );
    final pdf = await exporter.export(
      document: document,
      profile: profile,
      mode: ExportMode.designed,
      languageCode: 'en',
    );
    final pages = extractPdfPageTexts(pdf.bytes)
        .map((text) => text.replaceAll(RegExp(r'\s+'), ' '))
        .toList();
    expect(pages.length, greaterThan(1));
    final headingPage = pages.indexWhere((text) => text.contains('Skills'));
    expect(pages[headingPage], contains('Skill 00 networking technology'));
    final text = pages.join(' ');
    for (var i = 0; i < 90; i++) {
      expect(
        text,
        contains('Skill ${i.toString().padLeft(2, '0')} networking technology'),
      );
    }
  });
  testWidgets(
    'skills fill two or three vertical columns and groups use one comma paragraph',
    (tester) async {
      for (final rtl in [false, true]) {
        for (final columns in [2, 3]) {
          final document = _document.copyWith(
            design: _document.design.copyWith(
              presentation: PresentationConfig(
                skillsStyle: 'columns',
                skillsColumns: columns,
              ),
            ),
          );
          final resolved = ResolvedDocument.resolve(
            document: document,
            profile: _profile,
            defaultTitle: defaultTitleResolver('en'),
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: SizedBox(
                      width: 450,
                      child: DocumentView(resolved: resolved),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final dart = tester.getTopLeft(find.text('Dart'));
          final flutter = tester.getTopLeft(find.text('Flutter'));
          final nextColumn = tester.getTopLeft(
            find.text(columns == 2 ? 'SQL' : 'Git'),
          );
          expect(dart.dx, closeTo(flutter.dx, .1));
          expect(flutter.dy, greaterThan(dart.dy));
          expect(nextColumn.dy, closeTo(dart.dy, .1));
          expect((nextColumn.dx - dart.dx).abs(), greaterThan(50));
          expect(find.text('\u2022'), findsNWidgets(5));
          expect(tester.takeException(), isNull);
        }
      }
      final document = _document.copyWith(
        design: _document.design.copyWith(
          presentation: const PresentationConfig(skillsStyle: 'grouped'),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DocumentView(
              resolved: ResolvedDocument.resolve(
                document: document,
                profile: _profile,
                defaultTitle: defaultTitleResolver('en'),
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('Technical Skills: Dart, Flutter, SQL', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Tools: Git', findRichText: true), findsOneWidget);
      expect(
        find.text('Personal Skills: Teamwork', findRichText: true),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  test('skills groups and balanced columns retain every visible skill and round-trip per CV', () {
    const config = PresentationConfig(
      skillsStyle: 'grouped',
      skillGroups: {'dart': 'Mobile Languages'},
    );
    final restored = PresentationConfig.fromJson(config.toJson());
    expect(restored.skillGroups, {'dart': 'Mobile Languages'});
    final groups = skillsLayout(_profile.skills, restored);
    expect(groups.map((g) => g.title), [
      'Mobile Languages',
      'Technical Skills',
      'Tools',
      'Personal Skills',
    ]);
    for (var columns = 2; columns <= 3; columns++) {
      final plan = skillsLayout(
        _profile.skills,
        config.copyWith(skillsStyle: 'columns', skillsColumns: columns),
      );
      expect(plan.single.columns.length, columns);
      expect(plan.single.columns.expand((r) => r).map((s) => s.name), [
        'Dart',
        'Flutter',
        'Git',
        'SQL',
        'Teamwork',
      ]);
    }
    expect(PresentationConfig.fromJson({}).skillsStyle, 'columns');
    expect(
      PresentationConfig.fromJson({'skillsStyle': 'chips'}).skillsStyle,
      'columns',
    );
    final migrated = PresentationConfig.fromJson({
      'skillsStyle': 'rows',
      'skillsRows': 1,
    });
    expect(migrated.skillsStyle, 'columns');
    expect(migrated.skillsColumns, 2);
    expect(PresentationConfig.fromJson({'skillsRows': 99}).skillsColumns, 3);
  });

  testWidgets(
    'right dates account for inherited letter spacing and never clip their final digits',
    (tester) async {
      final document = _document.copyWith(
        design: _document.design.copyWith(
          presentation: const PresentationConfig(dateLocationPosition: 'right'),
        ),
      );
      final resolved = ResolvedDocument.resolve(
        document: document,
        profile: _profile,
        defaultTitle: defaultTitleResolver('en'),
      );
      for (final width in [600.0, 220.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DefaultTextStyle(
                style: const TextStyle(letterSpacing: 2),
                child: SizedBox(
                  width: width,
                  child: DocumentView(resolved: resolved),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final paragraph = tester.renderObject<RenderParagraph>(
          find.text('Sep 2026 - Oct 2026'),
        );
        expect(
          paragraph.size.width + .1,
          greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
        );
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'CV layout controls stay open, list only populated sections and persist ordering and skill options',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final directory = Directory.systemTemp.createTempSync('cv_layout_');
      final backend = LocalBackend(LocalStore.forDirectory(directory));
      await tester.runAsync(() async {
        await backend.saveProfile(_profile);
        await backend.saveDocument(_document);
      });
      final container = ProviderContainer(
        overrides: [
          backendProvider.overrideWithValue(
            LocalBackendOrSupabase.local(backend),
          ),
          sessionProvider2.overrideWith(_Session.new),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await directory.delete(recursive: true);
      });
      Future<void> mount() async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: DocumentEditorScreen(documentId: 'cv'),
            ),
          ),
        );
        await _settle(tester);
      }

      await mount();
      expect(
        tester
            .widgetList<DesignCard>(find.byType(DesignCard))
            .map((c) => c.title),
        [
          'Document title',
          'Change section layout',
          'Font',
          'Font Size',
          'Spacing',
          'Date & Location Position',
          'Header',
          'CV Icons',
          'Skills display',
          'Language display',
        ],
      );
      expect(find.text('Current style'), findsNothing);
      expect(find.text('Document layout & sections'), findsNothing);
      expect(find.widgetWithText(DesignCard, 'Layout'), findsNothing);
      expect(find.byType(SegmentedButton<LayoutMode>), findsNothing);
      final order = find.widgetWithText(DesignCard, 'Change section layout');
      await tester.ensureVisible(order);
      expect(
        find.descendant(
          of: order,
          matching: find.text('Professional Experience'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: order, matching: find.text('Skills')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: order, matching: find.text('Mobile Work')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: order, matching: find.text('Projects')),
        findsNothing,
      );
      expect(
        find.descendant(of: order, matching: find.text('Education')),
        findsNothing,
      );
      expect(
        find.descendant(of: order, matching: find.byType(Switch)),
        findsNothing,
      );
      expect(
        find.descendant(of: order, matching: find.byType(TextFormField)),
        findsNothing,
      );
      expect(
        find.descendant(
          of: order,
          matching: find.byType(DropdownButton<ColumnSlot>),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('section-up:skills')));
      await tester.pumpAndSettle();
      expect(
        tester
            .getTopLeft(find.byKey(const ValueKey('cv-section-order:skills')))
            .dy,
        lessThan(
          tester
              .getTopLeft(
                find.byKey(const ValueKey('cv-section-order:experience')),
              )
              .dy,
        ),
      );
      final grouped = find.widgetWithText(ChoiceChip, 'Named groups');
      await tester.ensureVisible(grouped);
      await tester.tap(grouped);
      await tester.pumpAndSettle();
      final group = find.byKey(const ValueKey('skill-group:dart'));
      await tester.ensureVisible(group);
      await tester.enterText(group, 'My Languages');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save design'));
      await _settle(tester);
      var saved = await tester.runAsync(
        () => backend.loadDocument('cv', 'owner'),
      );
      expect(saved!.design.presentation.skillGroups['dart'], 'My Languages');
      expect(
        saved.design.sections.indexWhere((s) => s.id == 'skills'),
        lessThan(saved.design.sections.indexWhere((s) => s.id == 'experience')),
      );
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      await mount();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('skill-group:dart')))
            .controller!
            .text,
        'My Languages',
      );
      final rows = find.widgetWithText(ChoiceChip, 'Vertical columns');
      await tester.ensureVisible(rows);
      await tester.tap(rows);
      await tester.pumpAndSettle();
      final three = find.descendant(
        of: find.widgetWithText(DesignCard, 'Skills display'),
        matching: find.widgetWithText(ChoiceChip, 'Three columns'),
      );
      await tester.ensureVisible(three);
      await tester.tap(three);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Save design'));
      await _settle(tester);
      saved = await tester.runAsync(() => backend.loadDocument('cv', 'owner'));
      expect(saved!.design.presentation.skillsStyle, 'columns');
      expect(saved.design.presentation.skillsColumns, 3);
      expect(saved.profileSnapshot!.toJson(), _profile.toJson());
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
    },
  );

  test('PDF and Word preserve skill group names, comma lists and configured columns', () async {
    final exporter = DocumentExporter(
      fonts: GoogleFontSource(
        assetBundle: DiskAssetBundle(),
        arabicCandidates: const [],
      ),
    );
    for (final style in ['chips', 'grouped', 'comma', 'columns']) {
      final document = _document.copyWith(
        design: _document.design.copyWith(
          presentation: PresentationConfig(
            skillsStyle: style,
            skillsColumns: 3,
            skillGroups: const {'dart': 'Mobile Languages'},
          ),
        ),
      );
      final pdf = await exporter.export(
        document: document,
        profile: _profile,
        mode: ExportMode.designed,
      );
      final text = extractNormalisedPdfText(pdf.bytes);
      for (final name in ['Dart', 'Flutter', 'Git', 'SQL', 'Teamwork']) {
        expect(text, contains(name));
      }
      expect(text, isNot(contains('Invisible skill')));
      final docx = await exporter.exportDocx(
        document: document,
        profile: _profile,
      );
      final xml = utf8.decode(
        ZipDecoder()
                .decodeBytes(docx.bytes)
                .findFile('word/document.xml')!
                .content
            as List<int>,
      );
      if (style == 'grouped') {
        expect(text, contains('Mobile Languages'));
        expect(xml, contains('Mobile Languages: '));
        expect(text, contains('Technical Skills: Flutter, SQL'));
      }
      if (style == 'comma') {
        expect(xml, contains('Dart, Flutter, Git, SQL, Teamwork'));
      }
      if (style == 'columns') {
        final table = RegExp(r'<w:tbl>.*?</w:tbl>', dotAll: true)
            .allMatches(xml)
            .map((m) => m.group(0)!)
            .singleWhere((table) => table.contains('Dart'));
        expect(RegExp(r'<w:tc>').allMatches(table), hasLength(3));
        expect(RegExp(r'<w:numPr>').allMatches(table), hasLength(5));
        final cells = RegExp(
          r'<w:tc>.*?</w:tc>',
          dotAll: true,
        ).allMatches(table).map((m) => m.group(0)!).toList();
        expect(cells[0], contains('Dart'));
        expect(cells[0], contains('Flutter'));
        expect(cells[1], contains('Git'));
        expect(cells[1], contains('SQL'));
        expect(cells[2], contains('Teamwork'));
      }
    }
  });
}
