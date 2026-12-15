import 'dart:io';

import 'package:cv_portfolio_maker/core/design/portfolio_themes.dart';
import 'package:cv_portfolio_maker/core/branding/app_branding.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/document_models.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/portfolio_appearance.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/render/resolved_document.dart';
import 'package:cv_portfolio_maker/core/render/section_titles.dart';
import 'package:cv_portfolio_maker/core/theme/app_theme.dart';
import 'package:cv_portfolio_maker/core/widgets/app_surfaces.dart';
import 'package:cv_portfolio_maker/data/local/local_repositories.dart';
import 'package:cv_portfolio_maker/data/local/local_store.dart';
import 'package:cv_portfolio_maker/data/portfolio_documents.dart';
import 'package:cv_portfolio_maker/features/portfolio/portfolio_navigation.dart';
import 'package:cv_portfolio_maker/features/portfolio/portfolio_settings_screen.dart';
import 'package:cv_portfolio_maker/features/portfolio/portfolio_theme.dart';
import 'package:cv_portfolio_maker/features/portfolio/public_portfolio_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _pages = [
  PortfolioPage.about,
  PortfolioPage.experience,
  for (var i = 0; i < 5; i++)
    PortfolioPage.projectSection('group-$i', 'Project category $i'),
];

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final rtl in [false, true]) {
      testWidgets(
        'side menu collapses to reachable icons and expands, width=$width rtl=$rtl',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          const profile = UserProfile(
            id: 'owner',
            details: ProfileDetails(fullName: 'Alex Morgan'),
            skills: [SkillEntry(id: 'dart', name: 'Dart')],
          );
          final document = CvDocument(
            id: 'portfolio',
            ownerId: 'owner',
            title: 'Portfolio',
            type: DocumentType.portfolio,
            isRtl: rtl,
            design: const DocumentDesign(
              portfolioAppearance: PortfolioAppearance(
                menu: PortfolioMenuStyle.side,
              ),
              sections: [
                SectionConfig(id: 'intro', kind: SectionKind.profile),
                SectionConfig(id: 'skills', kind: SectionKind.skills),
              ],
            ),
          );
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: AppTheme.light(),
                home: PublicPortfolioView(
                  document: document,
                  profile: profile,
                  resolved: ResolvedDocument.resolve(
                    document: document,
                    profile: profile,
                    defaultTitle: defaultTitleResolver('en'),
                  ),
                  onOpen: (_) {},
                  onDownload: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final toggle = find.byKey(
            const ValueKey('portfolio-top-menu-toggle'),
          );
          final sidebar = find.byKey(const ValueKey('portfolio-side-menu'));
          final brand = find.byKey(const ValueKey('portfolio-side-header'));
          final logo = find.byKey(const ValueKey('portfolio-header-logo'));
          expect(brand, findsOneWidget);
          expect(
            find.descendant(of: find.byType(AppBar), matching: brand),
            findsOneWidget,
          );
          expect(
            (tester.widget<Image>(logo).image as AssetImage).assetName,
            kAppLogoAsset,
          );
          final menuRect = tester.getRect(toggle);
          final logoRect = tester.getRect(logo);
          final sidebarRect = tester.getRect(sidebar);
          expect(menuRect.bottom, lessThanOrEqualTo(sidebarRect.top));
          expect(
            menuRect.center.dx,
            inInclusiveRange(sidebarRect.left, sidebarRect.right),
          );
          expect(menuRect.center.dy, closeTo(logoRect.center.dy, .1));
          expect(
            (menuRect.center.dx - logoRect.center.dx).abs(),
            lessThanOrEqualTo(52),
          );
          final expandedWidth = tester.getSize(sidebar).width;
          expect(expandedWidth, width < 700 ? 88 : 184);
          expect(
            find.descendant(of: sidebar, matching: find.text('Skills')),
            findsOneWidget,
          );
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(tester.getSize(sidebar).width, 64);
          expect(logo, findsOneWidget);
          expect(
            tester.getRect(toggle).center.dx,
            inInclusiveRange(
              tester.getRect(sidebar).left,
              tester.getRect(sidebar).right,
            ),
          );
          expect(
            find.descendant(of: sidebar, matching: find.byType(Text)),
            findsNothing,
          );
          expect(find.byTooltip('Skills'), findsOneWidget);
          expect(
            tester
                .widget<PortfolioMenuToggle>(find.byType(PortfolioMenuToggle))
                .expanded,
            isFalse,
          );
          await tester.tap(find.byKey(const ValueKey('portfolio-page:skills')));
          await tester.pumpAndSettle();
          expect(find.text('Dart'), findsOneWidget);
          expect(tester.getSize(sidebar).width, 64);
          final rect = tester.getRect(sidebar);
          expect(rtl ? rect.right : rect.left, closeTo(rtl ? width : 0, .1));
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(tester.getSize(sidebar).width, expandedWidth);
          expect(
            find.descendant(of: sidebar, matching: find.text('Skills')),
            findsOneWidget,
          );
          expect(find.text('Dart'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  for (final width in [390.0, 1440.0]) {
    for (final rtl in [false, true]) {
      testWidgets(
        'compact personal header keeps menu next to info, width=$width rtl=$rtl',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final profile = UserProfile(
            id: 'owner',
            details: ProfileDetails(
              fullName: rtl ? 'أحمد محمد علي' : 'Alex Morgan',
            ),
            skills: const [SkillEntry(id: 'dart', name: 'Dart')],
          );
          final document = CvDocument(
            id: 'portfolio',
            ownerId: 'owner',
            title: 'Portfolio',
            type: DocumentType.portfolio,
            design: const DocumentDesign(
              portfolioAppearance: PortfolioAppearance(
                menu: PortfolioMenuStyle.top,
              ),
              sections: [
                SectionConfig(id: 'intro', kind: SectionKind.profile),
                SectionConfig(id: 'skills', kind: SectionKind.skills),
              ],
            ),
          );
          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: AppTheme.light(),
                home: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: PublicPortfolioView(
                    document: document,
                    profile: profile,
                    resolved: ResolvedDocument.resolve(
                      document: document,
                      profile: profile,
                      defaultTitle: defaultTitleResolver('en'),
                    ),
                    onOpen: (_) {},
                    onDownload: () {},
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final bar = find.byType(AppBar);
          expect(tester.widget<AppBar>(bar).toolbarHeight, 56);
          expect(
            find.descendant(
              of: bar,
              matching: find.text(profile.details.fullName!),
            ),
            findsOneWidget,
          );
          expect(find.text('My Portfolio'), findsNothing);
          final toggle = find.byKey(
            const ValueKey('portfolio-top-menu-toggle'),
          );
          final info = tester.getRect(
            find.byKey(const ValueKey('portfolio-app-about')),
          );
          final menu = tester.getRect(toggle);
          expect(menu.center.dy, closeTo(info.center.dy, .1));
          expect(
            (menu.center.dx - info.center.dx).abs(),
            lessThanOrEqualTo(56),
          );
          final hero = find.byType(AppHeroSurface).first;
          expect(tester.getTopLeft(hero).dy, lessThanOrEqualTo(80));
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          final items = find.byKey(const ValueKey('portfolio-top-menu-items'));
          expect(
            tester.getTopLeft(items).dy,
            closeTo(tester.getBottomLeft(bar).dy, 1),
          );
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(items, findsNothing);
          expect(tester.getTopLeft(hero).dy, lessThanOrEqualTo(80));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  test(
    'appearance survives JSON and CV resync without replacing other settings',
    () async {
      final directory = Directory.systemTemp.createTempSync(
        'portfolio_appearance',
      );
      addTearDown(() => directory.delete(recursive: true));
      final backend = LocalBackend(LocalStore.forDirectory(directory));
      const cv = CvDocument(
        id: 'cv',
        ownerId: 'owner',
        title: 'CV',
        profileSnapshot: UserProfile(
          id: 'owner',
          details: ProfileDetails(fullName: 'Ada'),
        ),
      );
      await backend.saveDocument(cv);
      final paired = await syncCvPortfolio(backend, cv);
      final styled = paired.copyWith(
        design: paired.design.copyWith(
          templateId: 'rose',
          portfolioAppearance: const PortfolioAppearance(
            menu: PortfolioMenuStyle.side,
            background: PortfolioBackgroundStyle.circles,
          ),
        ),
      );
      await backend.saveDocument(styled);
      final saved = await syncCvPortfolio(
        backend,
        cv.copyWith(title: 'Updated CV'),
      );
      final restored = CvDocument.fromJson(saved.toJson());
      expect(restored.design.portfolioAppearance.menu, PortfolioMenuStyle.side);
      expect(
        restored.design.portfolioAppearance.background,
        PortfolioBackgroundStyle.circles,
      );
      expect(restored.design.templateId, 'rose');
      expect(restored.profileSnapshot!.details.fullName, 'Ada');
      expect(cv.design.portfolioAppearance.menu, PortfolioMenuStyle.bottom);
      for (final json in <Map<String, dynamic>>[
        {},
        {
          'portfolioAppearance': {'menu': 'unknown', 'background': 'unknown'},
        },
        {'portfolioAppearance': 'invalid'},
      ]) {
        final legacy = DocumentDesign.fromJson(json).portfolioAppearance;
        expect(legacy.menu, PortfolioMenuStyle.bottom);
        expect(legacy.background, PortfolioBackgroundStyle.current);
      }
      for (final menu in PortfolioMenuStyle.values) {
        for (final background in PortfolioBackgroundStyle.values) {
          final config = PortfolioAppearance(
            menu: menu,
            background: background,
          );
          final roundTrip = PortfolioAppearance.fromJson(config.toJson());
          expect(roundTrip.menu, menu);
          expect(roundTrip.background, background);
        }
      }
    },
  );

  for (final rtl in [false, true]) {
    testWidgets(
      'five bottom items fit; overflow peeks and stays reachable, rtl=$rtl',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var selected = _pages.first;
        var pages = _pages.take(5).toList();
        late StateSetter update;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Directionality(
              textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return Scaffold(
                    bottomNavigationBar: PortfolioNavigationBar(
                      pages: pages,
                      selected: selected,
                      onSelected: (page) => setState(() => selected = page),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('portfolio-fixed-navigation')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('portfolio-scroll-navigation')),
          findsNothing,
        );
        expect(tester.getSize(find.byType(NavigationBar)).width, 360);
        update(() => pages = _pages);
        await tester.pumpAndSettle();
        final viewport = tester.getRect(
          find.byKey(const ValueKey('portfolio-scroll-navigation')),
        );
        final fifth = tester.getRect(
          find.byKey(ValueKey('portfolio-page:${_pages[4].name}')),
        );
        final visibleWidth = viewport.intersect(fifth).width;
        expect(visibleWidth, greaterThan(20));
        expect(visibleWidth, lessThan(fifth.width - 20));
        expect(
          tester.widget<Scrollbar>(find.byType(Scrollbar)).thumbVisibility,
          isTrue,
        );
        // Programmatic navigation must also reveal an item beyond the first viewport.
        update(() => selected = _pages.last);
        await tester.pumpAndSettle();
        final last = find.byKey(ValueKey('portfolio-page:${_pages.last.name}'));
        expect(tester.getRect(last).intersect(viewport).width, greaterThan(60));
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(selected, _pages.last);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'side menu follows language and selects each named page, rtl=$rtl',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var selected = _pages.first;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, update) => PortfolioNavigationLayout(
                  style: PortfolioMenuStyle.side,
                  pages: _pages,
                  selected: selected,
                  isRtl: rtl,
                  onSelected: (page) => update(() => selected = page),
                  child: const SizedBox.expand(key: ValueKey('page-content')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final menu = tester.getRect(
          find.byKey(const ValueKey('portfolio-side-menu')),
        );
        final body = tester.getRect(find.byKey(const ValueKey('page-content')));
        expect(menu.width, 88);
        expect(rtl ? menu.left >= body.right : menu.right <= body.left, isTrue);
        final last = find.byKey(ValueKey('portfolio-page:${_pages.last.name}'));
        await tester.ensureVisible(last);
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(selected, _pages.last);
        expect(find.text('Project category 4'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'top hamburger expands horizontally, toggles closed and navigates',
    (tester) async {
      var selected = _pages.first;
      var expanded = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: StatefulBuilder(
            builder: (context, update) => Scaffold(
              appBar: AppBar(
                actions: [
                  PortfolioMenuToggle(
                    expanded: expanded,
                    onPressed: () => update(() => expanded = !expanded),
                  ),
                ],
              ),
              body: PortfolioNavigationLayout(
                style: PortfolioMenuStyle.top,
                pages: _pages,
                selected: selected,
                topMenuExpanded: expanded,
                onSelected: (page) => update(() {
                  selected = page;
                  expanded = false;
                }),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      final toggle = find.byKey(const ValueKey('portfolio-top-menu-toggle'));
      final items = find.byKey(const ValueKey('portfolio-top-menu-items'));
      expect(items, findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(items, findsOneWidget);
      final first = tester.getRect(
        find.byKey(ValueKey('portfolio-page:${_pages[0].name}')),
      );
      final second = tester.getRect(
        find.byKey(ValueKey('portfolio-page:${_pages[1].name}')),
      );
      expect(first.top, second.top);
      expect(second.left, greaterThan(first.left));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(items, findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey('portfolio-page:${_pages[1].name}')),
      );
      await tester.pumpAndSettle();
      expect(selected, _pages[1]);
      expect(items, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('settings saves the independent menu/background choices', (
    tester,
  ) async {
    var document = const CvDocument(
      id: 'portfolio',
      ownerId: 'owner',
      title: 'Portfolio',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => PortfolioSettingsTab(
              document: document,
              busy: false,
              shareUrl: null,
              onSave: (saved) => update(() => document = saved),
              onPublish: (_) {},
              onPassword: (_) {},
              onCopy: () {},
            ),
          ),
        ),
      ),
    );
    for (final menu in PortfolioMenuStyle.values) {
      final choice = find.byKey(ValueKey('portfolio-appearance:$menu'));
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(document.design.portfolioAppearance.menu, menu);
    }
    for (final background in PortfolioBackgroundStyle.values) {
      final choice = find.byKey(ValueKey('portfolio-appearance:$background'));
      await tester.ensureVisible(choice);
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(document.design.portfolioAppearance.background, background);
      expect(document.design.portfolioAppearance.menu, PortfolioMenuStyle.top);
    }
    expect(tester.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    test('palette buttons and hover feedback stay coordinated, dark=$dark', () {
      for (final palette in portfolioThemes) {
        final theme = portfolioUiTheme(
          dark ? AppTheme.dark() : AppTheme.light(),
          palette,
        );
        final color = theme.colorScheme.primary;
        expect(theme.hoverColor, color.withValues(alpha: .08));
        expect(
          theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
          color,
        );
        expect(
          theme.textButtonTheme.style!.overlayColor!.resolve({
            WidgetState.hovered,
          }),
          color.withValues(alpha: .10),
        );
        final l = [
          color.computeLuminance(),
          theme.colorScheme.onPrimary.computeLuminance(),
        ]..sort();
        expect((l.last + .05) / (l.first + .05), greaterThanOrEqualTo(4.5));
      }
    });

    for (final background in PortfolioBackgroundStyle.values) {
      testWidgets(
        'visitor uses saved menus and $background backdrop, dark=$dark',
        (tester) async {
          const profile = UserProfile(
            id: 'owner',
            details: ProfileDetails(fullName: 'Ada'),
            skills: [SkillEntry(id: 'dart', name: 'Dart')],
          );
          final base = CvDocument(
            id: 'portfolio',
            ownerId: 'owner',
            title: 'Portfolio',
            design: DocumentDesign(
              sections: const [
                SectionConfig(id: 'skills', kind: SectionKind.skills),
              ],
            ),
          );
          for (final menu in PortfolioMenuStyle.values) {
            final document = base.copyWith(
              design: base.design.copyWith(
                portfolioAppearance: PortfolioAppearance(
                  menu: menu,
                  background: background,
                ),
              ),
            );
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  theme: dark ? AppTheme.dark() : AppTheme.light(),
                  home: PublicPortfolioView(
                    document: document,
                    profile: profile,
                    resolved: ResolvedDocument.resolve(
                      document: document,
                      profile: profile,
                      defaultTitle: defaultTitleResolver('en'),
                    ),
                    onOpen: (_) {},
                    onDownload: () {},
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(
              find.byType(NavigationBar),
              menu == PortfolioMenuStyle.bottom ? findsOneWidget : findsNothing,
            );
            expect(
              find.byKey(const ValueKey('portfolio-side-menu')),
              menu == PortfolioMenuStyle.side ? findsOneWidget : findsNothing,
            );
            expect(
              find.byKey(const ValueKey('portfolio-top-menu-toggle')),
              menu != PortfolioMenuStyle.bottom ? findsOneWidget : findsNothing,
            );
            expect(
              find.byKey(ValueKey('portfolio-pattern:${background.name}')),
              background == PortfolioBackgroundStyle.current
                  ? findsNothing
                  : findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
