import 'dart:convert';
import 'dart:typed_data';

import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';
import 'package:flutter_test/flutter_test.dart';

UserProfile draft(String text) => buildNewCvImportDraft(
  parseCvText(
    readImportDocument('cv.txt', Uint8List.fromList(utf8.encode(text))),
  ),
  userId: 'owner',
  notesSectionTitle: 'Imported notes',
);

void main() {
  test(
    'new CV contains only the file personal fields, including missing fields',
    () {
      final profile = draft(
        'Grace Hopper\nSoftware Engineer\n\nSkills\nDart, Flutter',
      );
      expect(profile.id, 'owner');
      expect(profile.details.fullName, 'Grace Hopper');
      expect(profile.details.email, isNull);
      expect(profile.details.avatarUrl, isNull);
      expect(profile.experiences, isEmpty);
      expect(profile.skills.map((entry) => entry.name), ['Dart', 'Flutter']);
    },
  );

  test('separates compact course records with dates and keeps each description attached', () {
    final profile = draft('''
Grace Hopper
Software Engineer

Courses
Flutter Fundamentals - Open Academy
Jan 2021 - Feb 2021
Learned state management and mobile application architecture.
Advanced Dart - Code School
Mar 2022 - Apr 2022
Studied isolates and asynchronous programming in depth.
''');
    final courses = profile.customSections.single;
    expect(courses.category, CustomSectionCategory.courses);
    expect(courses.title, 'Courses');
    expect(courses.entries, hasLength(2));
    expect(courses.entries.first.title, 'Flutter Fundamentals');
    expect(courses.entries.first.issuer, 'Open Academy');
    expect(courses.entries.first.dateRange.startIso, '2021-01-01');
    expect(courses.entries.first.content, contains('state management'));
    expect(courses.entries.first.content, isNot(contains('isolates')));
    expect(courses.entries.last.title, 'Advanced Dart');
    expect(courses.entries.last.dateRange.endIso, '2022-04-01');
    expect(courses.entries.last.content, contains('isolates'));
    expect(profile.courses, isEmpty);
  });

  test(
    'each bulleted course becomes its own builder entry with year preserved',
    () {
      final courses = draft('''
Grace Hopper

Courses
• Python Basics - Academy (2020)
• Data Analysis - Open School (2021)
• Flutter Workshop - Code School (Jun 2022)
''').customSections.single;
      expect(courses.entries.map((entry) => entry.title), [
        'Python Basics',
        'Data Analysis',
        'Flutter Workshop',
      ]);
      expect(courses.entries.first.content, contains('2020'));
      expect(courses.entries.last.dateRange.endIso, '2022-06-01');
    },
  );

  test('same titled projects from different periods remain independent and retain summaries', () {
    final profile = draft('''
Grace Hopper

Projects
Budget Tracker
A simple budget application for students.
Jan 2020 - Jun 2020
• Built the mobile application
Budget Tracker
A web application for business owners.
Feb 2023 - Dec 2023
• Built the dashboard
''');
    expect(profile.projects, hasLength(2));
    expect(profile.projects.map((entry) => entry.title), [
      'Budget Tracker',
      'Budget Tracker',
    ]);
    expect(profile.projects.first.id, isNot(profile.projects.last.id));
    expect(profile.projects.first.summary, contains('students'));
    expect(profile.projects.last.summary, contains('business owners'));
    expect(profile.projects.first.dateRange.startIso, '2020-01-01');
    expect(profile.projects.last.dateRange.startIso, '2023-02-01');
  });

  test('named project groups and unknown sections keep their own names and entries', () {
    final profile = draft('''
Grace Hopper

Mobile Projects
Travel App
Jan 2020 - May 2020
• Offline travel planner
Fitness App
Jun 2021 - Oct 2021
• Workout reminders

Research Projects
Climate Model
Feb 2022 - Mar 2022
• Simulated temperature changes

Community Workshops:
Teaching Children
Apr 2023 - May 2023
• Introduced computer programming
''');
    expect(profile.customSections.map((section) => section.title), [
      'Mobile Projects',
      'Research Projects',
      'Community Workshops',
    ]);
    expect(profile.customSections[0].category, CustomSectionCategory.projects);
    expect(profile.customSections[0].entries.map((entry) => entry.title), [
      'Travel App',
      'Fitness App',
    ]);
    expect(profile.customSections[1].entries.single.title, 'Climate Model');
    expect(
      profile.customSections[2].entries.single.dateRange.startIso,
      '2023-04-01',
    );
    expect(profile.projects, isEmpty);
  });

  test('DOCX entry headings stay entries when followed by their own date', () {
    final parsed = parseCvText(
      const ExtractedDocument(
        format: ImportFormat.docx,
        lines: [
          ExtractedLine(text: 'Grace Hopper'),
          ExtractedLine(text: 'Courses', isHeadingStyle: true),
          ExtractedLine(text: 'Python Basics', isHeadingStyle: true),
          ExtractedLine(text: 'Jan 2020 - Feb 2020'),
          ExtractedLine(text: 'Learned Python programming.'),
          ExtractedLine(text: 'Advanced Python', isHeadingStyle: true),
          ExtractedLine(text: 'Jan 2021 - Feb 2021'),
          ExtractedLine(text: 'Learned advanced programming.'),
        ],
      ),
    );
    final profile = buildNewCvImportDraft(
      parsed,
      userId: 'owner',
      notesSectionTitle: 'Notes',
    );
    expect(profile.customSections.single.entries.map((entry) => entry.title), [
      'Python Basics',
      'Advanced Python',
    ]);
  });

  test('Arabic named project groups and courses stay separate', () {
    final profile = draft('''
أحمد علي
مهندس برمجيات

مشاريع الموبايل
تطبيق السفر
يناير ٢٠٢٠ - مارس ٢٠٢٠
• تنظيم رحلات السفر

الدورات
دورة فلاتر - أكاديمية البرمجة
يناير ٢٠٢١ - فبراير ٢٠٢١
• بناء تطبيقات الموبايل
دورة دارت - أكاديمية البرمجة
مارس ٢٠٢٢ - أبريل ٢٠٢٢
• البرمجة غير المتزامنة
''');
    expect(profile.customSections, hasLength(2));
    expect(profile.customSections.first.title, 'مشاريع الموبايل');
    expect(
      profile.customSections.first.category,
      CustomSectionCategory.projects,
    );
    expect(profile.customSections.last.entries, hasLength(2));
    expect(
      profile.customSections.last.entries.last.dateRange.endIso,
      '2022-04-01',
    );
  });

  test('project wording in description bullets does not become a section', () {
    final profile = draft('''
Grace Hopper

Experience
Engineer - Acme
Jan 2020 - Feb 2021
• Delivered mobile projects
• Completed online courses
''');
    expect(profile.experiences.single.descriptions, [
      'Delivered mobile projects',
      'Completed online courses',
    ]);
    expect(profile.customSections, isEmpty);
  });
}
