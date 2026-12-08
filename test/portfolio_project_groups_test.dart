import 'dart:io';

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/router.dart';
import 'package:cv_portfolio_maker/app/session.dart';
import 'package:cv_portfolio_maker/core/config/app_config.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/theme/app_theme.dart';
import 'package:cv_portfolio_maker/data/auth/auth_service.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Session extends SessionController {
  @override
  Future<AuthUser?> build() async =>
      const AuthUser(id: 'owner', email: 'ada@example.test');
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  testWidgets(
    'owner portfolio shows each saved CV project group as a separate bottom page',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final directory = Directory.systemTemp.createTempSync(
        'portfolio_groups_',
      );
      final backend = LocalBackend(LocalStore.forDirectory(directory));
      const profile = UserProfile(
        id: 'owner',
        details: ProfileDetails(fullName: 'Ada'),
        customSections: [
          CustomSection(
            id: 'flutter',
            title: 'Flutter Projects',
            category: CustomSectionCategory.projects,
            entries: [CustomEntry(id: 'app', title: 'Flutter App')],
          ),
          CustomSection(
            id: 'embedded',
            title: 'Embedded Projects',
            category: CustomSectionCategory.projects,
            entries: [CustomEntry(id: 'garage', title: 'Garage Controller')],
          ),
        ],
      );
      await tester.runAsync(() async {
        await backend.saveProfile(profile);
        await backend.saveDocument(
          const CvDocument(
            id: 'cv',
            ownerId: 'owner',
            title: 'Ada CV',
            profileSnapshot: profile,
          ),
        );
      });
      final container = ProviderContainer(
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
      );
      final signedIn = ValueNotifier(true);
      final router = buildRouter(
        isSignedIn: signedIn,
        currentUserId: () => 'owner',
      );
      addTearDown(() async {
        router.dispose();
        signedIn.dispose();
        container.dispose();
        await directory.delete(recursive: true);
      });
      router.go('/portfolio');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await _settle(tester);
      expect(
        find.widgetWithText(NavigationDestination, 'Projects'),
        findsNothing,
      );
      expect(
        find.widgetWithText(NavigationDestination, 'Flutter Projects'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(NavigationDestination, 'Embedded Projects'),
        findsOneWidget,
      );
      await tester.tap(find.text('View Work'));
      await _settle(tester);
      expect(find.text('Flutter App'), findsOneWidget);
      expect(find.text('Garage Controller'), findsNothing);
      final embedded = find.widgetWithText(
        NavigationDestination,
        'Embedded Projects',
      );
      await tester.ensureVisible(embedded);
      await tester.tap(embedded);
      await _settle(tester);
      expect(find.text('Garage Controller'), findsOneWidget);
      expect(find.text('Flutter App'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await _settle(tester);
    },
  );
}
