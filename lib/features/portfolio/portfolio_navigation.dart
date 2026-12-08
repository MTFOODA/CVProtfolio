import 'package:flutter/material.dart';

import '../../core/design/app_icons.dart';
import '../../core/domain/enums.dart';
import '../../core/domain/profile_models.dart';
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

/// Keep named pages readable and reachable on narrow phones.
class PortfolioNavigationBar extends StatelessWidget {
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final minimum = pages.any((page) => page.sectionId != null)
          ? 136.0
          : 72.0;
      final width = (pages.length * minimum).clamp(
        constraints.maxWidth,
        double.infinity,
      );
      return Material(
        color: backgroundColor ?? Theme.of(context).colorScheme.surface,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: width,
            child: NavigationBar(
              height: 88,
              backgroundColor: backgroundColor,
              surfaceTintColor: Colors.transparent,
              indicatorColor: indicatorColor,
              selectedIndex: pages.indexOf(selected),
              onDestinationSelected: (index) => onSelected(pages[index]),
              destinations: [
                for (final page in pages)
                  NavigationDestination(
                    key: ValueKey('portfolio-page:${page.name}'),
                    icon: Icon(page.icon),
                    label: page.label(context),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
