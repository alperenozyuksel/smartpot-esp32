import 'package:material_ui/material_ui.dart';

import '../plant_profile.dart';

/// Succulent green + terracotta, light and dark.
class AppTheme {
  AppTheme._();

  static const succulentGreen = Color(0xFF4E7D4F);
  static const terracotta = Color(0xFFC8693F);
  static const waterBlue = Color(0xFF3B8FD9);

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: succulentGreen,
          brightness: brightness,
        ).copyWith(
          tertiary: isDark ? const Color(0xFFE59A75) : terracotta,
          surface: isDark ? const Color(0xFF121712) : const Color(0xFFF5F7F0),
        );

    // Derive custom text styles from the platform typography so they keep
    // the right font family (a bare TextStyle has none).
    final textTheme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
    ).textTheme;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: isDark ? const Color(0xFF1C231C) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: isDark ? const Color(0xFF182018) : Colors.white,
        indicatorColor: scheme.primaryContainer,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Colours for sensor and health states.
class StatusColors {
  StatusColors._();

  static const _good = Color(0xFF3E9B57);
  static const _warn = Color(0xFFE0A526);
  static const _bad = Color(0xFFD64545);

  static Color forMetric(MetricStatus status) => switch (status) {
    MetricStatus.ideal => _good,
    MetricStatus.slightlyLow || MetricStatus.slightlyHigh => _warn,
    MetricStatus.low || MetricStatus.high => _bad,
  };

  static Color forHealth(PlantHealth health) => switch (health) {
    PlantHealth.healthy => _good,
    PlantHealth.needsWater => AppTheme.waterBlue,
    PlantHealth.attention => _warn,
  };
}
