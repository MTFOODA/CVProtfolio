import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';

void main() {
  test('newer local PDF keeps features, empty projects, labels and personal status in place', () {
    final path = Platform.environment['CV_IMPORT_FIXTURE'];
    if (path == null) {
      markTestSkipped('Set CV_IMPORT_FIXTURE to the newer local source PDF');
      return;
    }
    final file = File(path);
    final profile = buildNewCvImportDraft(
      parseCvText(readImportDocument(file.path, file.readAsBytesSync())),
      userId: 'fixture',
      notesSectionTitle: 'Imported notes',
    );
    expect(profile.details.fullName, 'Mohamed Tarek Fooda');
    expect(profile.details.professionalTitle, 'Mobile Application Developer');
    expect(profile.details.summary, isNot(contains('\n')));
    expect(profile.details.summary, contains('high availability'));
    expect(profile.details.militaryStatus, 'Exempt');
    expect(
      profile.details.linkLabels.values,
      containsAll(['MTFOODA', 'mohamed-fooda', 'Portfolio']),
    );
    expect(profile.customSections, isEmpty);
    expect(profile.experiences.single.company, 'Faisal Islamic Bank');
    expect(profile.experiences.single.location, 'Giza');
    expect(
      profile.experiences.single.links.single,
      contains('faisalbank.com.eg'),
    );
    expect(
      profile.experiences.single.descriptions.join(' '),
      isNot(contains('https://')),
    );
    final degree = profile.education.singleWhere(
      (e) => e.qualification!.startsWith('Bachelor'),
    );
    expect(degree.institution, 'Ain Shams University');
    expect(degree.location, 'Cairo, Egypt');
    expect(degree.fieldOfStudy, 'Computer Systems');
    expect(degree.grade, 'Good');
    expect(degree.description, isNot(contains('Grade')));
    expect(
      profile.education
          .singleWhere((e) => e.qualification == 'Flutter Diploma')
          .links,
      hasLength(1),
    );
    expect(profile.projects, hasLength(9));
    final movie = profile.projects.singleWhere(
      (p) => p.title == 'Netflix-Style Movie App',
    );
    expect(movie.resolvedDescriptions, hasLength(5));
    expect(
      movie.resolvedDescriptions.map((d) => d.text).join(' '),
      contains('TMDB API'),
    );
    final emptyProject = profile.projects.singleWhere(
      (p) => p.title == 'E-commerce UI-Only',
    );
    expect(emptyProject.demoUrl, contains('drive.google.com'));
    expect(emptyProject.summary, isNull);
    expect(profile.skills, hasLength(21));
    expect(profile.skills.last.name, 'Log, Journal & Traces Retrieval');
    expect(profile.languages, hasLength(2));
  });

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
    expect(profile.experiences.single.descriptions, hasLength(8));
    expect(profile.experiences.single.links, [
      'https://www.faisalbank.com.eg/',
    ]);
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
      profile.education.first.links.single,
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
