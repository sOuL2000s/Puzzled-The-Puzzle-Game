import 'package:flutter/foundation.dart';

class AppConfig {
  /// Base URL of the Puzzled API.
  /// Override at build/run time with: --dart-define=API_BASE=https://your-host
  static String get apiBase {
    const env = String.fromEnvironment('API_BASE');
    if (env.isNotEmpty) return env;
    // Website is served by the API itself, so use the same origin.
    if (kIsWeb) return Uri.base.origin;
    // Android emulator reaches the host machine at 10.0.2.2.
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:3000';
    return 'http://localhost:3000';
  }
}
