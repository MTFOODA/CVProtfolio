import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/router.dart';
import 'package:cv_portfolio_maker/app/session.dart';
import 'package:cv_portfolio_maker/core/ai/local_cv_ai.dart';
import 'package:cv_portfolio_maker/core/config/app_config.dart';
import 'package:cv_portfolio_maker/core/import/import_models.dart';
import 'package:cv_portfolio_maker/core/theme/app_theme.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_builder_wizard_screen.dart';
import 'package:cv_portfolio_maker/features/job_match/job_match_controller.dart';
import 'package:cv_portfolio_maker/features/job_match/job_match_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'job_match_test.dart' as fixture;

final class _ImportFile extends PlatformFile {
  @override
  String get name => 'new-candidate.txt';
  final _bytes = Uint8List.fromList(
    utf8.encode(
      'New Candidate\nMobile Developer\nnew@example.test\n+201012345678\nProfile\nFlutter developer building mobile applications.\nSkills\nFlutter, Dart\n',
    ),
  );
  @override
  Uri get uri => Uri.file('/new-candidate.txt');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => _bytes.length;
  @override
  Future<int> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

class _Picker extends FilePickerPlatform {
  int calls = 0;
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
  }) async {
    calls++;
    return _ImportFile();
  }
}

Future<void> settle(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final cache = File(Platform.resolvedExecutable).parent.parent.parent;
    final material = File(
      '${cache.path}/material_fonts/materialicons-regular.otf',
    );
    if (material.existsSync()) {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(material.readAsBytes().then(ByteData.sublistView))).load();
    }
    for (final font in {
      'inter': 'Inter-Regular.ttf',
      'interBold': 'Inter-Bold.ttf',
      'tajawal': 'Tajawal-Regular.ttf',
    }.entries) {
      await (FontLoader(
        font.key,
      )..addFont(rootBundle.load('assets/google_fonts/${font.value}'))).load();
    }
  });
  late Directory directory;
  late LocalBackend local;
  late ProviderContainer container;
  late fixture.TestJobAi ai;
  final screenshot = GlobalKey();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = Directory.systemTemp.createTempSync('job_match_ui');
    local = LocalBackend(LocalStore.forDirectory(directory));
    await local.saveProfile(fixture.candidate);
    await local.saveDocument(fixture.document);
    ai = fixture.TestJobAi();
    container = ProviderContainer(
      overrides: [
        backendProvider.overrideWithValue(LocalBackendOrSupabase.local(local)),
        sessionProvider2.overrideWith(fixture.JobTestSession.new),
        localCvAiProvider.overrideWithValue(ai),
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
    await container.read(sessionProvider2.future);
    await fixture.waitForHistory(container);
  });
  tearDown(() async {
    container.dispose();
    ai.dispose();
    await directory.delete(recursive: true);
  });

  Future<void> mount(
    WidgetTester tester, {
    double width = 390,
    bool arabic = false,
    bool dark = false,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await container.read(documentsProvider('owner').future);
      await container.read(profileProvider('owner').future);
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: Locale(arabic ? 'ar' : 'en'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: dark ? AppTheme.dark() : AppTheme.light(),
          home: RepaintBoundary(
            key: screenshot,
            child: Directionality(
              textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
              child: const JobMatchScreen(),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> saveScreenshot(WidgetTester tester, String name) async {
    await tester.runAsync(() async {
      final boundary =
          screenshot.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      final file = File('build/job-match-review/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  for (final width in [390.0, 1440.0]) {
    for (final arabic in [false, true]) {
      testWidgets(
        'assistant layout, pinned composer, reports and edits width=$width ar=$arabic',
        (tester) async {
          final controller = container.read(jobMatchProvider.notifier);
          controller.select('cv');
          controller.setJobDescription(fixture.job);
          await mount(tester, width: width, arabic: arabic, dark: arabic);
          expect(
            find.byKey(const ValueKey('job-match-composer')),
            findsOneWidget,
          );
          final composerBefore = tester.getRect(
            find.byKey(const ValueKey('job-match-composer')),
          );
          final analyze = find.byKey(const ValueKey('job-match-analyze'));
          await tester.ensureVisible(analyze);
          await settle(tester);
          await tester.tap(analyze);
          await settle(tester);
          expect(ai.analysisCalls, 1);
          expect(find.text('80%'), findsWidgets);
          expect(
            find.text(
              arabic
                  ? '\u062a\u0641\u0627\u0635\u064a\u0644 \u0627\u0644\u062a\u0648\u0627\u0641\u0642'
                  : 'Detailed breakdown',
            ),
            findsOneWidget,
          );
          expect(
            tester.getRect(find.byKey(const ValueKey('job-match-composer'))),
            composerBefore,
          );
          await saveScreenshot(
            tester,
            'results-${width.toInt()}-${arabic ? 'ar-dark' : 'en'}',
          );
          final request = find.byKey(const ValueKey('job-match-chat-request'));
          await tester.enterText(request, 'Improve my summary.');
          await tester.tap(find.byKey(const ValueKey('job-match-send')));
          await settle(tester);
          expect(container.read(jobMatchProvider).proposal, isNotNull);
          expect(
            (await tester.runAsync(() => local.loadDocument('cv', 'owner')))!
                .profileSnapshot!
                .details
                .summary,
            fixture.candidate.details.summary,
          );
          final apply = find.byKey(const ValueKey('job-match-apply'));
          await tester.ensureVisible(apply);
          await settle(tester);
          await tester.tap(apply);
          for (
            var i = 0;
            i < 100 && container.read(jobMatchProvider).busy;
            i++
          ) {
            await settle(tester, 1);
          }
          expect(
            container.read(jobMatchProvider).undo,
            isNotNull,
            reason: container.read(jobMatchProvider).error,
          );
          final undo = find.byKey(const ValueKey('job-match-undo'));
          await tester.ensureVisible(undo);
          await tester.tap(undo);
          for (
            var i = 0;
            i < 100 && container.read(jobMatchProvider).busy;
            i++
          ) {
            await settle(tester, 1);
          }
          expect(container.read(jobMatchProvider).busy, isFalse);
          expect(container.read(jobMatchProvider).error, isNull);
          expect(
            (await tester.runAsync(() => local.loadDocument('cv', 'owner')))!
                .profileSnapshot!
                .details
                .summary,
            fixture.candidate.details.summary,
          );
          expect(tester.takeException(), isNull);
          await settle(tester, 25);
          await tester.runAsync(controller.flushHistory);
          await tester.pumpWidget(const SizedBox());
          await tester.pump();
        },
      );
    }
  }

  testWidgets(
    'paperclip invokes existing import flow without replacing a saved CV',
    (tester) async {
      final picker = _Picker(), previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final signed = ValueNotifier(true);
      final router = buildRouter(
        isSignedIn: signed,
        currentUserId: () => 'owner',
      );
      addTearDown(router.dispose);
      addTearDown(signed.dispose);
      router.go('/job-match');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await settle(tester, 25);
      await tester.tap(find.byKey(const ValueKey('job-match-attach')));
      await settle(tester, 80);
      expect(picker.calls, 1);
      expect(find.byType(CvBuilderWizardScreen), findsWidgets);
      final draft = await tester.runAsync(
        () => local.loadCvDraft('owner', importDraftKey),
      );
      expect(draft, isNotNull);
      expect(draft!.profile.details.fullName, contains('New Candidate'));
      expect(
        (await tester.runAsync(() => local.loadDocument('cv', 'owner')))!
            .profileSnapshot!
            .toJson(),
        fixture.candidate.toJson(),
      );
      // Simulate the wizard saving the imported CV, then returning to chat.
      await tester.runAsync(
        () => local.saveDocument(
          fixture.document.copyWith(
            id: 'imported-cv',
            title: 'New Candidate',
            profileSnapshot: draft.profile,
          ),
        ),
      );
      router.pop();
      await settle(tester, 40);
      expect(container.read(jobMatchProvider).documentId, 'imported-cv');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'history supports new chats, switching and search with current theme',
    (tester) async {
      final controller = container.read(jobMatchProvider.notifier);
      controller.select('cv');
      controller.setJobMetadata(jobTitle: 'Flutter role', company: 'Example');
      controller.setJobDescription(fixture.job);
      final first = container.read(jobMatchProvider).conversationId;
      controller.newChat();
      controller.setJobMetadata(jobTitle: 'Backend role');
      await mount(tester, width: 1440);
      expect(find.text('Flutter role'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('job-match-search')),
        'Flutter',
      );
      await tester.pump();
      expect(
        find.descendant(
          of: find.byType(ListTile),
          matching: find.text('Backend role'),
        ),
        findsNothing,
      );
      await tester.tap(find.byKey(ValueKey('job-match-conversation:$first')));
      await settle(tester);
      expect(container.read(jobMatchProvider).conversationId, first);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('job-match-job-title')),
            )
            .controller!
            .text,
        'Flutter role',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
}
