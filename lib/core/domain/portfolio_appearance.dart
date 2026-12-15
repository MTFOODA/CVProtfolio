/// Portfolio-only presentation, persisted independently from CV content.
enum PortfolioMenuStyle { bottom, side, top }

enum PortfolioBackgroundStyle { current, geometric, circles }

class PortfolioAppearance {
  const PortfolioAppearance({
    this.menu = PortfolioMenuStyle.bottom,
    this.background = PortfolioBackgroundStyle.current,
  });

  final PortfolioMenuStyle menu;
  final PortfolioBackgroundStyle background;

  PortfolioAppearance copyWith({
    PortfolioMenuStyle? menu,
    PortfolioBackgroundStyle? background,
  }) => PortfolioAppearance(
    menu: menu ?? this.menu,
    background: background ?? this.background,
  );

  factory PortfolioAppearance.fromJson(Map<String, dynamic> json) =>
      PortfolioAppearance(
        menu:
            PortfolioMenuStyle.values
                .where((value) => value.name == json['menu'])
                .firstOrNull ??
            PortfolioMenuStyle.bottom,
        background:
            PortfolioBackgroundStyle.values
                .where((value) => value.name == json['background'])
                .firstOrNull ??
            PortfolioBackgroundStyle.current,
      );

  Map<String, dynamic> toJson() => {
    'menu': menu.name,
    'background': background.name,
  };
}
