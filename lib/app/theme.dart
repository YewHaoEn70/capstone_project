import 'package:flutter/material.dart';

ThemeData buildTheme() {
  const indigo = Color(0xFF48469A);
  const lavender = Color(0xFFEAE7FF);
  const darkIndigo = Color(0xFF302D73);
  final scheme = ColorScheme.fromSeed(seedColor: indigo)
      .copyWith(
        primary: indigo,
        onPrimary: Colors.white,
        primaryContainer: lavender,
        onPrimaryContainer: darkIndigo,
        secondaryContainer: lavender,
        onSecondaryContainer: darkIndigo,
        surface: Colors.white,
        surfaceContainerLow: const Color(0xFFF7F7FC),
        onSurface: const Color(0xFF222335),
        outlineVariant: const Color(0xFFDDDDE9),
      );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
    side: BorderSide(color: scheme.outlineVariant),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: AppBarTheme(
      centerTitle: false,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.white,
      titleTextStyle: TextStyle(
        color: scheme.onSurface,
        fontSize: 23,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.5,
      ),
    ),
    cardTheme: CardThemeData(color: Colors.white, elevation: 0, shape: shape),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 46),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.outline),
      ),
      isDense: true,
    ),
  );
}
