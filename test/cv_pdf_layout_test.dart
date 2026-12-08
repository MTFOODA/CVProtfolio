/// PDF text extraction verified against exact expected lines.
///
/// Fixtures are produced by the `pdf` package and by the application's own
/// exporter, so the expected lines are written independently of the parser.
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/export_service.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';

import 'support/arabic_font.dart';

List<String> _lines(Uint8List bytes) => readImportDocument(
  'cv.pdf',
  bytes,
).lines.map((line) => line.text).where((text) => text.isNotEmpty).toList();

Future<Uint8List> _pdfBytes(pw.Document document) => document.save();

void main() {
  test(
    'PDF hyperlink labels stay with their project rather than header contacts',
    () async {
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Ada Lovelace'),
                pw.UrlLink(
                  destination: 'https://ada.example.test',
                  child: pw.Text('Portfolio'),
                ),
                pw.Text('Flutter Projects'),
                pw.UrlLink(
                  destination: 'https://github.com/ada/new',
                  child: pw.Text('2024/12 - 2025/01 New app'),
                ),
                pw.Text('A new application'),
                pw.UrlLink(
                  destination: 'https://drive.google.com/file/d/old/view',
                  child: pw.Text('2024/01 - 2024/02 Old app'),
                ),
                pw.Text('An earlier application'),
              ],
            ),
          ),
        );
      final profile = buildNewCvImportDraft(
        parseCvText(readImportDocument('cv.pdf', await document.save())),
        userId: 'test',
        notesSectionTitle: 'Notes',
      );
      expect(profile.details.website, 'https://ada.example.test');
      expect(profile.details.links, ['https://ada.example.test']);
      final projects = profile.customSections.single.entries;
      expect(projects, hasLength(2));
      expect(projects.first.title, 'New app');
      expect(projects.first.project!.sourceUrl, 'https://github.com/ada/new');
      expect(projects.last.title, 'Old app');
      expect(
        projects.last.project!.demoUrl,
        'https://drive.google.com/file/d/old/view',
      );
    },
  );
  group('PDF layout reading order', () {
    test('reads a two-column page column by column, not row by row', () async {
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Experience'),
                      pw.Text('Senior Developer'),
                      pw.Text('Acme Corp'),
                      pw.Text('Lead Engineer'),
                      pw.Text('Beta Labs'),
                    ],
                  ),
                ),
                pw.SizedBox(width: 120),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Skills'),
                      pw.Text('Dart and Flutter'),
                      pw.Text('Supabase'),
                      pw.Text('SQL'),
                      pw.Text('Riverpod'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      final document2 = await _pdfBytes(document);
      final lines = _lines(document2);
      expect(lines, [
        'Experience',
        'Senior Developer',
        'Acme Corp',
        'Lead Engineer',
        'Beta Labs',
        'Skills',
        'Dart and Flutter',
        'Supabase',
        'SQL',
        'Riverpod',
      ]);
    });

    test('reads a single-column English page top to bottom', () async {
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Mohamed Foda'),
                pw.Text('Work Experience'),
                pw.Text('Senior Developer at Acme'),
              ],
            ),
          ),
        );
      expect(_lines(await _pdfBytes(document)), [
        'Mohamed Foda',
        'Work Experience',
        'Senior Developer at Acme',
      ]);
    });
  });

  group('Arabic PDF extraction', () {
    test(
      'reconstructs Arabic lines exactly from an embedded Arabic font',
      () async {
        final font = await loadPdfFont(
          'assets/google_fonts/NotoNaskhArabic-Regular.ttf',
        );
        final document = pw.Document()
          ..addPage(
            pw.Page(
              build: (_) => pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'أحمد علي',
                    style: pw.TextStyle(font: font, fontSize: 16),
                    textDirection: pw.TextDirection.rtl,
                  ),
                  pw.Text(
                    'الخبرة المهنية',
                    style: pw.TextStyle(font: font, fontSize: 14),
                    textDirection: pw.TextDirection.rtl,
                  ),
                ],
              ),
            ),
          );
        expect(_lines(await _pdfBytes(document)), [
          'أحمد علي',
          'الخبرة المهنية',
        ]);
      },
    );

    test('round-trips an Arabic CV exported by the application', () async {
      final fontPath = findArabicFont();
      if (fontPath == null) {
        markTestSkipped('No bundled Arabic font available.');
        return;
      }
      final font = await loadPdfFont(fontPath);
      final exporter = DocumentExporter(fonts: FixtureFontSource(font));
      final result = await exporter.export(
        document: CvDocument(
          id: 'd1',
          ownerId: 'u1',
          title: 'CV',
          isRtl: true,
          design: DocumentDesign(
            isRtl: true,
            sections: const [
              SectionConfig(id: 'profile', kind: SectionKind.profile),
              SectionConfig(id: 'experience', kind: SectionKind.experience),
            ],
          ),
        ),
        profile: const UserProfile(
          id: 'u1',
          details: ProfileDetails(
            fullName: 'أحمد بن علي',
            professionalTitle: 'مهندس برمجيات',
            email: 'ahmed@example.com',
            summary: 'مطور تطبيقات الجوال (خبرة 8 سنوات)',
          ),
        ),
        mode: ExportMode.designed,
      );

      final lines = _lines(result.bytes);
      expect(lines, contains('أحمد بن علي'));
      expect(lines, contains('مهندس برمجيات'));
      expect(lines, contains('مطور تطبيقات الجوال (خبرة 8 سنوات)'));
      expect(
        lines.any((line) => line.contains('ahmed@example.com')),
        isTrue,
        reason: 'the e-mail must keep its Latin order inside the Arabic CV',
      );
    });
  });

  group('resource protection', () {
    test('rejects a PDF whose decoded stream exceeds the budget', () async {
      final oversized = Uint8List(70 * 1024 * 1024);
      final compressed = ZLibEncoder().encode(oversized);
      final header =
          '%PDF-1.4\n1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n'
          '2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n'
          '3 0 obj << /Type /Page /Parent 2 0 R /Contents 4 0 R >> endobj\n'
          '4 0 obj << /Filter /FlateDecode /Length ${compressed.length} >>\nstream\n';
      final bytes = Uint8List.fromList([
        ...header.codeUnits,
        ...compressed,
        ...'\nendstream endobj\n%%EOF'.codeUnits,
      ]);
      expect(
        () => readImportDocument('bomb.pdf', bytes),
        throwsA(
          isA<ImportFailure>().having(
            (f) => f.reason,
            'reason',
            ImportFailureReason.tooComplex,
          ),
        ),
      );
    });
  });
}
