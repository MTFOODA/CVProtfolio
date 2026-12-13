import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';

const _englishCv = '''
MOHAMED TAREK FOODA
Flutter Developer
mohamed@example.com | +20 100 123 4567
Cairo, Egypt

Summary
Mobile engineer with five years of experience building cross-platform apps.

Experience
Senior Developer - Acme Corp
Jan 2021 - Present
• Led a team of four engineers
• Shipped the mobile app to 100k users

Junior Developer at Beta Labs
Mar 2018 - Dec 2020

Education
Cairo University - B.Sc. Computer Engineering
2014 - 2018

Skills
Dart, Flutter, Supabase; SQL

Languages
English (Fluent), Arabic - Native

Certifications
Google Associate Android Developer - Google
Credential ID: ABC-12345

Hobbies:
Chess, photography
''';

const _arabicCv = '''
أحمد علي
مهندس برمجيات
ahmed@example.com

الخبرة المهنية
مطور تطبيقات — شركة النور
يناير ٢٠١٨ - الآن
• تطوير تطبيقات الجوال
''';

ExtractedDocument _txt(String text) =>
    readImportDocument('cv.txt', Uint8List.fromList(utf8.encode(text)));

ParsedCv _parse(String text) => parseCvText(_txt(text));

ImportPlan _plan(String text, UserProfile existing) =>
    planCvImport(_parse(text), existing, notesSectionTitle: 'Imported notes');

ImportFailureReason _failure(void Function() action) {
  try {
    action();
  } on ImportFailure catch (failure) {
    return failure.reason;
  }
  fail('Expected an ImportFailure');
}

Uint8List _docx(String documentXml) {
  final archive = Archive()
    ..addFile(
      ArchiveFile(
        'word/document.xml',
        documentXml.length,
        utf8.encode(documentXml),
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('file validation', () {
    test('rejects image files with an OCR-specific reason', () {
      final reason = _failure(
        () => readImportDocument(
          'scan.jpg',
          Uint8List.fromList([0xFF, 0xD8, 0xFF]),
        ),
      );
      expect(reason, ImportFailureReason.imageOcrUnsupported);
    });

    test(
      'rejects a renamed file whose signature does not match its extension',
      () {
        final reason = _failure(
          () => readImportDocument(
            'cv.pdf',
            Uint8List.fromList(utf8.encode('not a pdf')),
          ),
        );
        expect(reason, ImportFailureReason.corrupted);
      },
    );

    test('rejects binary data disguised as text', () {
      final reason = _failure(
        () => readImportDocument(
          'cv.txt',
          Uint8List.fromList([0x41, 0x00, 0x42, 0x00]),
        ),
      );
      expect(reason, ImportFailureReason.corrupted);
    });
  });

  group('extraction', () {
    test('reads UTF-8 with BOM and collapses repeated blank lines', () {
      final bytes = Uint8List.fromList([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('Name\n\n\n\nEmail'),
      ]);
      final lines = readImportDocument(
        'cv.txt',
        bytes,
      ).lines.map((l) => l.text).toList();
      expect(lines, ['Name', '', 'Email']);
    });

    test('reads DOCX heading styles, bullets and table rows', () {
      final bytes = _docx('''
<?xml version="1.0" encoding="UTF-8"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>
<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr><w:r><w:t>Experience</w:t></w:r></w:p>
<w:p><w:pPr><w:numPr><w:ilvl w:val="0"/></w:numPr></w:pPr><w:r><w:t>Led &amp; mentored a team</w:t></w:r></w:p>
<w:tbl><w:tr><w:tc><w:p><w:r><w:t>Skill</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Dart</w:t></w:r></w:p></w:tc></w:tr></w:tbl>
</w:body></w:document>''');
      final lines = readImportDocument('cv.docx', bytes).lines;
      final heading = lines.firstWhere((l) => l.text == 'Experience');
      final bullet = lines.firstWhere((l) => l.text == 'Led & mentored a team');
      final row = lines.firstWhere((l) => l.text == 'Skill | Dart');
      expect(heading.isHeadingStyle, isTrue);
      expect(bullet.isBullet, isTrue);
      expect(row.tableCells, ['Skill', 'Dart']);
    });

    test('reads a text-based PDF with Flate-compressed content', () async {
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('Work Experience'),
                pw.Text('Senior Developer at Acme'),
              ],
            ),
          ),
        );
      final bytes = await document.save();
      final text = readImportDocument(
        'cv.pdf',
        bytes,
      ).lines.map((l) => l.text).join('\n');
      expect(text, contains('Work Experience'));
      expect(text, contains('Senior Developer at Acme'));
    });

    test(
      'reports a PDF without extractable text instead of returning nothing',
      () async {
        final document = pw.Document()
          ..addPage(pw.Page(build: (_) => pw.SizedBox()));
        final bytes = await document.save();
        expect(
          _failure(() => readImportDocument('scan.pdf', bytes)),
          ImportFailureReason.noExtractableText,
        );
      },
    );

    test('extracts Arabic glyphs from an embedded Arabic font', () async {
      final font = pw.Font.ttf(
        ByteData.sublistView(
          File('assets/google_fonts/NotoNaskhArabic-Regular.ttf')
              .readAsBytesSync(),
        ),
      );
      final document = pw.Document()
        ..addPage(
          pw.Page(
            build: (_) => pw.Text(
              'الخبرة المهنية',
              style: pw.TextStyle(font: font, fontSize: 14),
              textDirection: pw.TextDirection.rtl,
            ),
          ),
        );
      final bytes = await document.save();
      final text = readImportDocument(
        'cv.pdf',
        bytes,
      ).lines.map((l) => l.text).join(' ');
      // Producers that store shaped presentation forms (U+FB50-U+FEFF) yield
      // those code points. They are not re-mapped to base letters; see docs.
      expect(RegExp('[\u0600-\u06FF\uFB50-\uFEFF]').hasMatch(text), isTrue);
    });
  });

  group('classification and mapping (English)', () {
    final existing = UserProfile(
      id: 'user-1',
      details: const ProfileDetails(fullName: 'Mohamed Foda'),
      experiences: const [
        ExperienceEntry(
          id: 'old',
          company: 'Acme Corp',
          position: 'Senior Developer',
        ),
      ],
    );

    test('extracts header, summary and contact details', () {
      final plan = _plan(_englishCv, existing);
      expect(plan.importedDetails.email, 'mohamed@example.com');
      expect(plan.importedDetails.phone, '+201001234567');
      expect(plan.importedDetails.location, 'Cairo, Egypt');
      expect(plan.importedDetails.professionalTitle, 'Flutter Developer');
      expect(plan.importedDetails.summary, contains('Mobile engineer'));
    });

    test('reports a name conflict and keeps the existing value by default', () {
      final plan = _plan(_englishCv, existing);
      final conflict = plan.conflicts.singleWhere(
        (c) => c.field == ImportConflictField.fullName,
      );
      expect(conflict.existing, 'Mohamed Foda');
      expect(conflict.imported, 'MOHAMED TAREK FOODA');

      final draft = buildImportDraft(
        existing: existing,
        plan: plan,
        includedIds: plan.items.map((i) => i.id).toSet(),
        useImported: const {},
        notesSectionTitle: 'Imported notes',
      );
      expect(draft.details.fullName, 'Mohamed Foda');
    });

    test('maps experience with precise month dates and flags a duplicate', () {
      final plan = _plan(_englishCv, existing);
      final experiences = plan.items
          .where((i) => i.section == CvSectionKind.experience)
          .toList();
      expect(experiences, hasLength(2));

      final senior = experiences.firstWhere(
        (i) => i.title == 'Senior Developer',
      );
      final seniorEntry = senior.entry as ExperienceEntry;
      expect(seniorEntry.company, 'Acme Corp');
      expect(seniorEntry.dateRange.startIso, '2021-01-01');
      expect(seniorEntry.dateRange.isCurrent, isTrue);
      expect(senior.isDuplicate, isTrue);

      final junior = experiences.firstWhere(
        (i) => i.title == 'Junior Developer',
      );
      final juniorEntry = junior.entry as ExperienceEntry;
      expect(juniorEntry.company, 'Beta Labs');
      expect(juniorEntry.dateRange.endIso, '2020-12-01');
      expect(junior.isDuplicate, isFalse);
    });

    test('keeps year-only dates as text instead of inventing months', () {
      final plan = _plan(_englishCv, existing);
      final education = plan.items.singleWhere(
        (i) => i.section == CvSectionKind.education,
      );
      final entry = education.entry as EducationEntry;
      expect(entry.institution, 'Cairo University');
      expect(entry.dateRange.isEmpty, isTrue);
      expect(entry.description, contains('Dates: 2014 - 2018'));
      expect(education.notes, contains(ImportNote.dateKeptAsText));
    });

    test('maps skills, languages with explicit levels, and certificates', () {
      final plan = _plan(_englishCv, existing);
      final skills = plan.items
          .where((i) => i.section == CvSectionKind.skills)
          .map((i) => i.title)
          .toList();
      expect(skills, containsAll(['Dart', 'Flutter', 'Supabase', 'SQL']));

      final languages = plan.items
          .where((i) => i.section == CvSectionKind.languages)
          .toList();
      final arabic = languages.firstWhere((i) => i.title == 'Arabic');
      expect((arabic.entry as LanguageEntry).proficiency, 5);
      final english = languages.firstWhere(
        (i) => i.title.startsWith('English'),
      );
      expect(english.title, 'English');
      expect((english.entry as LanguageEntry).proficiency, 4);
      expect(english.notes, isNot(contains(ImportNote.unknownLanguageLevel)));

      final certificate = plan.items.singleWhere(
        (i) => i.section == CvSectionKind.certificates,
      );
      final certificateEntry = certificate.entry as CertificateEntry;
      expect(certificateEntry.issuer, 'Google');
      expect(certificateEntry.credentialId, 'ABC-12345');
    });

    test('keeps an unknown heading as a custom section with its content', () {
      final plan = _plan(_englishCv, existing);
      final hobby = plan.items.singleWhere(
        (i) => i.section == CvSectionKind.custom,
      );
      expect(hobby.sectionTitle, 'Hobbies');
      expect(hobby.title, 'Chess, photography');
      // "Hobbies" is now a recognised custom heading, so it is medium, not low.
      expect(hobby.confidence, ImportConfidence.medium);
    });

    test('builds a draft with only the included entries', () {
      final plan = _plan(_englishCv, existing);
      final included = plan.items
          .where((i) => !i.isDuplicate)
          .map((i) => i.id)
          .toSet();
      final draft = buildImportDraft(
        existing: existing,
        plan: plan,
        includedIds: included,
        useImported: const {},
        notesSectionTitle: 'Imported notes',
      );
      expect(draft.experiences.map((e) => e.company), ['Beta Labs']);
      expect(draft.customSections.single.title, 'Hobbies');
      expect(draft.id, existing.id);
    });
  });

  group('classification and mapping (Arabic)', () {
    test('recognises Arabic headings and Arabic-Indic month dates', () {
      final plan = _plan(_arabicCv, UserProfile(id: 'user-2'));
      expect(plan.importedDetails.fullName, 'أحمد علي');
      expect(plan.importedDetails.email, 'ahmed@example.com');

      final experience = plan.items.singleWhere(
        (i) => i.section == CvSectionKind.experience,
      );
      final entry = experience.entry as ExperienceEntry;
      expect(entry.position, 'مطور تطبيقات');
      expect(entry.company, 'شركة النور');
      expect(entry.dateRange.startIso, '2018-01-01');
      expect(entry.dateRange.isCurrent, isTrue);
      expect(entry.descriptions, contains('تطوير تطبيقات الجوال'));
    });
  });
}
