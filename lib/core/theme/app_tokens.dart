/// Design tokens for the application chrome.
library;

import 'package:flutter/material.dart';

/// Brand colour palette used by the app chrome (not user documents).
abstract final class AppPalette {
  static const Color primary = Color(0xFF0055B7);
  static const Color primaryDark = Color(0xFF072955);
  static const Color accent = Color(0xFF52C9FF);
  static const Color ice = Color(0xFF91DDFF);
  static const Color silver = Color(0xFF086FA6);
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger = Color(0xFFEF4444);

  static const Color lightBackground = Color(0xFFF3F8FF);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightTextPrimary = Color(0xFF102A48);
  static const Color lightTextSecondary = Color(0xFF405875);

  static const Color darkBackground = Color(0xFF222F44);
  static const Color darkSurface = Color(0xFF2F4059);
  static const Color darkTextPrimary = Color(0xFFF5FAFF);
  static const Color darkTextSecondary = Color(0xFFC7DBF1);

  static const Color darkBorder = Color(0xFF506883);
  static const Color lightBorder = Color(0xFFD2E3F5);
}

abstract final class AppBreakpoints {
  static const double compact = 600;
  static const double desktop = 1100;
  static const double railWidth = 248;
}

abstract final class AppTypography {
  static const english = 'inter';
  static const arabic = 'tajawal';
  static const fallback = [arabic, 'notoNaskhArabic'];
  static const regular = FontWeight.w400;
  static const medium = FontWeight.w500;
  static const semibold = FontWeight.w600;
}

abstract final class AppGradients {
  static const signature = LinearGradient(
    colors: [Color(0xFF074CCE), Color(0xFF0099ED), Color(0xFF12D8C1)],
  );
  static LinearGradient canvas(Brightness brightness) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: brightness == Brightness.dark
        ? const [
            AppPalette.darkBackground,
            Color(0xFF24344C),
            Color(0xFF203748),
          ]
        : const [
            AppPalette.lightBackground,
            Color(0xFFF9FCFF),
            Color(0xFFECFBFF),
          ],
  );
  static LinearGradient hero(Brightness brightness) => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: brightness == Brightness.dark
        ? const [Color(0xFF28426A), Color(0xFF164A81), Color(0xFF086079)]
        : const [Color(0xFFEAF4FF), Color(0xFFCBE7FF), Color(0xFFADF5F3)],
  );
}

abstract final class AppShadows {
  static List<BoxShadow> surface(Brightness brightness) => [
    BoxShadow(
      color:
          (brightness == Brightness.dark
                  ? Colors.black
                  : const Color(0xFF145398))
              .withValues(alpha: .10),
      blurRadius: 28,
      offset: const Offset(0, 10),
    ),
  ];
}

/// Standard spacing scale, in logical pixels.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double compact = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double contentWidth = 1120;
  static const double formWidth = 760;

  static EdgeInsets pagePadding(BuildContext context) => EdgeInsets.all(
    MediaQuery.sizeOf(context).width < AppBreakpoints.compact ? md : xl,
  );
}

/// Standard corner radii.
abstract final class AppRadii {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 22;
  static const double xl = 28;
}

/// Semantic status colours resolved for a brightness.
extension AppStatusColors on BuildContext {
  Color get statusSuccess => Theme.of(this).brightness == Brightness.dark
      ? AppPalette.success
      : const Color(0xFF059669);

  Color get statusWarning => Theme.of(this).brightness == Brightness.dark
      ? AppPalette.warning
      : const Color(0xFFD97706);

  Color get statusDanger => Theme.of(this).colorScheme.error;
}
