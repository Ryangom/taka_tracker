import 'package:flutter/material.dart';

/// Taka Tracker brand palette — Material 3.
/// Navy #12263F, teal #0F8B8D, green #1E8E5A, red #C0392B,
/// amber #D98E04, light grey #F4F6F8, mint #E6F4F1.
class AppColors {
  AppColors._();

  static const Color navy = Color(0xFF12263F);
  static const Color teal = Color(0xFF0F8B8D);
  static const Color green = Color(0xFF1E8E5A);
  static const Color red = Color(0xFFC0392B);
  static const Color amber = Color(0xFFD98E04);
  static const Color lightGrey = Color(0xFFF4F6F8);
  static const Color mint = Color(0xFFE6F4F1);

  // Semantic per transaction type (used by amount color).
  static const Color income = green;
  static const Color expense = red;
  static const Color debt = amber;
  static const Color savings = teal;

  /// Muted slate used for hands-off balance reconciliation adjustments.
  static const Color adjustment = Color(0xFF5B6B7C);
}

/// Brand gradients (Hero Net Position card, headers).
class AppGradients {
  AppGradients._();

  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF12263F), Color(0xFF0F8B8D)],
  );

  static const LinearGradient heroDark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF15263B), Color(0xFF1E344D)],
  );
}

ThemeData lightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.teal,
    brightness: Brightness.light,
    primary: AppColors.navy,
    secondary: AppColors.teal,
    surface: Colors.white,
    error: AppColors.red,
  );

  return _base(scheme).copyWith(
    scaffoldBackgroundColor: AppColors.lightGrey,
    cardColor: Colors.white,
  );
}

ThemeData darkTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.teal,
    brightness: Brightness.dark,
    primary: const Color(0xFF3D6E9E),
    secondary: AppColors.teal,
    surface: const Color(0xFF0E1A2A),
    error: AppColors.red,
  );

  return _base(scheme).copyWith(
    scaffoldBackgroundColor: const Color(0xFF0A1320),
    cardColor: const Color(0xFF15263B),
  );
}

ThemeData _base(ColorScheme scheme) {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
    fontFamily: 'Roboto',
  );

  return base.copyWith(
    cardTheme: CardThemeData(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
    appBarTheme: AppBarTheme(
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
      helperMaxLines: 2,
      errorMaxLines: 2,
      helperStyle: base.textTheme.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      labelStyle: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: base.textTheme.labelLarge,
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: scheme.surface,
      selectedItemColor: scheme.primary,
      unselectedItemColor: scheme.onSurfaceVariant,
      type: BottomNavigationBarType.fixed,
      showUnselectedLabels: true,
      selectedLabelStyle: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelStyle: const TextStyle(fontSize: 12),
    ),
    textTheme: base.textTheme.copyWith(
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.4),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
    ),
  );
}
