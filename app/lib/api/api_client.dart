import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/models.dart';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.playerId);

  final String playerId;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'X-Player-Id': playerId,
      };

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('${AppConfig.apiBase}/api$path');
    final req = http.Request(method, uri)..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);

    final streamed = await req.send().timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    final data = res.body.isEmpty ? null : jsonDecode(res.body);

    if (res.statusCode >= 400) {
      final msg = (data is Map && data['error'] != null)
          ? data['error'] as String
          : 'Request failed (${res.statusCode})';
      throw ApiException(res.statusCode, msg);
    }
    return data;
  }

  Future<Player> me() async {
    final j = await _send('GET', '/me');
    return Player.fromJson(j as Map<String, dynamic>);
  }

  /// Returns the in-progress puzzle, or null if there is none.
  Future<Puzzle?> currentPuzzle() async {
    try {
      final j = await _send('GET', '/puzzles/current');
      return Puzzle.fromJson(j as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Puzzle> newPuzzle() async {
    final j = await _send('POST', '/puzzles');
    return Puzzle.fromJson(j as Map<String, dynamic>);
  }

  Future<void> saveProgress(String id, Puzzle p) async {
    await _send('PUT', '/puzzles/$id/progress', body: {
      'tiles': p.tiles,
      'moves': p.moves,
      'elapsedMs': p.elapsedMs,
    });
  }

  Future<CompletionResult> complete(String id, Puzzle p) async {
    final j = await _send('POST', '/puzzles/$id/complete', body: {
      'tiles': p.tiles,
      'moves': p.moves,
      'elapsedMs': p.elapsedMs,
    });
    return CompletionResult.fromJson(j as Map<String, dynamic>);
  }

  /// Uploads puzzles finished offline. Returns the player's updated stats.
  /// An empty list just refreshes the stats.
  Future<Player> syncCompletions(List<PendingCompletion> items) async {
    final j = await _send(
      'POST',
      '/sync',
      body: {'completions': items.map((e) => e.toJson()).toList()},
      timeout: const Duration(seconds: 90), // the free server can take a while to wake
    );
    return Player.fromJson((j as Map<String, dynamic>)['player'] as Map<String, dynamic>);
  }

  /// Random picture references to download for offline play.
  Future<List<ImageRef>> sampleImages(int count) async {
    final j = await _send('GET', '/images/sample?count=$count');
    final list = (j as Map<String, dynamic>)['images'] as List;
    return list.map((e) => ImageRef.fromJson(e as Map<String, dynamic>)).toList();
  }
}
