import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/models.dart';
import '../session.dart';

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient();

  Map<String, String> get _headers {
    final session = Session.current;
    final token = session.token;
    return {
      'Content-Type': 'application/json',
      'X-Player-Id': session.guestId,
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final uri = Uri.parse('${AppConfig.apiBase}/api$path');
    final sentWithToken = Session.current.token != null;
    final req = http.Request(method, uri)..headers.addAll(_headers);
    if (body != null) req.body = jsonEncode(body);

    final streamed = await req.send().timeout(timeout);
    final res = await http.Response.fromStream(streamed);
    final data = res.body.isEmpty ? null : jsonDecode(res.body);

    if (res.statusCode == 401 && sentWithToken) {
      await Session.current.markExpired();
      throw ApiException(401, 'Your session has expired. Please log in again.');
    }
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

  /// Uses a hint on the server. Sends the current board, so the hint matches what the player sees.
  /// [level] 1 marks the tile to move; 2 also shows where it goes.
  Future<HintResult> hint(String id, Puzzle p, int level) async {
    final j = await _send('POST', '/puzzles/$id/hint', body: {
      'tiles': p.tiles,
      'moves': p.moves,
      'elapsedMs': p.elapsedMs,
      'level': level,
    });
    return HintResult.fromJson(j as Map<String, dynamic>);
  }

  /// Pays for one look at the finished picture.
  Future<PeekResult> peek(String id) async {
    final j = await _send('POST', '/puzzles/$id/peek');
    return PeekResult.fromJson(j as Map<String, dynamic>);
  }

  /// Today's daily challenge for this player.
  Future<DailyStatus> dailyStatus() async {
    final j = await _send('GET', '/daily');
    return DailyStatus.fromJson(j as Map<String, dynamic>);
  }

  /// Starts today's daily challenge, or carries on with it. Needs internet.
  Future<Puzzle> dailyStart() async {
    final j = await _send('POST', '/daily/start');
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

  /// Uploads finished puzzles and hint totals. Each one is counted once, however often it is sent.
  /// Empty lists just refresh the stats.
  Future<SyncResult> syncCompletions(
    List<PendingCompletion> items, {
    List<PendingHints> hints = const [],
  }) async {
    final j = await _send(
      'POST',
      '/sync',
      body: {
        'completions': items.map((e) => e.toJson()).toList(),
        'hints': hints
            .map((h) => {
                  'clientId': h.clientId,
                  'hints': h.hints,
                  'points': h.points,
                  'at': h.at.toUtc().toIso8601String(),
                })
            .toList(),
      },
      timeout: const Duration(seconds: 90), // the free server can take a while to wake
    ) as Map<String, dynamic>;
    return SyncResult.fromJson(j);
  }

  /// Random picture references to download for offline play.
  Future<List<ImageRef>> sampleImages(int count) async {
    final j = await _send('GET', '/images/sample?count=$count');
    final list = (j as Map<String, dynamic>)['images'] as List;
    return list.map((e) => ImageRef.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<AuthResult> signup({required String email, required String password, String name = ''}) async {
    final j = await _send('POST', '/auth/signup', body: {
      'email': email,
      'password': password,
      'name': name,
      'playerId': Session.current.guestId,
    });
    return AuthResult.fromJson(j as Map<String, dynamic>);
  }

  Future<AuthResult> login({required String email, required String password}) async {
    final j = await _send('POST', '/auth/login', body: {
      'email': email,
      'password': password,
      'playerId': Session.current.guestId,
    });
    return AuthResult.fromJson(j as Map<String, dynamic>);
  }

  /// The logged-in account and its stats.
  Future<(AccountInfo, Player)> accountMe() async {
    final j = await _send('GET', '/auth/me') as Map<String, dynamic>;
    return (
      AccountInfo.fromJson(j['user'] as Map<String, dynamic>),
      Player.fromJson(j['player'] as Map<String, dynamic>),
    );
  }

  /// Leaderboard for [period] ('week', 'month' or 'all'). The server reckons weeks and months
  /// in this phone's time zone, so the UTC offset is sent too. [friendsOnly] limits it to you and
  /// your friends. Logged-in accounts only.
  Future<Leaderboard> leaderboard({required String period, bool friendsOnly = false}) async {
    final offset = DateTime.now().timeZoneOffset.inMinutes;
    final scope = friendsOnly ? '&scope=friends' : '';
    final j = await _send('GET', '/leaderboard?period=$period&utcOffset=$offset$scope');
    return Leaderboard.fromJson(j as Map<String, dynamic>);
  }

  /// My friend code, my friends, and requests waiting either way.
  Future<FriendsData> friends() async {
    final j = await _send('GET', '/friends');
    return FriendsData.fromJson(j as Map<String, dynamic>);
  }

  /// Asks someone to be a friend, by their friend code or by their account id.
  /// Returns 'pending', or 'accepted' when they had already asked you.
  Future<String> requestFriend({String? code, String? userId}) async {
    final j = await _send('POST', '/friends/request', body: {
      if (code != null) 'code': code,
      if (userId != null) 'userId': userId,
    }) as Map<String, dynamic>;
    return j['status'] as String;
  }

  Future<void> acceptFriend(String userId) async {
    await _send('POST', '/friends/$userId/accept');
  }

  /// Removes a friend, declines a request, or cancels one you sent.
  Future<void> removeFriend(String userId) async {
    await _send('DELETE', '/friends/$userId');
  }

  /// A public profile. Pass null for your own.
  Future<ProfileInfo> profile([String? userId]) async {
    final j = await _send('GET', '/profile/${userId ?? 'me'}');
    return ProfileInfo.fromJson(j as Map<String, dynamic>);
  }

  /// Changes the name shown to friends and on the leaderboard.
  Future<ProfileInfo> renameMe(String name) async {
    final j = await _send('PATCH', '/profile/me', body: {'name': name});
    return ProfileInfo.fromJson(j as Map<String, dynamic>);
  }

  /// The whole backup, as a JSON map.
  Future<Map<String, dynamic>> exportBackup() async {
    final j = await _send('GET', '/account/export', timeout: const Duration(seconds: 60));
    return j as Map<String, dynamic>;
  }
}
