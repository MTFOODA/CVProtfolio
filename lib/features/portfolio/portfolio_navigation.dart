import 'package:flutter/material.dart';

import '../../core/design/app_icons.dart';
import '../../core/branding/app_branding.dart';
import '../../core/domain/enums.dart';
import '../../core/domain/profile_models.dart';
import '../../core/domain/portfolio_appearance.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/render/resolved_document.dart';

enum PortfolioPageKind { about, experience, projects, skills, credentials }

/// Stable navigation identity, including independently named project sections.
class PortfolioPage {
  const PortfolioPage._(this.kind, {this.sectionId, this.title});
  const PortfolioPage.projectSection(String id, String title)
    : this._(PortfolioPageKind.projects, sectionId: id, title: title);
  static const about = PortfolioPage._(PortfolioPageKind.about);
  static const experience = PortfolioPage._(PortfolioPageKind.experience);
  static const projects = PortfolioPage._(PortfolioPageKind.projects);
  static const skills = PortfolioPage._(PortfolioPageKind.skills);
  static const credentials = PortfolioPage._(PortfolioPageKind.credentials);
  static const values = [about, experience, projects, skills, credentials];
  final PortfolioPageKind kind;
  final String? sectionId, title;
  String get name => sectionId == null ? kind.name : '${kind.name}:$sectionId';

  @override
  bool operator ==(Object other) =>
      other is PortfolioPage &&
      kind == other.kind &&
      sectionId == other.sectionId;
  @override
  int get hashCode => Object.hash(kind, sectionId);

  String label(BuildContext context) =>
      title ??
      switch (kind) {
        PortfolioPageKind.about => context.ui('About'),
        PortfolioPageKind.experience => context.tr('portfolioExperience'),
        PortfolioPageKind.projects => context.ui('Projects'),
        PortfolioPageKind.skills => context.ui('Skills'),
        PortfolioPageKind.credentials => context.tr('portfolioCredentials'),
      };
  IconData get icon => switch (kind) {
    PortfolioPageKind.about => AppIcons.person,
    PortfolioPageKind.experience => AppIcons.portfolio,
    PortfolioPageKind.projects => AppIcons.code,
    PortfolioPageKind.skills => AppIcons.skills,
    PortfolioPageKind.credentials => AppIcons.certificate,
  };
}

/// Both owner and visitor navigation use the same resolved, authorized content.
class PortfolioContent {
  PortfolioContent(this.resolved, this.profile);
  final ResolvedDocument resolved;
  final UserProfile profile;

  PortfolioPage pageFor(ResolvedSection section) {
    if (section.config.customSectionId != null) {
      final category = profile.customSections
          .where((item) => item.id == section.config.customSectionId)
          .firstOrNull
          ?.category;
      if (section.config.kind == SectionKind.projects) {
        return PortfolioPage.projectSection(
          section.config.customSectionId!,
          section.title,
        );
      }
      return switch (category) {
        CustomSectionCategory.experience => PortfolioPage.experience,
        CustomSectionCategory.projects => PortfolioPage.projectSection(
          section.config.customSectionId!,
          section.title,
        ),
        CustomSectionCategory.certificates ||
        CustomSectionCategory.courses => PortfolioPage.credentials,
        _ => PortfolioPage.about,
      };
    }
    return switch (section.config.kind) {
      SectionKind.experience => PortfolioPage.experience,
      SectionKind.projects => PortfolioPage.projects,
      SectionKind.skills => PortfolioPage.skills,
      SectionKind.certificates ||
      SectionKind.courses => PortfolioPage.credentials,
      _ => PortfolioPage.about,
    };
  }

  List<ResolvedSection> sections(PortfolioPage page) => resolved.sections
      .where(
        (section) =>
            !section.isPageBreak &&
            !section.isEmpty &&
            pageFor(section) == page,
      )
      .toList();

  List<PortfolioPage> get pages => [
    PortfolioPage.about,
    for (final page in PortfolioPage.values.skip(1)) ...[
      if (sections(page).isNotEmpty) page,
      if (page == PortfolioPage.projects)
        ...resolved.sections
            .where((s) => !s.isEmpty && !s.isPageBreak)
            .map(pageFor)
            .where((p) => p.sectionId != null)
            .toSet(),
    ],
  ];

  PortfolioPage? get firstProjectPage =>
      pages.where((p) => p.kind == PortfolioPageKind.projects).firstOrNull;
}

/// Five destinations fit without scrolling; a partial fifth item reveals overflow.
class PortfolioNavigationBar extends StatefulWidget {
  const PortfolioNavigationBar({
    super.key,
    required this.pages,
    required this.selected,
    required this.onSelected,
    this.backgroundColor,
    this.indicatorColor,
  });
  final List<PortfolioPage> pages;
  final PortfolioPage selected;
  final ValueChanged<PortfolioPage> onSelected;
  final Color? backgroundColor, indicatorColor;

  @override
  State<PortfolioNavigationBar> createState() => _PortfolioNavigationBarState();
}

class _PortfolioNavigationBarState extends State<PortfolioNavigationBar> {
  final _scroll = ScrollController();
  final _items = <PortfolioPage, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(PortfolioNavigationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _items.removeWhere((page, _) => !widget.pages.contains(page));
    if (oldWidget.selected != widget.selected ||
        oldWidget.pages.length != widget.pages.length ||
        oldWidget.pages.indexOf(widget.selected) !=
            widget.pages.indexOf(widget.selected)) {
      _revealSelected();
    }
  }

  void _revealSelected() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final target = _items[widget.selected]?.currentContext;
    if (!mounted || target == null || widget.pages.length <= 5) return;
    Scrollable.ensureVisible(
      target,
      alignment: .5,
      duration: AppMotion.reduced(context) ? Duration.zero : AppMotion.quick,
    );
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
    color: widget.backgroundColor ?? Theme.of(context).colorScheme.surface,
    child: SafeArea(
      top: false,
      child: Align(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final height =
                  88.0 +
                  (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(
                    0,
                    24,
                  );
              final scrolling = widget.pages.length > 5;
              final bar = SizedBox(
                key: scrolling
                    ? null
                    : const ValueKey('portfolio-fixed-navigation'),
                width: scrolling
                    ? constraints.maxWidth / 4.5 * widget.pages.length
                    : constraints.maxWidth,
                height: height,
                child: NavigationBar(
                  height: height,
                  backgroundColor: widget.backgroundColor,
                  surfaceTintColor: Colors.transparent,
                  indicatorColor:
                      widget.indicatorColor ??
                      Theme.of(context).colorScheme.primaryContainer,
                  selectedIndex: widget.pages.indexOf(widget.selected),
                  onDestinationSelected: (index) =>
                      widget.onSelected(widget.pages[index]),
                  destinations: [
                    for (final page in widget.pages)
                      KeyedSubtree(
                        key: _items.putIfAbsent(page, GlobalKey.new),
                        child: NavigationDestination(
                          key: ValueKey('portfolio-page:${page.name}'),
                          icon: Icon(page.icon),
                          label: page.label(context),
                          tooltip: page.label(context),
                        ),
                      ),
                  ],
                ),
              );
              if (!scrolling) return bar;
              return Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                thickness: 3,
                scrollbarOrientation: ScrollbarOrientation.bottom,
                child: SingleChildScrollView(
                  key: const ValueKey('portfolio-scroll-navigation'),
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  child: bar,
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
}

/// Shared owner/visitor menu presentation. Side menus follow reading direction.
class PortfolioNavigationLayout extends StatelessWidget {
  const PortfolioNavigationLayout({
    super.key,
    required this.style,
    required this.pages,
    required this.selected,
    required this.onSelected,
    required this.child,
    this.isRtl = false,
    this.topMenuExpanded = false,
    this.sideMenuCollapsed = false,
  });
  final PortfolioMenuStyle style;
  final List<PortfolioPage> pages;
  final PortfolioPage selected;
  final ValueChanged<PortfolioPage> onSelected;
  final Widget child;
  final bool isRtl;

  final bool topMenuExpanded;
  final bool sideMenuCollapsed;

  @override
  Widget build(BuildContext context) {
    if (pages.length <= 1 || style == PortfolioMenuStyle.bottom) {
      return child;
    }
    if (style == PortfolioMenuStyle.side) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;
          return Row(
            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Material(
                key: const ValueKey('portfolio-side-menu'),
                color: Theme.of(context).colorScheme.surface
                    .withValues(alpha: .94),
                child: SizedBox(
                  width: sideMenuCollapsed ? 64 : (compact ? 88 : 184),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 4,
                    ),
                    children: [
                      for (final page in pages)
                        SizedBox(
                          height: sideMenuCollapsed ? 60 : (compact ? 88 : 64),
                          child: _PortfolioMenuItem(
                            page: page,
                            selected: page == selected,
                            horizontal: !compact,
                            iconsOnly: sideMenuCollapsed,
                            onTap: () => onSelected(page),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(child: child),
            ],
          );
        },
      );
    }
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .94),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSize(
                duration: AppMotion.reduced(context)
                    ? Duration.zero
                    : AppMotion.quick,
                alignment: Alignment.topCenter,
                child: !topMenuExpanded
                    ? const SizedBox.shrink()
                    : ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: MediaQuery.sizeOf(context).height * .4,
                        ),
                        child: SingleChildScrollView(
                          child: Padding(
                            key: const ValueKey('portfolio-top-menu-items'),
                            padding: const EdgeInsets.all(8),
                            child: Wrap(
                              textDirection: isRtl
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final page in pages)
                                  SizedBox(
                                    width: 164,
                                    height: 52,
                                    child: _PortfolioMenuItem(
                                      page: page,
                                      selected: page == selected,
                                      horizontal: true,
                                      onTap: () {
                                        onSelected(page);
                                      },
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}

/// Aligns the toolbar with the portfolio's own reading direction.
class PortfolioHeaderBar extends StatelessWidget
    implements PreferredSizeWidget {
  const PortfolioHeaderBar({super.key, required this.bar, required this.isRtl});
  final AppBar bar;
  final bool isRtl;

  @override
  Size get preferredSize => bar.preferredSize;

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
    child: bar,
  );
}

/// The sidebar's toggle and product mark share the leading toolbar area.
class PortfolioSideHeader extends StatelessWidget {
  const PortfolioSideHeader({
    super.key,
    required this.expanded,
    required this.onPressed,
  });
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('portfolio-side-header'),
    padding: const EdgeInsetsDirectional.only(start: 8),
    child: Row(
      children: [
        PortfolioMenuToggle(
          expanded: expanded,
          onPressed: onPressed,
          sideMenu: true,
        ),
        const SizedBox(width: 4),
        Image.asset(
          kAppLogoAsset,
          key: const ValueKey('portfolio-header-logo'),
          width: 28,
          height: 28,
          semanticLabel: kAppDisplayName,
        ),
      ],
    ),
  );
}

/// Side menus use the branded leading header; top menus use an app bar action.
class PortfolioMenuToggle extends StatelessWidget {
  const PortfolioMenuToggle({
    super.key,
    required this.expanded,
    required this.onPressed,
    this.sideMenu = false,
  });
  final bool expanded;
  final VoidCallback onPressed;
  final bool sideMenu;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('portfolio-top-menu-toggle'),
    tooltip: context.ui(
      sideMenu
          ? (expanded ? 'Collapse menu' : 'Expand menu')
          : (expanded ? 'Close menu' : 'Open menu'),
    ),
    isSelected: expanded,
    onPressed: onPressed,
    icon: const Icon(Icons.menu),
  );
}

class _PortfolioMenuItem extends StatelessWidget {
  const _PortfolioMenuItem({
    required this.page,
    required this.selected,
    required this.onTap,
    this.horizontal = false,
    this.iconsOnly = false,
  });
  final PortfolioPage page;
  final bool selected, horizontal, iconsOnly;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = page.label(context);
    final icon = Icon(
      page.icon,
      size: 24,
      color: selected ? colors.primary : colors.onSurfaceVariant,
    );
    final text = Text(
      label,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: horizontal ? TextAlign.start : TextAlign.center,
      style: TextStyle(
        fontSize: 11,
        height: 1.3,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? colors.primary : colors.onSurfaceVariant,
      ),
    );
    return Semantics(
      label: iconsOnly ? label : null,
      selected: selected,
      button: true,
      child: Tooltip(
        message: label,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
          child: InkWell(
            key: ValueKey('portfolio-page:${page.name}'),
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary.withValues(alpha: .12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
              child: iconsOnly
                  ? Center(child: icon)
                  : horizontal
                  ? Row(
                      children: [
                        icon,
                        const SizedBox(width: 8),
                        Expanded(child: text),
                      ],
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        icon,
                        const SizedBox(height: 4),
                        Flexible(child: text),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
