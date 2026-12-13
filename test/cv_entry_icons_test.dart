import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/docx_builder.dart';
import 'package:cv_portfolio_maker/core/export/document_text.dart';
import 'package:cv_portfolio_maker/core/export/export_fonts.dart';
import 'package:cv_portfolio_maker/core/export/export_service.dart';
import 'package:cv_portfolio_maker/core/import/pdf_text_reader.dart';
import 'package:cv_portfolio_maker/core/render/document_view.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/arabic_font.dart';

const profile = UserProfile(
  id: 'owner',
  details: ProfileDetails(
    fullName: 'Example Candidate',
    email: 'candidate6788@example.com',
    phone: '+201012345678',
  ),
  certificates: [
    CertificateEntry(
      id: 'certificate',
      name: 'Engineering',
      credentialUrl: 'https://example.org/certificate',
    ),
  ],
  courses: [
    CourseEntry(
      id: 'course',
      name: 'Development',
      credentialUrl: 'https://example.org/course',
    ),
  ],
  publications: [
    PublicationEntry(
      id: 'paper',
      title: 'Paper',
      credentialUrl: 'https://example.org/paper',
    ),
  ],
  customSections: [
    CustomSection(
      id: 'volunteering',
      title: 'Volunteering',
      entries: [
        CustomEntry(
          id: 'work',
          title: 'Team leader',
          url: 'https://example.org/work',
        ),
      ],
    ),
  ],
);

ResolvedDocument resolve(bool icons) => ResolvedDocument.resolve(
  document: CvDocument(
    id: 'cv',
    ownerId: 'owner',
    title: 'CV',
    profileSnapshot: profile,
    design: DocumentDesign(
      presentation: PresentationConfig(showEntryLinkIcons: icons),
      sections: const [
        SectionConfig(id: 'certificates', kind: SectionKind.certificates),
        SectionConfig(id: 'courses', kind: SectionKind.courses),
        SectionConfig(id: 'publications', kind: SectionKind.publications),
        SectionConfig(
          id: 'volunteering',
          kind: SectionKind.custom,
          customSectionId: 'volunteering',
        ),
      ],
    ),
  ),
  profile: profile,
  defaultTitle: defaultTitleResolver('en'),
);

void main() {
  test(
    'entry links stay on headings in Word and round-trip visibility settings',
    () {
      final restored = PresentationConfig.fromJson(
        const PresentationConfig(
          showSectionIcons: false,
          showEntryLinkIcons: false,
        ).toJson(),
      );
      expect(restored.showSectionIcons, isFalse);
      expect(restored.showEntryLinkIcons, isFalse);
      expect(PresentationConfig.fromJson({}).showEntryLinkIcons, isTrue);
      for (final icons in [true, false]) {
        final lines = flattenDocument(resolve(icons));
        expect(
          lines.where((l) => l.inlineLinks.isNotEmpty),
          hasLength(icons ? 4 : 0),
        );
        expect(
          lines.any((l) => l.text.startsWith('https://example.org/')),
          isFalse,
        );
        final archive = ZipDecoder().decodeBytes(
          const DocxDocumentBuilder().build(
            DocxBuildRequest(resolved: resolve(icons)),
          ),
        );
        final xml = utf8.decode(
          archive.findFile('word/document.xml')!.content as List<int>,
        );
        final rels = utf8.decode(
          archive.findFile('word/_rels/document.xml.rels')!.content
              as List<int>,
        );
        expect(xml, isNot(contains('https://example.org/')));
        expect(rels.contains('https://example.org/certificate'), icons);
        expect(profile.certificates.single.credentialUrl, isNotNull);
      }
    },
  );
  testWidgets(
    'custom and standard credentials have title actions, with no URL body line',
    (tester) async {
      for (final icons in [true, false]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DocumentView(resolved: resolve(icons)),
              ),
            ),
          ),
        );
        expect(
          find.byTooltip('Website'),
          icons ? findsNWidgets(4) : findsNothing,
        );
        expect(find.text('https://example.org/work'), findsNothing);
        expect(find.text('Website'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );
  test(
    'PDF embeds title actions and keeps email and phone on complete lines',
    () async {
      final exporter = DocumentExporter(
        fonts: GoogleFontSource(
          assetBundle: DiskAssetBundle(),
          arabicCandidates: const [],
        ),
      );
      for (final icons in [true, false]) {
        final resolved = resolve(icons);
        final document = CvDocument(
          id: 'cv',
          ownerId: 'owner',
          title: 'CV',
          design: resolved.design.copyWith(
            presentation: resolved.design.presentation.copyWith(
              headerStyle: 'left',
              contactArrangement: 'oneRow',
            ),
          ),
          profileSnapshot: profile,
        );
        final result = await exporter.export(
          document: document,
          profile: profile,
          mode: ExportMode.designed,
        );
        expect(
          latin1
              .decode(result.bytes)
              .contains('https://example.org/certificate'),
          icons,
        );
        final extracted = readPdfDocument(result.bytes);
        expect(
          extracted.lines.any(
            (l) => l.text.contains('candidate6788@example.com'),
          ),
          isTrue,
        );
        expect(
          extracted.lines.any((l) => l.text.contains('+201012345678')),
          isTrue,
        );
      }
    },
  );
}
