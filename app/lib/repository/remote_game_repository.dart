import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../api/api_client.dart';
import '../models/models.dart';
import 'game_repository.dart';

/// Website version. Every action goes to the server, so it needs internet.
class RemoteGameRepository extends GameRepository {
  RemoteGameRepository(this._api);

  final ApiClient _api;
  Player? _player;

  @override
  bool get canPlayOffline => false;

  @override
  Player? get player => _player;

  @override
  NetworkState get network => NetworkState.unknown;

  @override
  int get pendingCount => 0;

  @override
  int get offlinePuzzleCount => 0;

  @override
  bool get syncing => false;

  @override
  Future<void> refresh() async {
    _player = await _api.me();
    notifyListeners();
  }

  @override
  Future<void> syncNow() => refresh();

  @override
  Future<Puzzle?> resumePuzzle() => _api.currentPuzzle();

  @override
  Future<Puzzle> newPuzzle() => _api.newPuzzle();

  @override
  Future<Uint8List> imageBytes(Puzzle p) async {
    final res = await http.get(Uri.parse(p.imageUrl)).timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      throw GameException('Image download failed (${res.statusCode}). Check your connection and retry.');
    }
    return res.bodyBytes;
  }

  @override
  Future<void> saveProgress(Puzzle p) => _api.saveProgress(p.id, p);

  @override
  Future<CompletionResult> complete(Puzzle p) => _api.complete(p.id, p);

  @override
  Future<HintResult> hint(Puzzle p, int level) async {
    final result = await _api.hint(p.id, p, level);
    _player = _player?.copyWith(score: result.score);
    notifyListeners();
    return result;
  }

  @override
  Future<PeekResult> peek(Puzzle p) async {
    final result = await _api.peek(p.id);
    _player = _player?.copyWith(score: result.score);
    notifyListeners();
    return result;
  }

  @override
  Future<DailyStatus> dailyStatus() => _api.dailyStatus();

  @override
  Future<Puzzle> dailyPuzzle() => _api.dailyStart();

  @override
  Future<void> resetStatsForLogout() async {
    _player = null;
    notifyListeners();
  }

  @override
  Future<int> downloadForOffline(int count, {void Function(int done, int total)? onProgress}) async {
    return 0; // Not offered on the website.
  }
}
