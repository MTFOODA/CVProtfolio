import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';

ExtractedDocument _txt(String text, {List<ImportWarning> warnings = const []}) {
  final document = readTxtDocument(Uint8List.fromList(utf8.encode(text)));
  return ExtractedDocument(
    format: document.format,
    lines: document.lines,
    warnings: warnings,
  );
}

ImportPlan _plan(
  String text, {
  UserProfile? existing,
  List<ImportWarning> warnings = const [],
}) => planCvImport(
  parseCvText(_txt(text, warnings: warnings)),
  existing ?? UserProfile(id: 'u1'),
  notesSectionTitle: 'Imported notes',
);

const _sample = '''
Mohamed Foda
Flutter Developer

Experience
Senior Developer - Acme Corp
Jan 2020 - Present
• Shipped the mobile app

Hobbies
Chess, photography

الهوايات
القراءة، السفر
''';

void main() {
  group('section recognition', () {
    test('recognises a colon-less heading followed by list content', () {
      final sections = parseCvText(_txt(_sample)).sections;
      final hobbies = sections.singleWhere((s) => s.title == 'Hobbies');
      expect(hobbies.kind, CvSectionKind.custom);
      expect(hobbies.confidence, ImportConfidence.medium);
      expect(hobbies.entries.single.firstLine, 'Chess, photography');
    });

    test('does not treat a job title or company line as a heading', () {
      const text = '''
Experience

Senior Developer
Acme Corp, Cairo
Jan 2020 - Present
• Shipped the mobile app
''';
      final sections = parseCvText(_txt(text)).sections;
      expect(sections.map((s) => s.title), ['Experience']);
      expect(sections.single.entries.single.firstLine, 'Senior Developer');
    });

    test('recognises Arabic and English synonyms of known sections', () {
      final sections = parseCvText(_txt(_sample)).sections;
      final arabicHobbies = sections.singleWhere((s) => s.title == 'الهوايات');
      expect(arabicHobbies.entries.single.firstLine, 'القراءة، السفر');
      const text = 'Professional Development\n\nPython course, 2019\n';
      final courses = parseCvText(_txt(text)).sections.single;
      expect(courses.kind, CvSectionKind.courses);
    });
  });

  group('duplicate identity', () {
    test('ignores case, punctuation and spacing', () {
      expect(identityText('Acme, Inc.'), identityText('acme inc'));
      expect(identityText('Flutter  Dart'), identityText('flutter-dart'));
      expect(
        identityText('Senior Developer'),
        isNot(identityText('Junior Developer')),
      );
    });

    test('treats Arabic presentation glyphs as their base letters', () {
      expect(identityText('\uFEFB'), identityText('\u0644\u0627'));
      expect(identityText('\u0661\u0662'), identityText('12'));
    });

    test('flags a repeated import as a duplicate of the profile entry', () {
      final existing = UserProfile(
        id: 'u1',
        experiences: const [
          ExperienceEntry(
            id: 'x',
            company: 'ACME corp',
            position: 'senior developer',
          ),
        ],
      );
      final plan = _plan(_sample, existing: existing);
      final senior = plan.items.singleWhere(
        (i) => i.title == 'Senior Developer',
      );
      expect(senior.isDuplicate, isTrue);
    });
  });

  group('extraction warnings', () {
    test('are carried into the review plan', () {
      final plan = _plan(
        _sample,
        warnings: const [ImportWarning.columnsReadInOrder],
      );
      expect(plan.warnings, [ImportWarning.columnsReadInOrder]);
    });
  });
}
