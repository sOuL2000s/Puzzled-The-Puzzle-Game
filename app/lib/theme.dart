import 'package:flutter/material.dart';

// Brand palette: violet for the app, coral, sunshine and mint for the puzzle pieces.
const kViolet = Color(0xFF6D5DF6);
const kCoral = Color(0xFFFF7A59);
const kSun = Color(0xFFFFC93C);
const kMint = Color(0xFF3DD6A4);

/// Light theme: the original look.
/// Dark theme: deep indigo surfaces that match the dark brand background (see BrandBackground),
/// with lighter violet for buttons and links so they stay easy to read on dark.
ThemeData buildTheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(seedColor: kViolet, brightness: brightness);
  final scheme = brightness == Brightness.dark ? _darkScheme(base) : base.copyWith(secondary: kCoral, tertiary: kSun);

  final radius = BorderRadius.circular(18);

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    // Screens paint their own gradient background (see BrandBackground).
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.3,
        color: scheme.onSurface,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 56),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 56),
        shape: RoundedRectangleBorder(borderRadius: radius),
        side: BorderSide(color: scheme.primary.withValues(alpha: 0.5), width: 1.5),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.error, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.error, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

ColorScheme _darkScheme(ColorScheme base) {
  return base.copyWith(
    primary: const Color(0xFFB7ADFF),
    onPrimary: const Color(0xFF1E1560),
    primaryContainer: const Color(0xFF3D33A8),
    onPrimaryContainer: const Color(0xFFE6E1FF),
    secondary: const Color(0xFFFF9A7F),
    onSecondary: const Color(0xFF4A1A0C),
    tertiary: kSun,
    onTertiary: const Color(0xFF3B2C00),
    surface: const Color(0xFF17153A),
    onSurface: const Color(0xFFEDEBFF),
    onSurfaceVariant: const Color(0xFFB9B5DD),
    surfaceContainerLowest: const Color(0xFF110F2A),
    surfaceContainerLow: const Color(0xFF1A1845),
    surfaceContainer: const Color(0xFF211E50),
    surfaceContainerHigh: const Color(0xFF2A2760),
    surfaceContainerHighest: const Color(0xFF34306E),
    outline: const Color(0xFF7D78B8),
    outlineVariant: const Color(0xFF4A4680),
  );
}

