import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// Waits for the Puzzled API to be fully ready.
///
/// Render's free plan sleeps when idle, so the first request after a pause can take
/// a minute or more. This polls /api/health until the server answers and reports
/// that its database is connected, or until [timeout] runs out.
class ServerWaker {
  static Future<bool> waitUntilReady({
    Duration timeout = const Duration(minutes: 3),
    Duration retryEvery = const Duration(seconds: 3),
    void Function(Duration elapsed)? onTick,
  }) async {
    final start = DateTime.now();
    final uri = Uri.parse('${AppConfig.apiBase}/api/health');

    while (DateTime.now().difference(start) < timeout) {
      if (await _isReady(uri)) return true;

      onTick?.call(DateTime.now().difference(start));
      await Future.delayed(retryEvery);
    }
    return false;
  }

  static Future<bool> _isReady(Uri uri) async {
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return body['ok'] == true && body['db'] == true;
    } catch (_) {
      // Network errors and timeouts are expected while the server is waking up.
      return false;
    }
  }
}
