import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:cv_portfolio_maker/core/design/cv_design_options.dart';
import 'package:cv_portfolio_maker/core/design/templates.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/export_fonts.dart';
import 'package:cv_portfolio_maker/core/export/export_service.dart';
import 'package:cv_portfolio_maker/core/export/pdf_style.dart';
import 'package:cv_portfolio_maker/core/render/document_view.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/features/cv_design/cv_design_settings_screen.dart';
import 'package:cv_portfolio_maker/features/cv_design/design_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'support/arabic_font.dart';
import 'support/pdf_text.dart';

const profile = UserProfile(
  id: 'owner',
  details: ProfileDetails(
    fullName: 'Example Candidate',
    professionalTitle: 'Software Engineer',
  ),
  experiences: [
    ExperienceEntry(
      id: 'job',
      position: 'Developer',
      company: 'Example Company',
      location: 'Cairo',
      dateRange: DateRange(startIso: '2024-01-01'),
      descriptions: ['Builds reliable applications.'],
    ),
  ],
);
const italic = TypographyConfig(
  nameItalic: true,
  professionalTitleItalic: true,
  sectionHeadingItalic: true,
  entryHeaderItalic: true,
  dateItalic: true,
);
CvDocument document(TypographyConfig t) => CvDocument(
  id: 'cv',
  ownerId: 'owner',
  title: 'CV',
  profileSnapshot: profile,
  design: DocumentDesign(
    typography: t,
    sections: const [
      SectionConfig(id: 'experience', kind: SectionKind.experience),
    ],
  ),
);

void main() {
  test(
    'italic flags round-trip independently without changing the base body font',
    () {
      expect(TypographyConfig.fromJson({}).nameItalic, isFalse);
      var design = const DocumentDesign();
      for (final control in CvDesignValue.values.take(6).skip(1)) {
        design = control.applyItalic(design, true);
        expect(control.italic(design.typography), isTrue);
      }
      expect(CvDesignValue.body.italic(design.typography), isNull);
      expect(design.typography.bodyFontSize, 10.5);
      final restored = CvDocument.fromJson(
        jsonDecode(jsonEncode(document(design.typography).toJson())),
      ).design.typography;
      expect(restored.toJson(), design.typography.toJson());
      expect(
        CvDesignValue.name.applyItalic(design, false).typography.nameItalic,
        isFalse,
      );
      expect(
        CvDesignValue.name.applyItalic(design, false).typography.dateItalic,
        isTrue,
      );
    },
  );
  test('legacy CV columns become one full-width reading order without losing design or content', () {
    final legacy = document(italic).toJson();
    final stored = legacy['design'] as Map;
    stored['layoutMode'] = 'mix';
    (stored['sections'] as List).single['slot'] = 'right';
    final restored = CvDocument.fromJson(legacy);
    expect(restored.design.layoutMode, LayoutMode.one);
    expect(restored.design.sections.single.slot, ColumnSlot.fullWidth);
    expect(restored.design.typography.toJson(), italic.toJson());
    expect(restored.profileSnapshot!.toJson(), profile.toJson());
    expect((restored.toJson()['design'] as Map)['layoutMode'], 'one');
    final portfolioJson =
        jsonDecode(jsonEncode(legacy)) as Map<String, dynamic>;
    portfolioJson['type'] = 'portfolio';
    final portfolio = CvDocument.fromJson(portfolioJson);
    expect(portfolio.design.layoutMode, LayoutMode.mix);
    expect(portfolio.design.sections.single.slot, ColumnSlot.right);
    for (final template in builtinTemplates) {
      expect(
        designForTemplate(template.id, DocumentType.cv).layoutMode,
        LayoutMode.one,
      );
    }
  });
  testWidgets(
    'name tracking stays open in Spacing and each eligible size has an independent checkbox',
    (tester) async {
      final draft = ValueNotifier(document(const TypographyConfig()).design);
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: CvDesignSettingsScreen(
            document: document(const TypographyConfig()),
            profile: profile,
            design: draft,
            onSave: () async => true,
          ),
        ),
      );
      expect(find.text('Advanced Settings'), findsNothing);
      expect(
        find.descendant(
          of: find.widgetWithText(DesignCard, 'Spacing'),
          matching: find.text('Name letter spacing'),
        ),
        findsOneWidget,
      );
      expect(find.byType(CheckboxListTile), findsNWidgets(5));
      expect(find.byKey(const ValueKey('cv-italic:body')), findsNothing);
      for (final control in CvDesignValue.values.take(6).skip(1)) {
        final box = find.byKey(ValueKey('cv-italic:${control.name}'));
        await tester.ensureVisible(box);
        await tester.tap(box);
        await tester.pumpAndSettle();
        expect(control.italic(draft.value.typography), isTrue);
      }
      final spacing = find.byKey(const ValueKey('cv-name-letter-spacing'));
      await tester.ensureVisible(spacing);
      tester.widget<Slider>(spacing).onChanged!(1.4);
      await tester.pumpAndSettle();
      expect(draft.value.typography.headingLetterSpacing, 1.4);
    },
  );
  testWidgets('preview applies italic only to the chosen text roles', (
    tester,
  ) async {
    final resolved = ResolvedDocument.resolve(
      document: document(italic),
      profile: profile,
      defaultTitle: defaultTitleResolver('en'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DocumentView(resolved: resolved)),
      ),
    );
    for (final text in [
      'Example Candidate',
      'Software Engineer',
      'Professional Experience',
      'Developer',
    ]) {
      expect(
        tester.widget<Text>(find.text(text)).style!.fontStyle,
        FontStyle.italic,
      );
    }
    final date = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').contains('Jan 2024'),
    );
    expect(tester.widget<Text>(date).style!.fontStyle, FontStyle.italic);
    expect(
      tester.widget<Text>(find.text('Example Company')).style!.fontStyle,
      isNot(FontStyle.italic),
    );
  });
  test('offline PDF uses italic faces and Word embeds all four styles with independent inline title formatting', () async {
    final fonts = GoogleFontSource(
      assetBundle: DiskAssetBundle(),
      arabicCandidates: const [],
    );
    final loaded = await fonts.load(headingFont: 'inter', needsArabic: true);
    expect(loaded.italic, isNot(same(loaded.regular)));
    expect(loaded.boldItalic, isNot(same(loaded.bold)));
    expect(loaded.italicFallback, isNotEmpty);
    final style = PdfStyle(
      design: document(italic).design,
      fonts: loaded,
      ats: false,
    );
    for (final value in [
      style.nameStyle(),
      style.subtitleStyle(),
      style.sectionStyle(),
      style.entryStyle(),
      style.dateStyle(),
    ]) {
      expect(value.fontStyle, pw.FontStyle.italic);
    }
    expect(style.style().fontStyle, pw.FontStyle.normal);
    final exporter = DocumentExporter(fonts: fonts);
    final pdf = await exporter.export(
      document: document(italic),
      profile: profile,
      mode: ExportMode.designed,
    );
    expect(extractPdfText(pdf.bytes), contains('Developer'));
    final word = await exporter.exportDocx(
      document: document(italic).copyWith(
        design: document(italic).design.copyWith(
          typography: italic.copyWith(professionalTitleItalic: false),
          presentation: const PresentationConfig(identityArrangement: 'inline'),
        ),
      ),
      profile: profile,
    );
    final zip = ZipDecoder().decodeBytes(word.bytes);
    String part(String path) =>
        utf8.decode(zip.findFile(path)!.content as List<int>);
    final styles = part('word/styles.xml');
    for (final id in ['Title', 'Heading1', 'Heading2']) {
      final block = RegExp(
        '<w:style[^>]+w:styleId="$id".*?</w:style>',
        dotAll: true,
      ).firstMatch(styles)!.group(0)!;
      expect(block, contains('<w:i w:val="1"/>'));
    }
    expect(part('word/document.xml'), contains('<w:i w:val="0"/>'));
    expect(part('word/document.xml'), contains('<w:i w:val="1"/>'));
    expect(part('word/fontTable.xml'), contains('<w:embedItalic'));
    expect(part('word/fontTable.xml'), contains('<w:embedBoldItalic'));
    final arabic = profile.copyWith(
      details: const ProfileDetails(
        fullName: 'مرشح تجريبي',
        professionalTitle: 'مهندس برمجيات',
      ),
    );
    for (final family in cvFontNames.keys) {
      final doc = document(italic).copyWith(
        profileSnapshot: arabic,
        design: document(italic).design.copyWith(
          isRtl: true,
          typography: italic.copyWith(bodyFont: family, nameFont: family),
        ),
      );
      final pdf = await exporter.export(
        document: doc,
        profile: arabic,
        mode: ExportMode.designed,
        languageCode: 'ar',
      );
      expect(pdf.bytes.length, greaterThan(5000), reason: family);
      expect(pdf.pageCount, greaterThan(0), reason: family);
    }
  });
}
