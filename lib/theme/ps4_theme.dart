import 'package:flutter/material.dart';

/// Authentic dark PlayStation DualShock 4 color palette and Material 3 theme.
class Ps4Colors {
  Ps4Colors._();

  static const Color obsidian = Color(0xFF0A0E1A);
  static const Color surface = Color(0xFF121829);
  static const Color surfaceElevated = Color(0xFF192238);
  static const Color surfaceControl = Color(0xFF1F2A44);
  static const Color cardBorder = Color(0xFF283659);

  static const Color psBlue = Color(0xFF0052CC);
  static const Color psBlueBright = Color(0xFF2E8BFF);

  // Iconic PlayStation DualShock 4 face symbol accents.
  static const Color triangleGreen = Color(0xFF2EE59D);
  static const Color circleRed = Color(0xFFFF5E62);
  static const Color crossBlue = Color(0xFF4FACFE);
  static const Color squarePink = Color(0xFFF093FB);

  static const Color textPrimary = Color(0xFFF1F5FF);
  static const Color textSecondary = Color(0xFF94A3C4);
  static const Color textMuted = Color(0xFF647499);

  static const Color sentAccent = Color(0xFF4FACFE);
  static const Color receivedAccent = Color(0xFF2EE59D);
  static const Color systemAccent = Color(0xFFFFB74D);
  static const Color danger = Color(0xFFFF5E62);

  /// Converts 8-bit RGB lightbar channels into a rendered [Color].
  static Color fromLightbar(int r, int g, int b, {int alpha = 255}) {
    return Color.fromARGB(
      alpha.clamp(0, 255),
      r.clamp(0, 255),
      g.clamp(0, 255),
      b.clamp(0, 255),
    );
  }

  /// Ensures dark lightbar settings (e.g. 0,0,0 off) still provide readable UI chrome.
  static Color effectiveGlow(int r, int g, int b) {
    final int maxChannel = [r, g, b].reduce((a, b) => a > b ? a : b);
    if (maxChannel < 28) {
      return psBlueBright;
    }
    return fromLightbar(r, g, b);
  }
}

class Ps4Theme {
  Ps4Theme._();

  static ThemeData dark({Color accent = Ps4Colors.psBlueBright}) {
    final ColorScheme colorScheme = ColorScheme.dark(
      primary: accent,
      onPrimary: Colors.white,
      secondary: Ps4Colors.crossBlue,
      onSecondary: Ps4Colors.obsidian,
      tertiary: Ps4Colors.triangleGreen,
      surface: Ps4Colors.surface,
      onSurface: Ps4Colors.textPrimary,
      error: Ps4Colors.danger,
      onError: Colors.white,
      outline: Ps4Colors.cardBorder,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: Ps4Colors.obsidian,
      canvasColor: Ps4Colors.surface,
      dividerColor: Ps4Colors.cardBorder,
      appBarTheme: const AppBarTheme(
        backgroundColor: Ps4Colors.obsidian,
        foregroundColor: Ps4Colors.textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: Ps4Colors.cardBorder,
        thumbColor: Colors.white,
        overlayColor: accent.withAlpha(45),
        trackHeight: 4.0,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Ps4Colors.surfaceElevated,
        contentTextStyle: TextStyle(color: Ps4Colors.textPrimary),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
