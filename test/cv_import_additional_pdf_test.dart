import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_source.dart';

UserProfile? fixture(String variable) {
  final path = Platform.environment[variable];
  if (path == null) {
    markTestSkipped('Set $variable to the private local fixture');
    return null;
  }
  final file = File(path);
  return buildNewCvImportDraft(
    parseCvText(readImportDocument(file.path, file.readAsBytesSync())),
    userId: 'fixture',
    notesSectionTitle: 'Imported notes',
  );
}

void main() {
  test('full-stack PDF retains undated projects, experience descriptions and separate certificates', () {
    final profile = fixture('CV_IMPORT_SAMIR_FIXTURE');
    if (profile == null) return;
    expect(profile.details.fullName, 'Ahmed Samir');
    expect(profile.details.professionalTitle, 'Full Stack Engineer');
    expect(
      profile.customSections.any((s) => s.title == 'Imported notes'),
      isFalse,
    );
    expect(profile.projects.map((p) => p.title), [
      'Image to Caption System',
      'Tytopya | Text Summarization & RAG',
      'UR Social',
      'Fashion Ecommerce',
    ]);
    for (final project in profile.projects) {
      expect(project.summary, isNotEmpty);
      expect(project.sourceUrl, contains('github.com'));
    }
    expect(profile.experiences, hasLength(7));
    expect(profile.experiences.map((e) => e.company), [
      'Faisal Islamic Bank',
      'Erasoft',
      'iSchool',
      'Almentor',
      'Information Technology Institute (ITI)',
      'Information Technology Institute (ITI)',
      'NTI',
    ]);
    expect(
      profile.experiences[4].descriptions.join(' '),
      startsWith('Built RESTful web applications'),
    );
    expect(
      profile.experiences[4].descriptions.join(' '),
      endsWith('and database integration.'),
    );
    expect(
      profile.experiences.last.descriptions.single,
      startsWith('Focus on converting Figma'),
    );
    expect(profile.education, hasLength(2));
    expect(
      profile.education.last.institution,
      'Faculty of Science Helwan University',
    );
    expect(profile.education.last.grade, '3.25');
    final certificates = profile.customSections
        .singleWhere((s) => s.title == 'Certificates')
        .entries;
    expect(certificates.map((e) => e.title), [
      'Software Engineering',
      'Back-End Development with .NET',
      'Database Integration and Management',
    ]);
    expect(certificates.map((e) => e.url).toSet(), hasLength(3));
    expect(
      certificates.every((e) => e.url?.startsWith('https://') ?? false),
      isTrue,
    );
    final volunteering = profile.customSections
        .singleWhere((s) => s.title == 'Volunteering')
        .entries;
    expect(volunteering.map((e) => e.title), [
      'Vice Head of Frontend',
      'Head of Backend',
    ]);
    expect(volunteering.every((e) => e.issuer == 'DSC'), isTrue);
    expect(
      profile.skills.map((s) => s.category).toSet(),
      containsAll([
        'Backend',
        'Frontend',
        'Databases',
        'DevOps & Tools',
        'Core Areas',
      ]),
    );
  });

  test('network PDF keeps contact links, education, courses and skill groups in their own fields', () {
    final profile = fixture('CV_IMPORT_HOSAM_FIXTURE');
    if (profile == null) return;
    expect(profile.details.fullName, 'Ahmed Hossam Fakhr');
    expect(profile.details.professionalTitle, 'Network Engineer');
    expect(profile.details.email, 'fakhrnios2001@gmail.com');
    expect(profile.details.phone, '+201207910397');
    expect(profile.details.additionalPhones, ['+201129503327']);
    expect(
      profile.customSections.any((s) => s.title == 'Imported notes'),
      isFalse,
    );
    expect(profile.education, hasLength(1));
    expect(
      profile.education.single.institution,
      contains('Ain Shams University'),
    );
    expect(profile.education.single.grade, 'C+');
    expect(profile.education.single.dateRange.endIso, '2024');
    expect(profile.experiences, hasLength(2));
    final courses = profile.customSections
        .singleWhere((s) => s.title == 'Courses')
        .entries;
    expect(courses.map((e) => e.title), [
      'Network Engineer Course',
      'Network Trainee',
      'UI/UX Member',
    ]);
    expect(
      courses[1].content,
      contains('networking-related learning and practical activities.'),
    );
    expect(profile.languages.map((l) => l.name), ['Arabic', 'English']);
    expect(
      profile.skills.map((s) => s.category).toSet(),
      containsAll([
        'Networking Fundamentals',
        'Routing Protocols',
        'Switching',
        'WAN and VPN Technologies',
        'Systems Administration',
        'IT Support and Application Troubleshooting',
        'Tools and Technologies',
        'Soft Skills',
      ]),
    );
    expect(
      profile.skills.any(
        (s) =>
            s.name == 'Networking Fundamentals' ||
            s.name == 'Language' ||
            s.name!.startsWith('and '),
      ),
      isFalse,
    );
    expect(
      profile.skills.map((s) => s.name),
      contains(
        'Practical configuration and troubleshooting in simulated lab environments using Cisco Packet Tracer and GNS3',
      ),
    );
  });
}
