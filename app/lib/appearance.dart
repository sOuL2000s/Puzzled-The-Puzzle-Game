import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The player's appearance choice: Light, Dark or System. Light is the default.
/// Kept in a notifier so the whole app changes theme the moment the choice is made.
class AppearanceSetting {
  AppearanceSetting._();

  static const _key = 'appearance';

  static final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.light);

  /// Call once at startup, before the app is shown.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    mode.value = _parse(prefs.getString(_key));
  }

  static Future<void> choose(ThemeMode choice) async {
    mode.value = choice;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, _name(choice));
  }

  static ThemeMode _parse(String? saved) => switch (saved) {
        'dark' => ThemeMode.dark,
        'system' => ThemeMode.system,
        _ => ThemeMode.light,
      };

  static String _name(ThemeMode choice) => switch (choice) {
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
        ThemeMode.light => 'light',
      };
}
