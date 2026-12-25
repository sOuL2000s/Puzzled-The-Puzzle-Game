import 'package:flutter/material.dart';

// Brand palette: violet for the app, coral, sunshine and mint for the puzzle pieces.
const kViolet = Color(0xFF6D5DF6);
const kCoral = Color(0xFFFF7A59);
const kSun = Color(0xFFFFC93C);
const kMint = Color(0xFF3DD6A4);

/// The gradient behind the main cards. Dark enough from end to end for white text to stay readable.
const kBrandGradient = LinearGradient(
  colors: [Color(0xFF5546E0), Color(0xFF7B5CF5), Color(0xFFB44FBE)],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

/// Light theme: the original look.
/// Dark theme: deep indigo surfaces that match the dark brand background (see BrandBackground),
/// with lighter violet for buttons and links so they stay easy to read on dark.
ThemeData buildTheme(Brightness brightness) {
  final base = ColorScheme.fromSeed(seedColor: kViolet, brightness: brightness);
  final scheme = brightness == Brightness.dark ? _darkScheme(base) : _lightScheme(base);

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
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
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
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: scheme.onSurface),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.primary : scheme.surface.withValues(alpha: 0.7),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.onPrimary : scheme.onSurface,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: scheme.outlineVariant)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(999),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// The generated palette turns the brand violet into a greyish slate, so the main colours are set by hand.
ColorScheme _lightScheme(ColorScheme base) {
  return base.copyWith(
    primary: const Color(0xFF5B4BE6),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFE4DFFF),
    onPrimaryContainer: const Color(0xFF241A73),
    secondary: kCoral,
    secondaryContainer: const Color(0xFFE9E5FF),
    onSecondaryContainer: const Color(0xFF33278F),
    tertiary: kSun,
    tertiaryContainer: const Color(0xFFFFEDBD),
    onTertiaryContainer: const Color(0xFF4A3600),
    surface: Colors.white,
    onSurface: const Color(0xFF1D1A33),
    onSurfaceVariant: const Color(0xFF5C5878),
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: const Color(0xFFFAF9FF),
    surfaceContainer: const Color(0xFFF5F3FF),
    surfaceContainerHigh: const Color(0xFFFBFAFF),
    surfaceContainerHighest: const Color(0xFFECE9FA),
    outline: const Color(0xFF8984A8),
    outlineVariant: const Color(0xFFD5D0EC),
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
    secondaryContainer: const Color(0xFF363080),
    onSecondaryContainer: const Color(0xFFE6E1FF),
    tertiaryContainer: const Color(0xFF4D3D0A),
    onTertiaryContainer: const Color(0xFFFFE7A6),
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

