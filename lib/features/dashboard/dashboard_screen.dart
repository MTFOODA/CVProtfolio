import 'dashboard_art.dart';
import '../about/about_app_screen.dart';
import '../../core/design/app_icons.dart';

import 'package:cv_portfolio_maker/core/l10n/ui_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cv_portfolio_maker/app/providers.dart';
import 'package:cv_portfolio_maker/app/session.dart';
import 'package:cv_portfolio_maker/app/statistics.dart';
import 'package:cv_portfolio_maker/core/domain/document_entity.dart';
import 'package:cv_portfolio_maker/core/domain/enums.dart';
import 'package:cv_portfolio_maker/core/domain/profile_models.dart';
import 'package:cv_portfolio_maker/core/l10n/app_strings.dart';
import 'package:cv_portfolio_maker/core/theme/app_tokens.dart';
import 'package:cv_portfolio_maker/core/widgets/app_motion.dart';
import 'package:cv_portfolio_maker/core/widgets/app_navigation_shell.dart';
import 'package:cv_portfolio_maker/core/widgets/app_surfaces.dart';
import 'package:cv_portfolio_maker/core/branding/app_branding.dart';
import 'package:cv_portfolio_maker/core/utils/utils.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_builder_wizard_screen.dart';
import 'package:cv_portfolio_maker/features/cv_builder/cv_import_flow.dart';

import 'package:cv_portfolio_maker/features/settings/settings_screen.dart';

import '../job_match/job_match_screen.dart';

/// Landing surface for authenticated users.
///
/// A fixed bottom navigation switches between Home, Build CV, Portfolio and
/// Settings while each tab keeps its own state.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({
    super.key,
    this.settingsRoute = false,
    this.jobMatchRoute = false,
  });
  final bool settingsRoute;
  final bool jobMatchRoute;

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  Widget build(BuildContext context) {
    final tab = widget.settingsRoute
        ? 3
        : widget.jobMatchRoute
        ? 4
        : ref.watch(dashboardTabProvider);
    return AppNavigationShell(
      railFooter: const _LibraryLinks(),
      body: AppContentTransition(
        identity: tab,
        child: IndexedStack(
          index: tab,
          children: [
            const _DashboardHome(),
            CvBuilderWizardScreen(active: tab == 1),
            const SizedBox.shrink(),
            tab == 3 ? const SettingsScreen() : const SizedBox.shrink(),
            JobMatchScreen(active: tab == 4),
          ],
        ),
      ),
      selectedIndex: tab,
      onSelected: (value) {
        if (value == 2) {
          context.push('/portfolio');
        } else if (value == 3) {
          context.go('/settings');
        } else {
          ref.read(dashboardTabProvider.notifier).select(value);
          if (widget.settingsRoute || widget.jobMatchRoute) context.go('/');
          final userId = ref.read(sessionProvider2).value?.id;
          if (value == 0 && userId != null) {
            ref.invalidate(sharesProvider(userId));
            ref.invalidate(downloadCountProvider(userId));
          }
        }
      },
      destinations: [
        NavigationDestination(
          icon: const Icon(AppIcons.home),
          selectedIcon: const Icon(AppIcons.home),
          label: context.tr('home'),
        ),
        NavigationDestination(
          icon: const Icon(AppIcons.document),
          selectedIcon: const Icon(AppIcons.document),
          label: context.tr('buildCv'),
        ),
        NavigationDestination(
          icon: const Icon(AppIcons.portfolio),
          selectedIcon: const Icon(AppIcons.portfolio),
          label: context.tr('portfolio'),
        ),
        NavigationDestination(
          icon: const Icon(AppIcons.settings),
          selectedIcon: const Icon(AppIcons.settings),
          label: context.tr('settings'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.auto_awesome),
          label: context.ui('Career AI'),
        ),
      ],
    );
  }
}

class _LibraryLinks extends StatelessWidget {
  const _LibraryLinks();

  @override
  Widget build(BuildContext context) {
    final links = [
      (Icons.dashboard_customize_outlined, 'templates', '/templates'),
      (AppIcons.person, 'profile', '/profile'),
      (
        AppIcons.certificate,
        'certificates',
        '/settings/credentials/certificates',
      ),
      (AppIcons.courses, 'courses', '/settings/credentials/courses'),
      (AppIcons.infoOutline, 'aboutApp', '/about'),
    ];
    return SizedBox(
      width: AppBreakpoints.railWidth - 24,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 32),
          for (final (icon, label, path) in links)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              minVerticalPadding: 6,
              leading: Icon(icon, size: 21),
              title: Text(
                context.tr(label),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              onTap: () => context.push(path),
            ),
        ],
      ),
    );
  }
}

/// The scrollable Home tab: greeting, statistics, CVs and profile completion.
class _DashboardHome extends ConsumerStatefulWidget {
  const _DashboardHome();

  @override
  ConsumerState<_DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends ConsumerState<_DashboardHome> {
  bool _importing = false;
  final _search = TextEditingController();
  String _query = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final userId = ref.read(sessionProvider2).value?.id;
    if (userId != null) {
      ref.invalidate(documentsProvider(userId));
      ref.invalidate(profileProvider(userId));
      ref.invalidate(sharesProvider(userId));
      ref.invalidate(downloadCountProvider(userId));
      ref.invalidate(importDraftProvider(userId));
      await ref.read(downloadCountProvider(userId).future);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider2).value;
    final userId = user?.id;

    if (userId == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final documentsAsync = ref.watch(documentsProvider(userId));
    final profileAsync = ref.watch(profileProvider(userId));
    final sharesAsync = ref.watch(sharesProvider(userId));
    final downloads = ref.watch(downloadCountProvider(userId)).value ?? 0;
    final importDraft = ref.watch(importDraftProvider(userId)).value;

    final documents = documentsAsync.value ?? const <CvDocument>[];
    final cvs = documents.where((d) => d.type == DocumentType.cv).toList();
    final portfolioViews = portfolioViewTotal(
      userId,
      documents,
      sharesAsync.value ?? const <DocumentShare>[],
    );

    final filtered = cvs
        .where(
          (doc) =>
              doc.title.toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList();
    final completion = profileAsync.value == null
        ? 0
        : profileCompletion(profileAsync.value!);
    final stats = [
      _StatCard(
        icon: AppIcons.document,
        label: context.tr('cvCreated'),
        value: '${cvs.length}',
      ),
      _StatCard(
        key: const ValueKey('portfolio-views-stat'),
        icon: AppIcons.preview,
        label: context.tr('portfolioViews'),
        value: '$portfolioViews',
      ),
      _StatCard(
        key: const ValueKey('downloads-stat'),
        icon: AppIcons.download,
        label: context.tr('downloads'),
        value: '$downloads',
      ),
      _StatCard(
        icon: AppIcons.person,
        label: context.tr('profileCompletion'),
        value: '$completion%',
        progress: completion / 100,
        onTap: () => context.push('/profile'),
      ),
    ];
    return RefreshIndicator(
      onRefresh: _refresh,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: LayoutBuilder(
              builder: (context, size) {
                final wide = size.maxWidth >= 820;
                final columns = size.maxWidth >= 760 ? 2 : 1;
                final statColumns = wide ? 4 : 2;
                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppSpacing.pagePadding(context),
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DashboardHeader(
                          name:
                              profileAsync.value?.details.fullName ??
                              user?.displayName,
                          avatarUrl: profileAsync.value?.details.avatarUrl,
                          onSettings: () => context.go('/settings'),
                          onProfile: () => context.push('/profile'),
                          onBuild: () => _createCv(userId),
                          onImport: () => _importCv(userId),
                          onResumeImport: importDraft == null
                              ? null
                              : () => _resumeImport(userId),
                          onPortfolio: () => context.push('/portfolio'),
                        ),
                        const SizedBox(height: 16),
                        for (var start = 0; start < 4; start += statColumns)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (
                                    var i = start;
                                    i < start + statColumns;
                                    i++
                                  ) ...[
                                    if (i > start) const SizedBox(width: 12),
                                    Expanded(
                                      child: AppReveal(
                                        index: i + 1,
                                        child: stats[i],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr('myCvs'),
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                        ),
                        if (wide && cvs.isNotEmpty)
                          SizedBox(width: 240, child: _searchBox()),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () => _createCv(userId),
                          icon: const Icon(AppIcons.add, size: 18),
                          label: Text(context.tr('add')),
                        ),
                      ],
                    ),
                    if (!wide && cvs.isNotEmpty) _searchBox(),
                    const SizedBox(height: 12),
                    if (documentsAsync.isLoading && documents.isEmpty)
                      const AppSkeleton()
                    else if (documentsAsync.hasError)
                      Card(
                        child: ListTile(
                          leading: const Icon(AppIcons.errorOutline),
                          title: Text(context.tr('errorGeneric')),
                          trailing: TextButton(
                            onPressed: () =>
                                ref.invalidate(documentsProvider(userId)),
                            child: Text(context.tr('retry')),
                          ),
                        ),
                      )
                    else if (cvs.isEmpty)
                      _EmptyCard(
                        icon: AppIcons.projects,
                        title: context.tr('noCvs'),
                        body: context.tr('noCvsBody'),
                        actionLabel: context.tr('createCv'),
                        onAction: () => _createCv(userId),
                      )
                    else if (filtered.isEmpty)
                      Center(child: Text(context.tr('noMatchingCvs')))
                    else
                      for (
                        var start = 0;
                        start < filtered.length;
                        start += columns
                      )
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = start; i < start + columns; i++) ...[
                              if (i > start) const SizedBox(width: 16),
                              Expanded(
                                child: i >= filtered.length
                                    ? const SizedBox.shrink()
                                    : _tile(filtered[i], i),
                              ),
                            ],
                          ],
                        ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(CvDocument doc, int index) => AppReveal(
    key: ValueKey(doc.id),
    index: index,
    child: _CvTile(
      document: doc,
      reverse: index.isOdd,
      onPreview: () => _preview(doc),
      onEdit: () => _edit(doc),
      onDuplicate: () => _duplicate(doc.ownerId, doc),
      onDelete: () => _delete(doc.ownerId, doc),
    ),
  );

  Widget _searchBox() => TextField(
    key: const ValueKey('cv-title-search'),
    controller: _search,
    onChanged: (value) => setState(() => _query = value),
    decoration: InputDecoration(
      hintText: context.tr('search'),
      prefixIcon: const Icon(AppIcons.search, size: 20),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      suffixIcon: _query.isEmpty
          ? null
          : IconButton(
              tooltip: MaterialLocalizations.of(context).clearButtonTooltip,
              icon: const Icon(AppIcons.close),
              onPressed: () {
                _search.clear();
                setState(() => _query = '');
              },
            ),
    ),
  );

  Future<void> _importCv(String userId) async {
    if (_importing) return;
    _importing = true;
    try {
      await runCvImport(context, ref, userId);
    } finally {
      _importing = false;
    }
    if (mounted) ref.invalidate(documentsProvider(userId));
  }

  Future<void> _createCv(String userId) async {
    await context.push('/wizard');
    if (mounted) ref.invalidate(documentsProvider(userId));
  }

  Future<void> _resumeImport(String userId) async {
    await context.push('/wizard/import');
    if (mounted) {
      ref.invalidate(importDraftProvider(userId));
      ref.invalidate(documentsProvider(userId));
    }
  }

  void _preview(CvDocument document) => context.push('/doc/${document.id}');

  void _edit(CvDocument document) => context.push('/wizard/${document.id}');

  Future<void> _duplicate(String userId, CvDocument source) async {
    final now = DateTime.now().toIso8601String();
    final copy = source.copyWith(
      id: newId(),
      ownerId: userId,
      title: '${source.title} (copy)',
      published: false,
      shareMode: ShareMode.privateDraft,
      publicSlug: () => null,
      accessPasswordHash: () => null,
      version: 1,
      createdAtIso: () => now,
      updatedAtIso: () => now,
    );
    try {
      await ref.read(backendProvider).saveDocument(copy);
      ref.invalidate(documentsProvider(userId));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('saved'))));
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('errorGeneric'))));
      }
    }
  }

  Future<void> _delete(String userId, CvDocument document) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('deleteCv')),
        content: Text(context.tr('deleteDocumentWarning')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.tr('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.tr('confirm')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(backendProvider).deleteDocument(document.id, userId);
      ref.invalidate(documentsProvider(userId));
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.tr('errorGeneric'))));
      }
    }
  }
}

/// Greeting header with avatar, notification and settings affordances.
class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.name,
    required this.avatarUrl,
    required this.onSettings,
    required this.onProfile,
    required this.onBuild,
    required this.onImport,
    this.onResumeImport,
    required this.onPortfolio,
  });

  final String? name;
  final String? avatarUrl;
  final VoidCallback onSettings;
  final VoidCallback onProfile;
  final VoidCallback onBuild;
  final VoidCallback onImport;
  final VoidCallback? onResumeImport;
  final VoidCallback onPortfolio;

  @override
  Widget build(BuildContext context) {
    final avatar = avatarUrl?.trim() ?? '';
    final parts = (name ?? '').trim().split(RegExp(r'\s+'));
    final first = parts.isEmpty ? '' : parts.first;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final desktop = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    final actions = Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        FilledButton.icon(
          onPressed: onBuild,
          icon: const Icon(AppIcons.add, size: 19),
          label: Text(context.tr('buildCv')),
        ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surface.withValues(alpha: .78),
            side: BorderSide.none,
          ),
          onPressed: onImport,
          icon: const Icon(Icons.file_upload_outlined, size: 19),
          label: Text(context.tr('importCv')),
        ),
        if (onResumeImport != null)
          FilledButton.tonalIcon(
            key: const ValueKey('resume-import-draft'),
            onPressed: onResumeImport,
            icon: const Icon(Icons.edit_note_outlined, size: 20),
            label: Text(context.tr('resumeImportedCv')),
          ),
      ],
    );
    final quick = [
      (AppIcons.portfolio, context.tr('portfolio'), onPortfolio),
      (
        Icons.dashboard_customize_outlined,
        context.tr('templates'),
        () => context.push('/templates'),
      ),
      (
        AppIcons.autoAwesome,
        context.ui('Career AI'),
        () => context.push('/job-match'),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            AppInteractive(
              child: InkWell(
                onTap: onProfile,
                borderRadius: BorderRadius.circular(28),
                child: Tooltip(
                  message: context.tr('profileDetails'),
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    backgroundImage: avatar.isNotEmpty
                        ? NetworkImage(avatar)
                        : null,
                    child: avatar.isEmpty
                        ? Text(
                            first.isEmpty
                                ? '?'
                                : first.characters.first.toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          )
                        : null,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('welcomeBack'),
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    first.isEmpty ? context.tr('dashboard') : first,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            if (desktop) const _Preferences(),
            const AppInfoButton(buttonKey: ValueKey('home-app-about')),
            IconButton(
              key: const ValueKey('home-settings'),
              tooltip: context.tr('settings'),
              icon: const Icon(AppIcons.settings),
              onPressed: onSettings,
            ),
          ],
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 780;
            final heroWidth = wide
                ? (bounds.maxWidth - 18) * .7 - 56
                : bounds.maxWidth - 36;
            final large = heroWidth >= 460;
            final copy = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: AppGradients.signature,
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox.square(dimension: 10),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        kAppDisplayName,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  context.tr('careerChapter'),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: large ? 34 : 24,
                    height: 1.24,
                  ),
                ),
              ],
            );
            final art = Hero(
              tag: 'app-brand-mark',
              child: DashboardEmblem(
                size: large
                    ? (heroWidth * .30).clamp(140.0, 225.0)
                    : heroWidth * .30,
              ),
            );
            final hero = AppHeroSurface(
              padding: EdgeInsets.all(wide ? 28 : 18),
              child: large
                  ? Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              copy,
                              const SizedBox(height: 24),
                              actions,
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        art,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: copy),
                            const SizedBox(width: 10),
                            art,
                          ],
                        ),
                        const SizedBox(height: 16),
                        actions,
                      ],
                    ),
            );
            final shortcuts = AppGlassCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Text(
                    context.tr('quickActions'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final (icon, label, callback) in quick)
                    AppInteractive(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        minVerticalPadding: 6,
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            icon,
                            size: 19,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                        title: Text(label, style: theme.textTheme.titleSmall),
                        trailing: const Icon(AppIcons.next, size: 18),
                        onTap: callback,
                      ),
                    ),
                ],
              ),
            );
            if (!wide) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [hero, const SizedBox(height: 14), shortcuts],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 7, child: hero),
                  const SizedBox(width: 18),
                  Expanded(flex: 3, child: shortcuts),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Preferences extends ConsumerWidget {
  const _Preferences();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> save(Future<void> Function() update) async {
      try {
        await update();
      } catch (_) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(context.tr('errorGeneric'))));
        }
      }
    }

    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: context.tr('language'),
          icon: const Icon(AppIcons.web),
          onPressed: () => save(
            () => ref
                .read(localeProvider.notifier)
                .setLocale(context.languageCode == 'ar' ? 'en' : 'ar'),
          ),
        ),
        IconButton(
          tooltip: context.tr('theme'),
          icon: Icon(
            dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          ),
          onPressed: () => save(
            () => ref
                .read(themeModeProvider.notifier)
                .setMode(dark ? 'light' : 'dark'),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.progress,
    this.onTap,
  });
  final IconData icon;
  final String label;
  final String value;
  final double? progress;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final card = Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Icon(icon, size: 20, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: AppMotion.reduced(context)
                          ? Duration.zero
                          : AppMotion.standard,
                      child: Align(
                        key: ValueKey(value),
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          value,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(label, style: theme.textTheme.bodyMedium),
              if (progress != null) ...[
                const SizedBox(height: 6),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: AppMotion.reduced(context)
                      ? Duration.zero
                      : AppMotion.lighting,
                  curve: AppMotion.curve,
                  builder: (_, v, _) =>
                      LinearProgressIndicator(value: v, minHeight: 5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return onTap == null ? card : AppInteractive(child: card);
  }
}

class _CvTile extends StatefulWidget {
  final bool reverse;
  const _CvTile({
    required this.reverse,
    required this.document,
    required this.onPreview,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  final CvDocument document;
  final VoidCallback onPreview;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  State<_CvTile> createState() => _CvTileState();
}

class _CvTileState extends State<_CvTile> {
  bool _hovered = false;
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final updated = prettyDate(
      document.updatedAtIso,
      languageCode: context.languageCode,
    );
    final theme = Theme.of(context);
    final active = _hovered || _focused;
    final duration = AppMotion.reduced(context)
        ? Duration.zero
        : AppMotion.standard;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (v) => setState(() => _focused = v),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.curve,
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(9),
          transform: Matrix4.translationValues(
            0,
            active && !AppMotion.reduced(context) ? -4 : 0,
            0,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            border: Border.all(
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
            ),
            boxShadow: active ? AppShadows.surface(theme.brightness) : const [],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: widget.onPreview,
                  child: Semantics(
                    label: document.title,
                    child: CvCover(
                      document: document,
                      active: active,
                      reverse: widget.reverse,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            document.title,
                            style: theme.textTheme.titleMedium,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (updated.isNotEmpty)
                            UiText(
                              '${context.tr("lastUpdated")}: $updated',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('previewCv'),
                      icon: const Icon(AppIcons.preview, size: 20),
                      onPressed: widget.onPreview,
                    ),
                    IconButton(
                      tooltip: context.tr('editCv'),
                      icon: const Icon(AppIcons.edit, size: 20),
                      onPressed: widget.onEdit,
                    ),
                    PopupMenuButton<String>(
                      tooltip: context.tr('moreActions'),
                      onSelected: (value) {
                        switch (value) {
                          case 'duplicate':
                            widget.onDuplicate();
                          case 'delete':
                            widget.onDelete();
                          case 'preview':
                            widget.onPreview();
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'preview',
                          child: Text(context.tr('previewCv')),
                        ),
                        PopupMenuItem(
                          value: 'duplicate',
                          child: Text(context.tr('duplicateCv')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            context.tr('deleteCv'),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A card for empty/error states with an optional action.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Icon(icon, size: 44, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: AppSpacing.sm),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            Text(
              body,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}
