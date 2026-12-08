import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cv_portfolio_maker/app/biometric_lock.dart';
import 'package:cv_portfolio_maker/data/auth/biometric_authenticator.dart';

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/core/config/app_config.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/data/auth/auth_service.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_builder_wizard_screen.dart';
import 'package:cv_portfolio_maker/core/widgets/contact_link_fields.dart';
import 'package:cv_portfolio_maker/data/repositories.dart';

/// A signed-in [AuthService] with no external dependencies.
class _NoBiometrics extends Fake implements BiometricAuthenticator {
  @override
  bool get usesWindowsHello => false;
  @override
  Future<bool> isAvailable() async => false;
}

class _FakeAuthService implements AuthService {
  _FakeAuthService(this.user);

  final AuthUser user;

  @override
  AuthUser? get currentUser => user;

  @override
  Stream<AuthUser?> get authStateChanges => Stream<AuthUser?>.value(user);

  @override
  Future<AuthUser> signInWithGoogle() async => user;

  @override
  Future<AuthUser> signInLocally({String email = 'local@example.com'}) async =>
      user;

  @override
  Future<AuthUser?> restoreSession() async => user;

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthUser> registerWithEmail({
    required String email,
    required String password,
    required String fullName,
  }) async => user;

  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async => user;

  @override
  Future<void> resetPassword(String email) async {}

  @override
  bool get isRecoveringPassword => false;

  @override
  Future<void> updatePassword(String password) async {}
}

void main() {
  late Directory dir;
  late LocalBackendOrSupabase backend;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('cv_wizard_test');
    backend = LocalBackendOrSupabase.local(
      LocalBackend(LocalStore.forDirectory(dir)),
    );

    await backend.saveProfile(
      UserProfile(
        id: 'user-1',
        details: const ProfileDetails(
          fullName: 'Ada Lovelace',
          email: 'ada@example.com',
        ),
        experiences: const [
          ExperienceEntry(
            id: 'exp-1',
            position: 'Engineer',
            company: 'Analytical Engines',
            dateRange: DateRange(startIso: '2020-01-15', endIso: '2022-06-30'),
            descriptions: ['Built things'],
          ),
          // Currently employed, with a start date and no end date.
          ExperienceEntry(
            id: 'exp-2',
            position: 'Lead',
            company: 'Difference Engine',
            dateRange: DateRange(startIso: '2022-07-01', isCurrent: true),
          ),
        ],
        education: const [
          EducationEntry(
            id: 'edu-1',
            institution: 'Cambridge',
            qualification: 'BSc',
            fieldOfStudy: 'Mathematics',
            dateRange: DateRange(startIso: '2015-09-01', endIso: '2018-06-30'),
          ),
          // Optional dates entirely missing.
          EducationEntry(
            id: 'edu-2',
            institution: 'Open University',
            qualification: 'MSc',
          ),
        ],
        languages: const [
          LanguageEntry(id: 'lang-1', name: 'English', proficiency: 5),
        ],
      ),
    );
  });

  tearDown(() {
    // The local store may still hold a handle on some platforms; a failed
    // temp cleanup must never fail the test.
    try {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Ignored: the OS will reclaim the temporary directory.
    }
  });

  /// Advances the widget tree while allowing the local JSON store's real
  /// file I/O to complete, which the fake-async test zone would otherwise
  /// block forever.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
    await tester.pump();
  }

  Future<void> pumpWizard(
    WidgetTester tester, {
    bool createDocument = true,
  }) async {
    if (createDocument) {
      await tester.runAsync(
        () => backend.saveDocument(
          const CvDocument(
            id: 'editing',
            ownerId: 'user-1',
            title: 'Existing CV',
          ),
        ),
      );
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          biometricAuthenticatorProvider.overrideWithValue(_NoBiometrics()),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              supabaseUrl: '',
              supabaseAnonKey: '',
              googleWebClientId: '',
              googleIosClientId: '',
              shareBaseUrl: 'https://example.test',
            ),
          ),
          backendProvider.overrideWithValue(backend),
          authServiceProvider.overrideWithValue(
            _FakeAuthService(
              const AuthUser(id: 'user-1', email: 'ada@example.com'),
            ),
          ),
        ],
        child: const MaterialApp(
          home: CvBuilderWizardScreen(documentId: 'editing'),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String label) async {
    final finder = find.text(label);
    expect(finder, findsWidgets, reason: 'Expected a "$label" control');
    await tester.tap(finder.first);
    await settle(tester);
  }

  Future<CvBuilderDraft> readDraft(WidgetTester tester) async {
    for (var attempt = 0; attempt < 20; attempt++) {
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      if (draft != null) return draft;
      await settle(tester);
    }
    throw TestFailure('The builder draft was not persisted');
  }

  testWidgets(
    'reopening a saved CV restores renamed headings and removed pages',
    (tester) async {
      await tester.runAsync(
        () => backend.saveDocument(
          const CvDocument(
            id: 'editing',
            ownerId: 'user-1',
            title: 'CV',
            profileSnapshot: UserProfile(
              id: 'user-1',
              details: ProfileDetails(fullName: 'Ada Lovelace'),
            ),
            design: DocumentDesign(
              sections: [
                SectionConfig(
                  id: 'projects',
                  kind: SectionKind.projects,
                  customTitle: 'Selected Work',
                ),
                SectionConfig(
                  id: 'education',
                  kind: SectionKind.education,
                  visible: false,
                ),
              ],
            ),
          ),
        ),
      );
      await pumpWizard(tester, createDocument: false);
      await tapText(tester, 'Continue');
      await tapText(tester, 'Continue');
      expect(find.text('Selected Work'), findsOneWidget);
      expect(find.text('Education'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'custom pages can be added renamed and removed and keep full project fields',
    (tester) async {
      await tester.runAsync(
        () => backend.saveCvDraft(
          'user-1',
          'editing',
          const CvBuilderDraft(
            profile: UserProfile(
              id: 'user-1',
              details: ProfileDetails(fullName: 'Ada Lovelace'),
              customSections: [
                CustomSection(
                  id: 'imported',
                  title: 'Embedded Work',
                  category: CustomSectionCategory.projects,
                  entries: [
                    CustomEntry(
                      id: 'garage',
                      title: 'Garage Controller',
                      content: 'Controls doors',
                    ),
                  ],
                ),
              ],
            ),
            step: 6,
            activeCustomSectionId: 'imported',
          ),
        ),
      );
      await pumpWizard(tester);
      expect(find.text('Garage Controller'), findsOneWidget);
      await tester.tap(find.byTooltip('Rename page'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Embedded Systems');
      await tapText(tester, 'Save');
      expect(find.text('Embedded Work'), findsNothing);
      expect(find.text('Embedded Systems'), findsWidgets);

      await tester.tap(find.byTooltip('Add entry'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Mobile Work');
      await tapText(tester, 'Save');
      expect(find.text('Garage Controller'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add entry').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Project title'),
        'Travel Planner',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Short summary'),
        'Plan journeys offline',
      );
      final tech = find.widgetWithText(TextFormField, 'Technologies');
      await tester.ensureVisible(tech);
      await tester.enterText(tech, 'Flutter, Dart');
      final source = find.widgetWithText(
        TextFormField,
        'GitHub / repository URL',
      );
      await tester.ensureVisible(source);
      await tester.enterText(source, 'https://github.com/example/travel');
      final website = find.widgetWithText(
        TextFormField,
        'Project website URL (optional)',
      );
      await tester.ensureVisible(website);
      await tester.enterText(website, 'https://travel.example.test');
      await tapText(tester, 'Save');
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      expect(
        draft!.activeCustomSectionId,
        draft.profile.customSections.last.id,
      );
      expect(draft.profile.customSections.first.title, 'Embedded Systems');
      final entry = draft.profile.customSections.last.entries.single;
      expect(entry.project!.summary, 'Plan journeys offline');
      expect(entry.project!.technologies, ['Flutter', 'Dart']);
      expect(entry.project!.sourceUrl, 'https://github.com/example/travel');
      expect(entry.project!.websiteUrl, 'https://travel.example.test');
      await settle(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Travel Planner'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'https://github.com/example/travel'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'https://travel.example.test'),
        findsOneWidget,
      );
      await tester.ensureVisible(website);
      await tester.enterText(website, 'https://updated.example.test');
      await tapText(tester, 'Save');
      expect(
        (await tester.runAsync(() => backend.loadCvDraft('user-1', 'editing')))!
            .profile
            .customSections
            .last
            .entries
            .single
            .project!
            .websiteUrl,
        'https://updated.example.test',
      );
      await tester.tap(find.byTooltip('Delete page'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settle(tester);
      final deleted = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      expect(deleted!.profile.customSections, hasLength(1));
      expect(find.text('Mobile Work'), findsNothing);
      expect(find.text('Projects'), findsNothing);
      expect(find.text('Education'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'standard pages can be renamed deleted and excluded from review',
    (tester) async {
      await tester.runAsync(
        () => backend.saveCvDraft(
          'user-1',
          'editing',
          const CvBuilderDraft(
            profile: UserProfile(
              id: 'user-1',
              details: ProfileDetails(fullName: 'Ada Lovelace'),
            ),
            step: 3,
          ),
        ),
      );
      await pumpWizard(tester);
      await tester.tap(find.byTooltip('Rename page'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Selected Work');
      await tapText(tester, 'Save');
      await tester.pumpAndSettle();
      expect(find.text('Selected Work'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete page'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settle(tester);
      expect(find.text('Skills'), findsOneWidget);
      await tapText(tester, 'Skip');
      expect(find.text('Selected Work'), findsNothing);
      expect(find.text('Projects'), findsNothing);
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      expect(draft!.removedSections, contains('projects'));
      expect(draft.sectionTitles['projects'], 'Selected Work');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester);
    },
  );

  testWidgets(
    'contact display names save with destinations and preserve other links',
    (tester) async {
      const githubUrl = 'https://github.com/example-user';
      const otherUrl = 'https://example.test/profile';
      await tester.runAsync(
        () => backend.saveProfile(
          UserProfile(
            id: 'user-1',
            details: const ProfileDetails(
              fullName: 'Ada Lovelace',
              email: 'ada@example.com',
              avatarUrl: 'https://example.test/avatar.png',
              website: 'https://example.test',
              links: [githubUrl, otherUrl],
              linkLabels: {otherUrl: 'Other profile'},
            ),
          ),
        ),
      );
      await pumpWizard(tester);
      final githubFields = find.byWidgetPredicate(
        (w) => w is ContactLinkFields && w.label == 'GitHub',
      );
      final labelField = find
          .descendant(of: githubFields, matching: find.byType(TextFormField))
          .last;
      await tester.ensureVisible(labelField);
      await tester.enterText(labelField, 'dev-name');
      await tapText(tester, 'Continue');
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      final saved = draft!.profile;
      expect(saved.details.links, contains(githubUrl));
      expect(saved.details.linkLabels[githubUrl], 'dev-name');
      expect(saved.details.links, contains(otherUrl));
      expect(saved.details.linkLabels[otherUrl], 'Other profile');
      expect(saved.details.avatarUrl, 'https://example.test/avatar.png');
      await tapText(tester, 'Back');
      final extraLink = find.widgetWithText(TextFormField, otherUrl);
      expect(extraLink, findsOneWidget);
      await tester.ensureVisible(extraLink);
      await tester.enterText(extraLink, 'https://example.test/updated');
      await tapText(tester, 'Continue');
      final updated = await readDraft(tester);
      expect(
        updated.profile.details.links,
        contains('https://example.test/updated'),
      );
      expect(updated.profile.details.links, isNot(contains(otherUrl)));
      await tapText(tester, 'Back');
      final remove = find.text('Remove link');
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tapText(tester, 'Continue');
      final removed = await readDraft(tester);
      expect(
        removed.profile.details.links,
        isNot(contains('https://example.test/updated')),
      );
      expect(removed.profile.details.links, contains(githubUrl));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Continue through to Review renders every date range', (
    tester,
  ) async {
    await pumpWizard(tester);

    // Personal -> Experience -> Education -> Projects -> Skills -> Languages.
    for (var step = 0; step < 5; step++) {
      await tapText(tester, 'Continue');
    }

    // Languages step is now visible.
    expect(find.text('Languages'), findsWidgets);

    // Languages -> Additional entries -> Review.
    await tapText(tester, 'Continue');
    expect(find.byKey(const ValueKey('add-custom-entry')), findsOneWidget);
    await tapText(tester, 'Continue');

    // Review must render without throwing.
    expect(tester.takeException(), isNull);
    expect(find.text('Review & Custom Content'), findsWidgets);

    // Formatted ranges, including current employment and missing dates.
    expect(find.textContaining('Jan 2020 - Jun 2022'), findsWidgets);
    expect(find.textContaining('Jul 2022 - Present'), findsWidgets);
    expect(find.textContaining('Sep 2015 - Jun 2018'), findsWidgets);
  });

  testWidgets(
    'experience descriptions retain old items and save a pending labelled item',
    (tester) async {
      await pumpWizard(tester);
      await tapText(tester, 'Continue');
      await tapText(tester, 'Engineer');
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining('Built things', findRichText: true),
        findsOneWidget,
      );
      final dropdown = find.descendant(
        of: find.byKey(const ValueKey('description-heading')),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.enterText(dropdown, 'Architecture');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Architecture').last);
      await tester.pumpAndSettle();
      final input = find.widgetWithText(TextField, 'Entry text');
      await tester.ensureVisible(input);
      await tester.enterText(input, 'Clean architecture with Cubit');
      final save = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Add'),
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      await settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      await tapText(tester, 'Continue');
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('user-1', 'editing'),
      );
      final descriptions =
          draft!.profile.experiences.first.resolvedDescriptions;
      expect(descriptions.map((e) => e.formatted), [
        'Built things',
        'Architecture: Clean architecture with Cubit',
      ]);
      expect(descriptions.last.label, 'Architecture');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Skip jumps to Review and Back returns through additional entries',
    (tester) async {
      await pumpWizard(tester);

      await tapText(tester, 'Skip');
      expect(find.text('Review & Custom Content'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Back');
      expect(find.byKey(const ValueKey('add-custom-entry')), findsOneWidget);
      await tapText(tester, 'Back');
      expect(find.text('Languages'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Continue');
      await tapText(tester, 'Continue');
      expect(find.text('Review & Custom Content'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}
