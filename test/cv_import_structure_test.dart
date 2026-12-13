import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/export/docx_builder.dart';
import 'package:cv_portfolio_maker/core/export/document_text.dart';
import 'package:cv_portfolio_maker/core/import/cv_import_mapper.dart';
import 'package:cv_portfolio_maker/core/import/cv_text_parser.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/render/document_view.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/core/widgets/contact_link_fields.dart';

const source = ExtractedDocument(
  format: ImportFormat.pdf,
  lines: [
    ExtractedLine(text: 'Alex Morgan'),
    ExtractedLine(text: 'Software Engineer'),
    ExtractedLine(
      text: 'ExampleDeveloper',
      links: ['https://github.com/example'],
      linkLabels: {'https://github.com/example': 'ExampleDeveloper'},
    ),
    ExtractedLine(text: 'Exempt'),
    ExtractedLine(text: 'Profile'),
    ExtractedLine(text: 'Builds reliable applications with'),
    ExtractedLine(text: 'a focus on clear architecture. Works'),
    ExtractedLine(text: 'with distributed teams.'),
    ExtractedLine(text: 'Professional Experience'),
    ExtractedLine(
      text: 'Application Engineer\t2024/01 – Present | Cairo',
      tableCells: ['Application Engineer', '2024/01 – Present | Cairo'],
    ),
    ExtractedLine(text: 'Example Bank', links: ['https://bank.example.test']),
    ExtractedLine(text: 'Supports production systems.', isBullet: true),
    ExtractedLine(text: 'Education'),
    ExtractedLine(
      text: 'Computer Science\t2019/10 – 2023/08 | Cairo, Egypt',
      tableCells: ['Computer Science', '2019/10 – 2023/08 | Cairo, Egypt'],
    ),
    ExtractedLine(
      text: 'Example University',
      links: ['https://school.example.test'],
    ),
    ExtractedLine(text: 'Department: Computer Systems, Grade: Good'),
    ExtractedLine(text: 'Graduation project: Image classification.'),
    ExtractedLine(text: 'Projects'),
    ExtractedLine(
      text: 'Movie App\t2024/01 – 2024/05',
      tableCells: ['Movie App', '2024/01 – 2024/05'],
    ),
    ExtractedLine(text: 'A streaming app built with Flutter.'),
    ExtractedLine(text: 'Key features include:'),
    ExtractedLine(text: 'API Integration: Fetches movie data.', isBullet: true),
    ExtractedLine(text: 'Search: Finds movies by title.', isBullet: true),
    ExtractedLine(
      text: 'Store UI\t2024/06 – 2024/06',
      tableCells: ['Store UI', '2024/06 – 2024/06'],
      links: ['https://example.test/demo'],
    ),
    ExtractedLine(text: 'Skills'),
    ExtractedLine(
      text: 'Dart\tSQL\tLog, Journal & Traces Retrieval',
      tableCells: ['Dart', 'SQL', 'Log, Journal & Traces Retrieval'],
    ),
  ],
);

UserProfile importProfile() => buildNewCvImportDraft(
  parseCvText(source),
  userId: 'owner',
  notesSectionTitle: 'Imported notes',
);

const document = CvDocument(
  id: 'cv',
  ownerId: 'owner',
  title: 'Imported CV',
  design: DocumentDesign(
    sections: [
      SectionConfig(id: 'profile', kind: SectionKind.profile),
      SectionConfig(id: 'experience', kind: SectionKind.experience),
      SectionConfig(id: 'education', kind: SectionKind.education),
      SectionConfig(id: 'projects', kind: SectionKind.projects),
    ],
  ),
);

ResolvedDocument resolve(UserProfile profile) => ResolvedDocument.resolve(
  document: document,
  profile: profile,
  defaultTitle: defaultTitleResolver('en'),
);

void main() {
  test('bold undated records and certificate cells stay separate without consuming descriptions', () {
    const source = ExtractedDocument(
      format: ImportFormat.pdf,
      lines: [
        ExtractedLine(text: 'Alex Morgan'),
        ExtractedLine(text: 'Projects'),
        ExtractedLine(text: 'Image Tool', isBold: true),
        ExtractedLine(text: 'An image caption application.'),
        ExtractedLine(text: 'Chat Tool', isBold: true),
        ExtractedLine(text: 'A document search application.'),
        ExtractedLine(text: 'Experience'),
        ExtractedLine(
          text: 'Backend Developer, Example Lab\t01/2024 – 02/2024',
          tableCells: ['Backend Developer, Example Lab', '01/2024 – 02/2024'],
          isBold: true,
        ),
        ExtractedLine(
          text: 'Built RESTful applications with\tCairo, Egypt',
          tableCells: ['Built RESTful applications with', 'Cairo, Egypt'],
        ),
        ExtractedLine(text: 'database integration.'),
        ExtractedLine(text: 'Skills'),
        ExtractedLine(text: 'Backend — Python, Django'),
        ExtractedLine(text: 'Networking Fundamentals', isBold: true),
        ExtractedLine(text: 'TCP/IP, DNS, and DHCP.', isBullet: true),
        ExtractedLine(text: 'Language'),
        ExtractedLine(text: 'English — Fluent', isBullet: true),
        ExtractedLine(text: 'Certificates'),
        ExtractedLine(
          text: 'Software Engineering\tDatabase Integration',
          tableCells: ['Software Engineering', 'Database Integration'],
          links: [
            'https://example.test/software',
            'https://example.test/database',
          ],
          linkLabels: {
            'https://example.test/software': 'SoftwareEngineering',
            'https://example.test/database': 'DatabaseIntegration',
          },
        ),
      ],
    );
    final profile = buildNewCvImportDraft(
      parseCvText(source),
      userId: 'owner',
      notesSectionTitle: 'Imported notes',
    );
    expect(profile.projects.map((p) => p.title), ['Image Tool', 'Chat Tool']);
    expect(profile.experiences.single.company, 'Example Lab');
    expect(profile.experiences.single.location, 'Cairo, Egypt');
    expect(
      profile.experiences.single.descriptions.single,
      'Built RESTful applications with database integration.',
    );
    expect(profile.skills.map((s) => s.name), [
      'Python',
      'Django',
      'TCP/IP',
      'DNS',
      'DHCP',
    ]);
    expect(profile.skills.last.category, 'Networking Fundamentals');
    expect(profile.languages.single.name, 'English');
    final entries = profile.customSections
        .singleWhere((s) => s.title == 'Certificates')
        .entries;
    expect(entries.map((e) => e.url), [
      'https://example.test/software',
      'https://example.test/database',
    ]);
    expect(
      profile.customSections.any((s) => s.title == 'Imported notes'),
      isFalse,
    );
  });
  test('soft line breaks, entry subheadings and header labels retain their context', () {
    final profile = importProfile();
    expect(
      profile.details.summary,
      'Builds reliable applications with a focus on clear architecture. Works with distributed teams.',
    );
    expect(
      profile.details.linkLabels['https://github.com/example'],
      'ExampleDeveloper',
    );
    expect(profile.details.militaryStatus, 'Exempt');
    expect(profile.customSections, isEmpty);
    expect(profile.projects.map((p) => p.title), ['Movie App', 'Store UI']);
    expect(profile.projects.first.resolvedDescriptions, hasLength(2));
    expect(profile.projects.last.websiteUrl, 'https://example.test/demo');
    expect(profile.projects.last.summary, isNull);
    expect(profile.skills.map((s) => s.name), [
      'Dart',
      'SQL',
      'Log, Journal & Traces Retrieval',
    ]);
  });

  test('institutions, grades and anchored links are mapped once and survive storage', () {
    final profile = UserProfile.fromJson(
      jsonDecode(jsonEncode(importProfile().toJson())),
    );
    final education = profile.education.single;
    expect(education.institution, 'Example University');
    expect(education.location, 'Cairo, Egypt');
    expect(education.fieldOfStudy, 'Computer Systems');
    expect(education.grade, 'Good');
    expect(education.description, 'Graduation project: Image classification.');
    expect(education.links, ['https://school.example.test']);
    expect(profile.experiences.single.company, 'Example Bank');
    expect(profile.experiences.single.links, ['https://bank.example.test']);
    expect(profile.details.militaryStatus, 'Exempt');
    final lines = flattenDocument(resolve(profile));
    expect(lines.where((l) => l.inlineLinks.isNotEmpty), hasLength(3));
    expect(
      lines.any((l) => l.text.contains('https://bank.example.test')),
      isFalse,
    );
    expect(lines.where((l) => l.text == 'Good'), hasLength(1));
    final bytes = const DocxDocumentBuilder().build(
      DocxBuildRequest(resolved: resolve(profile)),
    );
    final archive = ZipDecoder().decodeBytes(bytes);
    final xml = utf8.decode(
      archive.findFile('word/document.xml')!.content as List<int>,
    );
    final rels = utf8.decode(
      archive.findFile('word/_rels/document.xml.rels')!.content as List<int>,
    );
    expect(xml, contains('<w:jc w:val="both"/>'));
    expect(xml, isNot(contains('https://school.example.test')));
    expect(rels, contains('https://school.example.test'));
    expect(rels, contains('https://bank.example.test'));
  });

  testWidgets(
    'preview justifies the profile and places entry links beside headings',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DocumentView(resolved: resolve(importProfile())),
            ),
          ),
        ),
      );
      final summary = tester.widget<Text>(
        find.text(importProfile().details.summary!),
      );
      expect(summary.textAlign, TextAlign.justify);
      expect(find.byTooltip('Website'), findsNWidgets(3));
      expect(find.text('https://bank.example.test'), findsNothing);
      expect(find.text('Exempt'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('link display-name example is generic', (tester) async {
    final url = TextEditingController();
    final name = TextEditingController();
    addTearDown(url.dispose);
    addTearDown(name.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContactLinkFields(label: 'GitHub', url: url, displayName: name),
        ),
      ),
    );
    final field = tester.widget<TextField>(find.byType(TextField).last);
    expect(field.decoration!.hintText, 'My portfolio');
    expect(find.text('mtfooda'), findsNothing);
  });
}
