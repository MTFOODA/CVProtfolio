import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';

void main() {
  test('regression: original three-page CV keeps record boundaries and table cells', () {
    final file = File('Mohamed Tarek Fooda Full.pdf');
    if (!file.existsSync()) {
      markTestSkipped('User-provided local PDF fixture is not present');
      return;
    }
    final profile = buildNewCvImportDraft(
      parseCvText(readImportDocument(file.path, file.readAsBytesSync())),
      userId: 'fixture',
      notesSectionTitle: 'Notes',
    );
    expect(profile.details.fullName, 'Mohamed Tarek Fooda');
    expect(profile.details.professionalTitle, 'Software Developer');
    expect(profile.details.location, 'Giza, Egypt');
    expect(profile.experiences, hasLength(1));
    expect(
      profile.experiences.single.position,
      'IT Specialist ATM Switch & CMS (PowerCard)',
    );
    expect(profile.experiences.single.company, 'Faisal Islamic Bank');
    expect(profile.experiences.single.dateRange.startIso, '2025-04-01');
    expect(profile.experiences.single.dateRange.isCurrent, isTrue);
    expect(profile.experiences.single.descriptions, hasLength(9));
    expect(
      profile.experiences.single.descriptions.last,
      'https://www.faisalbank.com.eg/',
    );
    expect(profile.details.links, hasLength(3));
    expect(
      profile.details.links.any(
        (url) =>
            url.contains('drive.google.com') ||
            url.contains('/egygram') ||
            url.contains('/note.git'),
      ),
      isFalse,
    );
    expect(
      profile.details.website,
      'https://sites.google.com/view/mohamed-fooda-portfolio/home',
    );
    expect(
      profile.experiences.single.descriptions.first,
      startsWith('Provide application support'),
    );
    expect(profile.education.map((entry) => entry.institution), [
      'AMIT Learning',
      'Success Academy',
      'Ain Shams University',
    ]);
    expect(profile.education.first.qualification, 'Flutter Diploma');
    expect(profile.education.first.dateRange.endIso, '2025-01-01');
    expect(profile.skills, hasLength(18));
    expect(profile.languages.map((entry) => entry.name), ['English', 'French']);
    final flutter = profile.customSections.singleWhere(
      (s) => s.title == 'Flutter Projects',
    );
    final embedded = profile.customSections.singleWhere(
      (s) => s.title == 'Embedded Systems Projects',
    );
    expect(flutter.entries, hasLength(4));
    expect(embedded.entries, hasLength(3));
    expect(
      flutter.entries.first.title,
      'Egygram - Flutter Social Media App using Firebase.',
    );
    expect(flutter.entries.first.dateRange.startIso, '2024-12-01');
    expect(
      flutter.entries.first.project!.sourceUrl,
      'https://github.com/MTFOODA/egygram',
    );
    expect(
      flutter.entries
          .singleWhere((e) => e.title == 'Note app')
          .project!
          .sourceUrl,
      'https://github.com/MTFOODA/note.git',
    );
    expect(
      flutter.entries
          .singleWhere((e) => e.title == 'E-commerce UI-Only')
          .project!
          .demoUrl,
      contains('drive.google.com'),
    );
    expect(
      profile.education.first.description,
      contains('1XAwBBAhUf7kmsXwSg_1B_6sQBS1TtTEV'),
    );
    expect(
      flutter.entries.first.content,
      contains(
        'share_plus for networking, local storage, and content sharing.',
      ),
    );
    expect(embedded.entries.first.title, 'Smart Garage System');
    expect(embedded.entries.first.dateRange.endIso, '2024-05-01');
    expect(embedded.entries.last.title, 'Line Follower Robot');
    expect(
      embedded.entries.last.content,
      contains('Emphasized low-power operation'),
    );
  });
}
