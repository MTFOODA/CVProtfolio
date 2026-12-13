import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/router.dart';
import 'package:cv_portfolio_maker/app/session.dart';
import 'package:cv_portfolio_maker/app/biometric_lock.dart';
import 'package:cv_portfolio_maker/core/config/app_config.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:cv_portfolio_maker/data/repositories.dart';
import 'package:cv_portfolio_maker/data/auth/auth_service.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_builder_wizard_screen.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_import_flow.dart';
import 'package:cv_portfolio_maker/features/auth/login_screen.dart';
import 'package:cv_portfolio_maker/features/editor/document_editor_screen.dart';
import 'package:cv_portfolio_maker/main.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Session extends SessionController {
  @override
  Future<AuthUser?> build() async =>
      const AuthUser(id: 'owner', email: 'ada@example.test');
}

class _Auth extends Fake implements AuthService {
  final events = StreamController<AuthUser?>.broadcast();
  @override
  AuthUser? get currentUser =>
      const AuthUser(id: 'owner', email: 'ada@example.test');
  @override
  Stream<AuthUser?> get authStateChanges => events.stream;
  @override
  bool get isRecoveringPassword => false;
  @override
  Future<AuthUser?> restoreSession() async => currentUser;
  @override
  Future<AuthUser> signInWithEmail({
    required String email,
    required String password,
  }) async => currentUser!;
}

final class _File extends PlatformFile {
  _File(this.name, this.stream);
  @override
  final String name;
  final Stream<Uint8List> stream;
  @override
  int? lengthSync() => null;
  @override
  Stream<Uint8List> readAsByteStream() => stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Picker extends FilePickerPlatform {
  PlatformFile? file;
  Future<PlatformFile?> Function()? onPick;
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => onPick != null ? await onPick!() : file;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  late Directory directory;
  late LocalBackend backend;
  late _Picker picker;
  late FilePickerPlatform originalPicker;
  late GoRouter router;
  const original = UserProfile(
    id: 'owner',
    details: ProfileDetails(fullName: 'Ada Lovelace'),
  );
  const text = 'Grace Hopper\nSoftware Engineer\n\nSkills\nDart, Flutter\n';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = Directory.systemTemp.createTempSync('cv_import_flow_');
    backend = LocalBackend(LocalStore.forDirectory(directory));
    await backend.saveProfile(original);
    await backend.saveCvDraft(
      'owner',
      'new',
      CvBuilderDraft(profile: original),
    );
    originalPicker = FilePickerPlatform.instance;
    picker = _Picker();
    FilePickerPlatform.instance = picker;
    router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Consumer(
            builder: (context, ref, child) => Scaffold(
              body: FilledButton(
                onPressed: () => runCvImport(context, ref, 'owner'),
                child: const Text('Import CV'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/wizard/import',
          builder: (_, state) => const Scaffold(body: Text('Imported wizard')),
        ),
      ],
    );
  });
  tearDown(() async {
    FilePickerPlatform.instance = originalPicker;
    router.dispose();
    await directory.delete(recursive: true);
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendProvider.overrideWithValue(
            LocalBackendOrSupabase.local(backend),
          ),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.tap(find.text('Import CV'));
    await _settle(tester);
  }

  testWidgets(
    'resume icon appears only for imports, survives restart and disappears after Generate',
    (tester) async {
      final auth = _Auth();
      ProviderContainer createContainer() => ProviderContainer(
        overrides: [
          backendProvider.overrideWithValue(
            LocalBackendOrSupabase.local(backend),
          ),
          authServiceProvider.overrideWithValue(auth),
          appConfigProvider.overrideWithValue(
            const AppConfig(
              supabaseUrl: '',
              supabaseAnonKey: '',
              googleWebClientId: '',
              googleIosClientId: '',
              shareBaseUrl: 'https://example.test',
            ),
          ),
        ],
      );
      var container = createContainer();
      addTearDown(() async {
        container.dispose();
        await auth.events.close();
      });
      await container.read(sessionProvider2.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CVPortfolioStudio(),
        ),
      );
      await _settle(tester);
      // The manual 'new' draft is already present; it must not show this action.
      expect(find.byKey(const ValueKey('resume-import-draft')), findsNothing);
      picker.file = _File(
        'cv.txt',
        Stream.value(Uint8List.fromList(utf8.encode(text))),
      );
      await tester.tap(find.text('Import existing CV'));
      await _settle(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Grace Imported',
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      // No debounce time passes: backgrounding must flush the latest edit.
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      expect(
        (await tester.runAsync(
          () => backend.loadCvDraft('owner', importDraftKey),
        ))!.profile.details.fullName,
        'Grace Imported',
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      await tester.tap(find.byTooltip('Home').last);
      await _settle(tester);
      expect(find.byKey(const ValueKey('resume-import-draft')), findsOneWidget);
      expect(
        await tester.runAsync(
          () => container.read(importDraftProvider('other').future),
        ),
        isNull,
      );

      // Recreate app + provider state while retaining only repository storage.
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
      container.dispose();
      container = createContainer();
      await container.read(sessionProvider2.future);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const CVPortfolioStudio(),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const ValueKey('resume-import-draft')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('resume-import-draft')));
      await _settle(tester);
      expect(find.text('Experience'), findsOneWidget);
      final saved = await tester.runAsync(
        () => backend.loadCvDraft('owner', importDraftKey),
      );
      expect(saved!.step, 1);
      expect(saved.profile.details.fullName, 'Grace Imported');
      expect(saved.profile.skills.map((entry) => entry.name), [
        'Dart',
        'Flutter',
      ]);
      await tester.tap(find.text('Skip'));
      await _settle(tester);
      final appRouter = GoRouter.of(tester.element(find.byType(Scaffold).last));
      await tester.tap(find.text('Generate CV'));
      for (
        var i = 0;
        i < 20 && find.byType(DocumentEditorScreen).evaluate().isEmpty;
        i++
      ) {
        await _settle(tester);
      }
      expect(find.byType(DocumentEditorScreen), findsOneWidget);
      expect(
        await tester.runAsync(
          () => backend.loadCvDraft('owner', importDraftKey),
        ),
        isNull,
        reason: 'Generate must delete the draft before returning home',
      );
      appRouter.go('/');
      await _settle(tester);
      expect(find.byKey(const ValueKey('resume-import-draft')), findsNothing);
      expect(
        await tester.runAsync(
          () => backend.loadCvDraft('owner', importDraftKey),
        ),
        isNull,
      );
      expect(
        (await tester.runAsync(() => backend.loadCvDraft('owner', 'new')))!
            .profile
            .details
            .fullName,
        'Ada Lovelace',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
    },
  );

  for (final cancel in [false, true]) {
    testWidgets(
      'biometric session survives native picker lifecycle (cancel: $cancel)',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'auth.biometric.owner': 'owner',
        });
        final auth = _Auth();
        final container = ProviderContainer(
          overrides: [
            backendProvider.overrideWithValue(
              LocalBackendOrSupabase.local(backend),
            ),
            authServiceProvider.overrideWithValue(auth),
            appConfigProvider.overrideWithValue(
              const AppConfig(
                supabaseUrl: '',
                supabaseAnonKey: '',
                googleWebClientId: '',
                googleIosClientId: '',
                shareBaseUrl: 'https://example.test',
              ),
            ),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await auth.events.close();
        });
        await container.read(sessionProvider2.future);
        await container
            .read(sessionProvider2.notifier)
            .signInWithEmail(email: 'ada@example.test', password: 'test');
        final picked = Completer<PlatformFile?>();
        picker.onPick = () => picked.future;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const CVPortfolioStudio(),
          ),
        );
        await _settle(tester);
        await tester.tap(find.text('Import existing CV'));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await _settle(tester);
        expect(container.read(sessionProvider2).value?.id, 'owner');
        expect(find.byType(LoginScreen), findsNothing);
        picked.complete(
          cancel
              ? null
              : _File(
                  'cv.txt',
                  Stream.value(Uint8List.fromList(utf8.encode(text))),
                ),
        );
        await _settle(tester);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _settle(tester);
        expect(container.read(sessionProvider2).value?.id, 'owner');
        expect(find.byType(LoginScreen), findsNothing);
        if (cancel) {
          expect(
            await tester.runAsync(
              () => backend.loadCvDraft('owner', importDraftKey),
            ),
            isNull,
          );
        } else {
          expect(
            find.byWidgetPredicate(
              (w) => w is CvBuilderWizardScreen && w.importDraft,
            ),
            findsOneWidget,
          );
          expect(
            (await tester.runAsync(
              () => backend.loadCvDraft('owner', importDraftKey),
            ))!.profile.skills.map((s) => s.name),
            ['Dart', 'Flutter'],
          );
        }
        // The picker exemption must be gone before the next ordinary app exit.
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await _settle(tester);
        expect(container.read(biometricLockProvider).locked, isTrue);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await _settle(tester);
      },
    );
  }

  testWidgets(
    'dashboard import button opens the real wizard with imported content',
    (tester) async {
      router.dispose();
      final signed = ValueNotifier(true);
      addTearDown(signed.dispose);
      router = buildRouter(isSignedIn: signed, currentUserId: () => 'owner');
      picker.file = _File(
        'cv.txt',
        Stream.value(
          Uint8List.fromList(
            utf8.encode('''$text
Courses
Flutter Foundations - Academy
Jan 2022 - Feb 2022
• Learned mobile development
Advanced Dart - Code School
Mar 2023 - Apr 2023
• Learned isolates

Mobile Projects
Travel App
Jan 2024 - May 2024
• Offline travel planning
'''),
          ),
        ),
      );
      await tester.runAsync(
        () => backend.saveDocument(
          const CvDocument(
            id: 'old-cv',
            ownerId: 'owner',
            title: 'Old CV',
            profileSnapshot: original,
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendProvider.overrideWithValue(
              LocalBackendOrSupabase.local(backend),
            ),
            sessionProvider2.overrideWith(_Session.new),
            appConfigProvider.overrideWithValue(
              const AppConfig(
                supabaseUrl: '',
                supabaseAnonKey: '',
                googleWebClientId: '',
                googleIosClientId: '',
                shareBaseUrl: 'https://example.test',
              ),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Import existing CV'));
      await _settle(tester);

      expect(
        find.byWidgetPredicate(
          (w) => w is CvBuilderWizardScreen && w.importDraft,
        ),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(TextFormField, 'Grace Hopper'),
        findsOneWidget,
      );
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('owner', importDraftKey),
      );
      expect(draft!.profile.skills.map((s) => s.name), ['Dart', 'Flutter']);
      expect(draft.profile.customSections.map((section) => section.title), [
        'Courses',
        'Mobile Projects',
      ]);
      // Follow the actual builder stages, including editable course entries.
      final phone = find.widgetWithText(TextFormField, 'Phone');
      await tester.ensureVisible(phone);
      await tester.enterText(phone, '01207910397');
      for (var step = 0; step < 6; step++) {
        await tester.tap(find.text('Continue'));
        await _settle(tester);
      }
      expect(find.text('Flutter Foundations'), findsOneWidget);
      expect(find.text('Advanced Dart'), findsOneWidget);
      expect(find.text('Travel App'), findsNothing);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      expect(find.text('Travel App'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await _settle(tester);
      await tester.tap(find.text('Generate CV'));
      for (
        var i = 0;
        i < 20 && find.byType(DocumentEditorScreen).evaluate().isEmpty;
        i++
      ) {
        await _settle(tester);
      }
      expect(find.byType(DocumentEditorScreen), findsOneWidget);
      final documents = await tester.runAsync(
        () => backend.listDocuments('owner'),
      );
      final cvs = documents!
          .where((doc) => doc.type == DocumentType.cv)
          .toList();
      expect(cvs, hasLength(2));
      final imported = cvs.singleWhere((doc) => doc.id != 'old-cv');
      expect(imported.profileSnapshot!.details.fullName, 'Grace Hopper');
      expect(imported.profileSnapshot!.details.phone, '+201207910397');
      expect(
        imported.profileSnapshot!.customSections.first.entries,
        hasLength(2),
      );
      expect(
        imported.profileSnapshot!.customSections.first.entries.first.content,
        contains('mobile development'),
      );
      expect(
        imported
            .profileSnapshot!
            .customSections
            .first
            .entries
            .last
            .dateRange
            .endIso,
        '2023-04-01',
      );
      expect(
        cvs.singleWhere((doc) => doc.id == 'old-cv').profileSnapshot!.toJson(),
        original.toJson(),
      );
      // Simulate the design editor's completed repository write, then return
      // to the SAME builder and change content. The latest design must win.
      final design = imported.design.copyWith(
        typography: imported.design.typography.copyWith(bodyFontSize: 14),
        presentation: imported.design.presentation.copyWith(
          showSectionIcons: false,
          showEntryLinkIcons: false,
          skillsStyle: 'columns',
          skillsColumns: 3,
        ),
        sections: imported.design.sections.reversed
            .map(
              (section) => section.kind == SectionKind.custom
                  ? section.copyWith(
                      customTitle: () => 'My ${section.customTitle}',
                    )
                  : section,
            )
            .toList(),
      );
      await tester.runAsync(
        () => backend.saveDocument(
          imported.copyWith(title: 'My chosen title', design: design),
        ),
      );
      GoRouter.of(tester.element(find.byType(DocumentEditorScreen))).pop();
      await _settle(tester);
      expect(find.text('Generate CV'), findsOneWidget);
      expect(find.byKey(const Key('cv-ai-assistant')), findsOneWidget);
      for (
        var i = 0;
        i < 10 &&
            find.widgetWithText(TextFormField, 'Full name').evaluate().isEmpty;
        i++
      ) {
        await tester.tap(find.text('Back'));
        await _settle(tester);
      }
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Grace Updated',
      );
      await tester.tap(find.text('Skip'));
      await _settle(tester);
      await tester.tap(find.text('Generate CV'));
      for (
        var i = 0;
        i < 20 && find.byType(DocumentEditorScreen).evaluate().isEmpty;
        i++
      ) {
        await _settle(tester);
      }
      final updated = await tester.runAsync(
        () => backend.loadDocument(imported.id, 'owner'),
      );
      expect(updated!.title, 'My chosen title');
      expect(updated.design.toJson(), design.toJson());
      expect(updated.profileSnapshot!.details.fullName, 'Grace Updated');
      expect(
        (await tester.runAsync(() => backend.listDocuments('owner')))!
            .where((d) => d.type == DocumentType.cv),
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
    },
  );

  testWidgets(
    'new import uses only extracted data and opens the builder directly',
    (tester) async {
      picker.file = _File(
        'cv.txt',
        Stream.value(Uint8List.fromList(utf8.encode(text))),
      );
      await start(tester);

      expect(find.text('Imported wizard'), findsOneWidget);
      final draft = await tester.runAsync(
        () => backend.loadCvDraft('owner', importDraftKey),
      );
      expect(draft!.profile.skills.map((s) => s.name), ['Dart', 'Flutter']);
      expect(draft.profile.details.fullName, 'Grace Hopper');
      expect(
        (await tester.runAsync(() => backend.loadCvDraft('owner', 'new')))!
            .profile
            .details
            .fullName,
        'Ada Lovelace',
      );
      expect(
        (await tester.runAsync(() => backend.loadProfile('owner')))!.skills,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('picker cancellation leaves storage and navigation alone', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(router.routeInformationProvider.value.uri.path, '/');
    expect(
      await tester.runAsync(() => backend.loadCvDraft('owner', importDraftKey)),
      isNull,
    );
  });

  testWidgets('cancelling replacement preserves an unfinished import draft', (
    tester,
  ) async {
    await tester.runAsync(
      () => backend.saveCvDraft(
        'owner',
        importDraftKey,
        CvBuilderDraft(profile: original),
      ),
    );
    picker.file = _File(
      'cv.txt',
      Stream.value(Uint8List.fromList(utf8.encode(text))),
    );
    await start(tester);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(
      await tester.runAsync(() => backend.loadCvDraft('owner', importDraftKey)),
      isNotNull,
    );
    expect(
      (await tester.runAsync(
        () => backend.loadCvDraft('owner', importDraftKey),
      ))!.profile.details.fullName,
      'Ada Lovelace',
    );
    expect(router.routeInformationProvider.value.uri.path, '/');
  });

  testWidgets('a corrupted PDF reports an error without saving', (
    tester,
  ) async {
    picker.file = _File(
      'cv.pdf',
      Stream.value(Uint8List.fromList(utf8.encode('invalid'))),
    );
    await start(tester);
    expect(find.byType(SnackBar), findsOneWidget);

    expect(
      await tester.runAsync(() => backend.loadCvDraft('owner', importDraftKey)),
      isNull,
    );
  });

  testWidgets(
    'system back during reading cannot dismiss progress and continue importing',
    (tester) async {
      final stream = StreamController<Uint8List>();
      picker.file = _File('cv.txt', stream.stream);
      await start(tester);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      stream.add(Uint8List.fromList(utf8.encode(text)));
      unawaited(stream.close());
      await _settle(tester);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('read failure after cancellation does not show an error', (
    tester,
  ) async {
    final stream = StreamController<Uint8List>();
    picker.file = _File('cv.txt', stream.stream);
    await start(tester);
    await tester.tap(find.text('Cancel'));
    stream.addError(StateError('read failed'));
    unawaited(stream.close());
    await _settle(tester);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
