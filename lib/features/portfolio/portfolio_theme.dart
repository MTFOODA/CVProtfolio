import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/design/portfolio_themes.dart';
import '../../core/domain/portfolio_appearance.dart';
import '../../core/theme/surface_gradients.dart';

/// Surfaces, interaction feedback and controls all follow the chosen palette.
ThemeData portfolioUiTheme(ThemeData base, PortfolioTheme palette) {
  final generated = ColorScheme.fromSeed(
    seedColor: palette.accent,
    brightness: base.brightness,
  );
  final scheme = base.colorScheme.copyWith(
    primary: generated.primary,
    onPrimary: generated.onPrimary,
    primaryContainer: generated.primaryContainer,
    onPrimaryContainer: generated.onPrimaryContainer,
    secondary: generated.secondary,
    onSecondary: generated.onSecondary,
    secondaryContainer: generated.secondaryContainer,
    onSecondaryContainer: generated.onSecondaryContainer,
  );
  WidgetStateProperty<Color?> enabled(Color color) =>
      WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? null : color,
      );
  final overlay = WidgetStateProperty.resolveWith<Color?>((states) {
    if (states.contains(WidgetState.disabled)) return null;
    if (states.contains(WidgetState.pressed)) {
      return scheme.primary.withValues(alpha: .16);
    }
    if (states.contains(WidgetState.hovered) ||
        states.contains(WidgetState.focused)) {
      return scheme.primary.withValues(alpha: .10);
    }
    return null;
  });
  ButtonStyle action(ButtonStyle? style) =>
      (style ?? const ButtonStyle()).copyWith(
        foregroundColor: enabled(scheme.primary),
        overlayColor: overlay,
      );
  return base.copyWith(
    colorScheme: scheme,
    primaryColor: scheme.primary,
    hoverColor: scheme.primary.withValues(alpha: .08),
    focusColor: scheme.primary.withValues(alpha: .12),
    highlightColor: scheme.primary.withValues(alpha: .10),
    splashColor: scheme.primary.withValues(alpha: .16),
    filledButtonTheme: FilledButtonThemeData(
      style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        backgroundColor: enabled(scheme.primary),
        foregroundColor: enabled(scheme.onPrimary),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.hovered) ||
                  states.contains(WidgetState.pressed)
              ? scheme.onPrimary.withValues(alpha: .12)
              : null,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: action(base.outlinedButtonTheme.style),
    ),
    textButtonTheme: TextButtonThemeData(
      style: action(base.textButtonTheme.style),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: action(base.iconButtonTheme.style),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: action(base.elevatedButtonTheme.style),
    ),
    inputDecorationTheme: base.inputDecorationTheme.copyWith(
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.8),
      ),
    ),
    progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
      color: scheme.primary,
    ),
    scrollbarTheme: base.scrollbarTheme.copyWith(
      thumbColor: WidgetStatePropertyAll(scheme.primary.withValues(alpha: .55)),
    ),
    navigationBarTheme: base.navigationBarTheme.copyWith(
      indicatorColor: scheme.primaryContainer,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? scheme.primary
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    extensions: [
      ...base.extensions.values.where(
        (extension) => extension is! SurfaceGradients,
      ),
      SurfaceGradients(
        card: palette.surfaceGradient(base.brightness),
        hero: palette.surfaceGradient(base.brightness),
      ),
    ],
  );
}

class PortfolioBackdrop extends StatelessWidget {
  const PortfolioBackdrop({
    super.key,
    required this.palette,
    required this.child,
    this.style = PortfolioBackgroundStyle.current,
  });
  final PortfolioTheme palette;
  final Widget child;
  final PortfolioBackgroundStyle style;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: ValueKey('portfolio-background:${palette.id}'),
    decoration: BoxDecoration(
      gradient: palette.canvasGradient(Theme.of(context).brightness),
    ),
    child: SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (style != PortfolioBackgroundStyle.current)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: ValueKey('portfolio-pattern:${style.name}'),
                    painter: PortfolioPatternPainter(
                      style: style,
                      accent: Theme.of(context).colorScheme.primary,
                      dark: Theme.of(context).brightness == Brightness.dark,
                    ),
                  ),
                ),
              ),
            ),
          child,
        ],
      ),
    ),
  );
}

/// Lightweight vector artwork: mixed flat outlines and shaded 3D forms.
/// Fixed composition avoids random movement and never intercepts interaction.
class PortfolioPatternPainter extends CustomPainter {
  const PortfolioPatternPainter({
    required this.style,
    required this.accent,
    required this.dark,
  });
  final PortfolioBackgroundStyle style;
  final Color accent;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height).clamp(240.0, 900.0);
    final radius = unit * .18;
    final opacity = dark ? .15 : .11;
    final stroke = Paint()
      ..color = accent.withValues(alpha: dark ? .28 : .20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final centers = [
      Offset(size.width * .92, size.height * .16),
      Offset(size.width * .06, size.height * .58),
      Offset(size.width * .80, size.height * .87),
    ];
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (style == PortfolioBackgroundStyle.circles) {
      for (final center in centers) {
        canvas.drawCircle(center, radius * 1.25, stroke);
        canvas.drawCircle(
          center + Offset(-radius * .55, radius * .3),
          radius,
          stroke,
        );
        final sphere = Rect.fromCircle(center: center, radius: radius * .8);
        final paint = Paint()
          ..shader = RadialGradient(
            center: const Alignment(-.5, -.6),
            colors: [
              Colors.white.withValues(alpha: opacity * 1.6),
              accent.withValues(alpha: opacity * 1.7),
              accent.withValues(alpha: opacity * .3),
            ],
            stops: const [0, .62, 1],
          ).createShader(sphere);
        canvas.drawOval(sphere, paint);
        canvas.drawOval(sphere.deflate(radius * .1), stroke);
      }
    } else {
      for (final center in centers) {
        final top = center.translate(0, -radius);
        final left = center.translate(-radius * .86, -radius * .5);
        final right = center.translate(radius * .86, -radius * .5);
        final bottom = center.translate(0, radius);
        final lowerLeft = center.translate(-radius * .86, radius * .5);
        final lowerRight = center.translate(radius * .86, radius * .5);
        void face(List<Offset> points, double alpha) {
          final path = Path()..addPolygon(points, true);
          canvas.drawPath(
            path,
            Paint()..color = accent.withValues(alpha: alpha),
          );
          canvas.drawPath(path, stroke);
        }

        face([top, right, center, left], opacity * .65);
        face([left, center, bottom, lowerLeft], opacity);
        face([center, right, lowerRight, bottom], opacity * 1.7);
        final triangle = Path()
          ..addPolygon([
            center.translate(-radius * 1.5, -radius * 1.5),
            center.translate(-radius * .7, -radius * 1.2),
            center.translate(-radius * 1.35, -radius * .7),
          ], true);
        canvas.drawPath(triangle, stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: center.translate(radius * .9, radius * 1.6),
              width: radius * .6,
              height: radius * .6,
            ),
            const Radius.circular(8),
          ),
          stroke,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant PortfolioPatternPainter oldDelegate) =>
      style != oldDelegate.style ||
      accent != oldDelegate.accent ||
      dark != oldDelegate.dark;
}
