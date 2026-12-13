import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:cv_portfolio_maker/core/design/skills_layout.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/docx_builder.dart';
import 'package:cv_portfolio_maker/core/export/export_fonts.dart';
import 'package:cv_portfolio_maker/core/export/export_service.dart';
import 'package:cv_portfolio_maker/core/render/document_view.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/features/cv_design/cv_design_settings_screen.dart';
import 'package:cv_portfolio_maker/features/cv_design/design_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/arabic_font.dart';
import 'support/pdf_text.dart';

const profile = UserProfile(
  id: 'owner',
  details: ProfileDetails(fullName: 'Example Candidate'),
  languages: [
    LanguageEntry(id: 'ar', name: 'Arabic', proficiency: 5),
    LanguageEntry(id: 'en', name: 'English', proficiency: 2),
    LanguageEntry(id: 'fr', name: 'French'),
    LanguageEntry(id: 'de', name: 'German'),
    LanguageEntry(id: 'es', name: 'Spanish'),
    LanguageEntry(id: 'hidden', name: 'Hidden language', visible: false),
    LanguageEntry(id: 'empty', name: ' '),
  ],
);
CvDocument document(int columns) => CvDocument(
  id: 'languages',
  ownerId: 'owner',
  title: 'CV',
  profileSnapshot: profile,
  design: DocumentDesign(
    presentation: PresentationConfig(languagesColumns: columns),
    sections: const [
      SectionConfig(id: 'languages', kind: SectionKind.languages),
    ],
  ),
);
ResolvedDocument resolve(int columns) => ResolvedDocument.resolve(
  document: document(columns),
  profile: profile,
  defaultTitle: defaultTitleResolver('en'),
);

void main() {
  test('language columns migrate, round-trip and preserve every visible language in vertical order', () {
    expect(PresentationConfig.fromJson({}).languagesColumns, 2);
    expect(
      PresentationConfig.fromJson({'languagesColumns': 99}).languagesColumns,
      3,
    );
    expect(
      PresentationConfig.fromJson({'languagesColumns': 1}).languagesColumns,
      2,
    );
    expect(
      const PresentationConfig(skillsStyle: 'chips').skillsStyle,
      'columns',
    );
    for (final count in [2, 3]) {
      final config = PresentationConfig.fromJson(
        PresentationConfig(languagesColumns: count, skillsColumns: 2).toJson(),
      );
      expect(config.languagesColumns, count);
      expect(config.skillsColumns, 2);
      final columns = languageColumns(profile.languages, config);
      expect(columns, hasLength(count));
      expect(
        columns.first.map((l) => l.name),
        count == 2 ? ['Arabic', 'English', 'French'] : ['Arabic', 'English'],
      );
      expect(columns.expand((c) => c).map((l) => l.name), [
        'Arabic',
        'English',
        'French',
        'German',
        'Spanish',
      ]);
    }
  });
  testWidgets(
    'preview uses bullets in two or three vertical columns, including RTL',
    (tester) async {
      for (final rtl in [false, true]) {
        for (final count in [2, 3]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Directionality(
                textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                child: Scaffold(
                  body: SingleChildScrollView(
                    child: DocumentView(resolved: resolve(count)),
                  ),
                ),
              ),
            ),
          );
          final arabic = find.text('Arabic · Native');
          final english = find.text('English · Intermediate');
          final next = find.text(count == 2 ? 'German' : 'French');
          expect(
            tester.getTopLeft(arabic).dx,
            closeTo(tester.getTopLeft(english).dx, .1),
          );
          expect(
            tester.getTopLeft(english).dy,
            greaterThan(tester.getTopLeft(arabic).dy),
          );
          expect(
            tester.getTopLeft(next).dy,
            closeTo(tester.getTopLeft(arabic).dy, .1),
          );
          expect(
            (tester.getTopLeft(next).dx - tester.getTopLeft(arabic).dx).abs(),
            greaterThan(50),
          );
          expect(find.text('\u2022'), findsNWidgets(5));
          expect(find.text('Hidden language'), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );
  testWidgets(
    'language controls update independently from skills in the same design draft',
    (tester) async {
      final draft = ValueNotifier(document(2).design);
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: CvDesignSettingsScreen(
            document: document(2),
            profile: profile,
            design: draft,
            onSave: () async => true,
          ),
        ),
      );
      final three = find.descendant(
        of: find.widgetWithText(DesignCard, 'Language display'),
        matching: find.widgetWithText(ChoiceChip, 'Three columns'),
      );
      await tester.ensureVisible(three);
      await tester.tap(three);
      await tester.pumpAndSettle();
      expect(draft.value.presentation.languagesColumns, 3);
      expect(draft.value.presentation.skillsColumns, 2);
      expect(find.text('Current style'), findsNothing);
    },
  );
  test('PDF and Word keep language text, proficiency, bullets and configured columns', () async {
    final exporter = DocumentExporter(
      fonts: GoogleFontSource(
        assetBundle: DiskAssetBundle(),
        arabicCandidates: const [],
      ),
    );
    for (final count in [2, 3]) {
      final bytes = const DocxDocumentBuilder().build(
        DocxBuildRequest(resolved: resolve(count)),
      );
      final archive = ZipDecoder().decodeBytes(bytes);
      final xml = utf8.decode(
        archive.findFile('word/document.xml')!.content as List<int>,
      );
      expect(RegExp('<w:gridCol ').allMatches(xml), hasLength(count));
      expect(RegExp('<w:numPr>').allMatches(xml), hasLength(5));
      for (final mode in [ExportMode.designed, ExportMode.atsFriendly]) {
        final pdf = await exporter.export(
          document: document(count),
          profile: profile,
          mode: mode,
        );
        final pages = extractPdfPageTexts(pdf.bytes);
        for (final word in [
          'Arabic',
          'Native',
          'English',
          'Intermediate',
          'French',
          'German',
          'Spanish',
        ]) {
          expect(pages.join(' '), contains(word));
        }
        expect(pages.join(' '), isNot(contains('Hidden language')));
        final page = pages.indexWhere((p) => p.contains('Languages'));
        expect(pages[page], contains('Arabic'));
      }
    }
  });
}
