import 'package:flutter/material.dart';

ThemeData buildTheme(Brightness brightness) {
  return ThemeData(
    useMaterial3: true,
    colorSchemeSeed: const Color(0xFF6C4AB6),
    brightness: brightness,
  );
}
