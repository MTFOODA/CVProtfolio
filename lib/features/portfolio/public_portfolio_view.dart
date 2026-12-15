import '../about/about_app_screen.dart';

import 'package:flutter/material.dart';

import '../../core/design/portfolio_themes.dart';
import '../../core/widgets/app_motion.dart';
import '../../core/domain/document_entity.dart';
import '../../core/domain/profile_models.dart';
import '../../core/domain/portfolio_appearance.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/render/resolved_document.dart';
import '../../core/render/section_titles.dart';
import 'portfolio_tabs.dart';
import 'portfolio_theme.dart';
import 'portfolio_navigation.dart';

/// Receives content only after the existing server share/password gate succeeds.
/// There are no owner actions or settings widgets on the visitor surface.
class PublicPortfolioView extends StatefulWidget {
  const PublicPortfolioView({
    super.key,
    required this.document,
    required this.profile,
    required this.resolved,
    required this.onOpen,
    required this.onDownload,
    this.downloading = false,
  });
  final CvDocument document;
  final UserProfile profile;
  final ResolvedDocument resolved;
  final ValueChanged<Uri> onOpen;
  final VoidCallback onDownload;
  final bool downloading;
  @override
  State<PublicPortfolioView> createState() => _PublicPortfolioViewState();
}

class _PublicPortfolioViewState extends State<PublicPortfolioView> {
  PortfolioPage _page = PortfolioPage.about;
  bool _topMenuExpanded = false;
  bool _sideMenuCollapsed = false;

  void _selectPage(PortfolioPage page) => setState(() {
    _page = page;
    _topMenuExpanded = false;
  });
  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    final resolved = ResolvedDocument.resolve(
      document: document,
      profile: widget.profile,
      defaultTitle: defaultTitleResolver(context.languageCode),
    );
    final content = PortfolioContent(resolved, widget.profile);
    final pages = content.pages;
    final sideMenu =
        pages.length > 1 &&
        document.design.portfolioAppearance.menu == PortfolioMenuStyle.side;
    final isRtl =
        document.isRtl || Directionality.of(context) == TextDirection.rtl;
    if (!pages.contains(_page)) _page = PortfolioPage.about;
    return Theme(
      data: portfolioUiTheme(
        Theme.of(context),
        portfolioThemeById(document.design.templateId),
      ),
      child: Scaffold(
        appBar: PortfolioHeaderBar(
          isRtl: isRtl,
          bar: AppBar(
            toolbarHeight: 56,
            leadingWidth: sideMenu
                ? (MediaQuery.sizeOf(context).width >= 700 &&
                          !_sideMenuCollapsed
                      ? 184
                      : 88)
                : null,
            leading: sideMenu
                ? PortfolioSideHeader(
                    expanded: !_sideMenuCollapsed,
                    onPressed: () => setState(
                      () => _sideMenuCollapsed = !_sideMenuCollapsed,
                    ),
                  )
                : null,
            title: Text(
              widget.profile.details.fullName?.trim().isNotEmpty == true
                  ? widget.profile.details.fullName!.trim()
                  : context.ui('My Portfolio'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              AppInfoButton(
                buttonKey: const ValueKey('portfolio-app-about'),
                portfolioThemeId: portfolioThemeById(document.design.templateId)
                    .id,
              ),
              if (pages.length > 1 &&
                  document.design.portfolioAppearance.menu ==
                      PortfolioMenuStyle.top)
                PortfolioMenuToggle(
                  expanded: _topMenuExpanded,
                  onPressed: () =>
                      setState(() => _topMenuExpanded = !_topMenuExpanded),
                ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: PortfolioBackdrop(
            palette: portfolioThemeById(document.design.templateId),
            style: document.design.portfolioAppearance.background,
            child: PortfolioNavigationLayout(
              style: document.design.portfolioAppearance.menu,
              pages: pages,
              selected: _page,
              topMenuExpanded: _topMenuExpanded,
              sideMenuCollapsed: _sideMenuCollapsed,
              onSelected: _selectPage,
              isRtl:
                  document.isRtl ||
                  Directionality.of(context) == TextDirection.rtl,
              child: AppContentTransition(
                identity: _page,
                child: IndexedStack(
                  index: pages.indexOf(_page),
                  children: [
                    for (final page in pages)
                      KeyedSubtree(
                        key: ValueKey(page),
                        child: PortfolioPageView(
                          page: page,
                          content: content,
                          active: _page == page,
                          editable: false,
                          showDownload: false,
                          onEdit: () {},
                          onDownload: widget.onDownload,
                          onOpen: widget.onOpen,
                          onWork: () => _selectPage(
                            content.firstProjectPage ?? PortfolioPage.about,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar:
            pages.length <= 1 ||
                document.design.portfolioAppearance.menu !=
                    PortfolioMenuStyle.bottom
            ? null
            : PortfolioNavigationBar(
                pages: pages,
                selected: _page,
                onSelected: _selectPage,
              ),
      ),
    );
  }
}
