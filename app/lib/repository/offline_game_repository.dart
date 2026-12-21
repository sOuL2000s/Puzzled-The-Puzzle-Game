import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../config.dart';
import '../game_rules.dart';
import '../models/models.dart';
import '../platform/device_storage.dart';
import 'game_repository.dart';

/// Phone version. Puzzles are played from this phone's storage, so no internet is needed.
/// Finished puzzles wait in a queue and are sent to the server whenever it can be reached.
class OfflineGameRepository extends GameRepository {
  OfflineGameRepository._(SharedPreferences prefs)
      : _prefs = prefs,
        _api = ApiClient();

  static const _stateKey = 'offline_state_v1';
  static const _maxCachedPictures = 100;
  static const _maxRecentIds = 300;
  static const _syncBatch = 20;
  static const _maxDownload = 50;
  static final RegExp _pictureId = RegExp(r'^[a-f0-9]{6,64}$');

  final SharedPreferences _prefs;
  final ApiClient _api;
  final math.Random _rng = math.Random();
  final Uuid _uuid = const Uuid();

  Player _player = Player.fresh();
  Puzzle? _inProgress;
  final List<PendingCompletion> _pending = [];
  final List<CachedImage> _pictures = [];
  final List<String> _recentIds = [];

  NetworkState _network = NetworkState.unknown;
  bool _syncing = false;
  Timer? _retryTimer;
  int _retryDelaySec = 30;

  static Future<OfflineGameRepository> open() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = OfflineGameRepository._(prefs);
    repo._restore();
    return repo;
  }

  // ---- Saved state -------------------------------------------------------

  void _restore() {
    final raw = _prefs.getString(_stateKey);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _player = Player.fromJson(j['player'] as Map<String, dynamic>);
      final ip = j['inProgress'];
      if (ip is Map<String, dynamic>) _inProgress = Puzzle.fromJson(ip);
      for (final e in (j['pending'] as List? ?? const [])) {
        _pending.add(PendingCompletion.fromJson(e as Map<String, dynamic>));
      }
      for (final e in (j['pictures'] as List? ?? const [])) {
        _pictures.add(CachedImage.fromJson(e as Map<String, dynamic>));
      }
      for (final e in (j['recent'] as List? ?? const [])) {
        _recentIds.add(e as String);
      }
    } catch (_) {
      // Keep unreadable data under a backup key so nothing is silently lost.
      _prefs.setString('${_stateKey}_backup', raw);
    }
  }

  Future<void> _persist() async {
    await _prefs.setString(
      _stateKey,
      jsonEncode({
        'player': _player.toJson(),
        'inProgress': _inProgress?.toJson(),
        'pending': _pending.map((e) => e.toJson()).toList(),
        'pictures': _pictures.map((e) => e.toJson()).toList(),
        'recent': _recentIds,
      }),
    );
  }

  // ---- Public state ------------------------------------------------------

  @override
  bool get canPlayOffline => true;

  @override
  Player? get player => _player;

  @override
  NetworkState get network => _network;

  @override
  int get pendingCount => _pending.length;

  @override
  int get offlinePuzzleCount => _pictures.length;

  @override
  bool get syncing => _syncing;

  void _setNetwork(NetworkState state) {
    if (_network == state) return;
    _network = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  /// After logging out: forget the account's stats on this device. Unfinished puzzles and
  /// downloaded pictures stay, so nothing the player was in the middle of is lost.
  Future<void> resetStatsForLogout() async {
    _player = Player.fresh();
    _recentIds.clear();
    await _persist();
    notifyListeners();
  }

  // ---- Connection and sync -----------------------------------------------

  /// Checks that the API host resolves. Marks the phone offline if it does not.
  Future<bool> _canReachServer() async {
    final host = Uri.parse(AppConfig.apiBase).host;
    final ok = await hostReachable(host.isEmpty ? 'raw.githubusercontent.com' : host);
    if (!ok) _setNetwork(NetworkState.offline);
    return ok;
  }

  void _scheduleRetryIfNeeded() {
    if (_pending.isEmpty) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: _retryDelaySec), () => syncNow());
    _retryDelaySec = math.min(_retryDelaySec * 2, 300);
  }

  @override
  Future<void> refresh() => syncNow();

  @override
  Future<void> syncNow() async {
    if (_syncing) return;
    _syncing = true;
    notifyListeners();
    try {
      if (!await _canReachServer()) {
        _scheduleRetryIfNeeded();
        return;
      }
      // Always makes at least one call, which also refreshes the stats.
      do {
        final batch = _pending.take(_syncBatch).toList();
        final result = await _api.syncCompletions(batch);
        final sent = batch.map((b) => b.clientId).toSet();
        _pending.removeWhere((e) => sent.contains(e.clientId));
        _player = result.player;
        await _persist();
      } while (_pending.isNotEmpty);

      _retryDelaySec = 30;
      _retryTimer?.cancel();
      _setNetwork(NetworkState.online);
    } catch (_) {
      _setNetwork(NetworkState.offline);
      _scheduleRetryIfNeeded();
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  // ---- Pictures ----------------------------------------------------------

  CachedImage? _findCached(String id) {
    for (final pic in _pictures) {
      if (pic.id == id) return pic;
    }
    return null;
  }

  Future<List<CachedImage>> _usablePictures() async {
    final out = <CachedImage>[];
    for (final pic in List<CachedImage>.from(_pictures)) {
      if (await storedFileExists(pic.fileName)) out.add(pic);
    }
    return out;
  }

  Future<Uint8List> _download(String url) async {
    try {
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        throw GameException('The picture could not be downloaded (error ${res.statusCode}). Try again.');
      }
      return res.bodyBytes;
    } on GameException {
      rethrow;
    } catch (_) {
      throw GameException(kNeedInternetPicture, needsInternet: true);
    }
  }

  /// Saves a picture on this phone, unless it is already there.
  Future<CachedImage> _cachePicture(ImageRef ref) async {
    if (!_pictureId.hasMatch(ref.id)) {
      throw GameException('The server sent an unexpected picture id.');
    }
    final existing = _findCached(ref.id);
    if (existing != null && await storedFileExists(existing.fileName)) return existing;

    final bytes = await _download(ref.url);
    final entry = CachedImage(
      id: ref.id,
      url: ref.url,
      fileName: '${ref.id}.img',
      cachedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await writeStoredFile(entry.fileName, bytes);
    _pictures.removeWhere((i) => i.id == ref.id);
    _pictures.add(entry);
    await _evictOldPictures();
    await _persist();
    return entry;
  }

  /// Keeps the number of saved pictures under the limit. Removes the oldest first,
  /// but never the picture of the puzzle in progress.
  Future<void> _evictOldPictures() async {
    if (_pictures.length <= _maxCachedPictures) return;
    final byAge = List<CachedImage>.from(_pictures);
    byAge.sort((a, b) => a.cachedAt.compareTo(b.cachedAt));
    for (final pic in byAge) {
      if (_pictures.length <= _maxCachedPictures) break;
      if (pic.id == _inProgress?.imageId) continue;
      await deleteStoredFile(pic.fileName);
      _pictures.remove(pic);
    }
  }

  void _remember(String id) {
    _recentIds.remove(id);
    _recentIds.add(id);
    if (_recentIds.length > _maxRecentIds) {
      _recentIds.removeRange(0, _recentIds.length - _maxRecentIds);
    }
  }

  /// Picks the next picture. Uses the server when it is reachable, so the player gets
  /// new pictures, and falls back to the pictures already on the phone.
  Future<CachedImage> _choosePicture() async {
    if (await _canReachServer()) {
      try {
        final refs = await _api.sampleImages(10);
        final fresh = refs.where((r) => !_recentIds.contains(r.id)).toList();
        final pool = fresh.isNotEmpty ? fresh : refs;
        if (pool.isNotEmpty) {
          return await _cachePicture(pool[_rng.nextInt(pool.length)]);
        }
      } catch (_) {
        // Fall through to the pictures saved on this phone.
      }
    }

    final usable = await _usablePictures();
    if (usable.isEmpty) {
      throw GameException(kNoOfflinePuzzles, needsInternet: true);
    }
    final fresh = usable.where((i) => !_recentIds.contains(i.id)).toList();
    final pool = fresh.isNotEmpty ? fresh : usable;
    return pool[_rng.nextInt(pool.length)];
  }

  @override
  Future<Uint8List> imageBytes(Puzzle p) async {
    final cached = _findCached(p.imageId);
    if (cached != null) {
      final bytes = await readStoredFile(cached.fileName);
      if (bytes != null) return bytes;
    }
    if (!await _canReachServer()) {
      throw GameException(kNeedInternetPicture, needsInternet: true);
    }
    final entry = await _cachePicture(ImageRef(id: p.imageId, url: p.imageUrl, path: ''));
    final bytes = await readStoredFile(entry.fileName);
    if (bytes == null) {
      throw GameException(kNeedInternetPicture, needsInternet: true);
    }
    return bytes;
  }

  @override
  Future<int> downloadForOffline(int count, {void Function(int done, int total)? onProgress}) async {
    if (!await _canReachServer()) {
      throw GameException('Connect to the internet to download puzzles.', needsInternet: true);
    }
    final wanted = math.min(math.max(count, 1), _maxDownload);
    final refs = await _api.sampleImages(wanted);

    var added = 0;
    var done = 0;
    for (final ref in refs) {
      final wasSaved = _findCached(ref.id) != null;
      try {
        await _cachePicture(ref);
        if (!wasSaved) added++;
      } catch (_) {
        // A picture that fails is skipped; the rest of the batch still downloads.
      }
      done++;
      onProgress?.call(done, refs.length);
    }
    notifyListeners();
    return added;
  }

  // ---- Puzzles -----------------------------------------------------------

  @override
  Future<Puzzle?> resumePuzzle() async => _inProgress;

  @override
  Future<Puzzle> newPuzzle() async {
    final picture = await _choosePicture();
    final gridSize = gridSizeForLevel(_player.level);
    final puzzle = Puzzle(
      id: _uuid.v4(),
      imageId: picture.id,
      imageUrl: picture.url,
      level: _player.level,
      gridSize: gridSize,
      tiles: shuffledTiles(gridSize, _rng),
      moves: 0,
      elapsedMs: 0,
      status: 'in_progress',
    );
    _inProgress = puzzle;
    _remember(picture.id);
    await _persist();
    notifyListeners();
    return puzzle;
  }

  @override
  Future<void> saveProgress(Puzzle p) async {
    final current = _inProgress;
    if (current == null || current.id != p.id) return;
    _inProgress = p;
    await _persist();
  }

  @override
  Future<CompletionResult> complete(Puzzle p) async {
    if (!isSolved(p.tiles)) {
      throw GameException('This puzzle is not solved yet.');
    }
    final xp = computeReward(p.gridSize, p.elapsedMs);
    final levelUp = applyXp(_player, xp);
    _player = levelUp.player.copyWith(
      puzzlesSolved: levelUp.player.puzzlesSolved + 1,
      totalMoves: levelUp.player.totalMoves + p.moves,
    );

    _pending.add(
      PendingCompletion(
        clientId: p.id,
        imageId: p.imageId,
        imageUrl: p.imageUrl,
        gridSize: p.gridSize,
        tiles: List<int>.of(p.tiles),
        moves: p.moves,
        elapsedMs: p.elapsedMs,
        completedAt: DateTime.now(),
      ),
    );
    if (_inProgress?.id == p.id) _inProgress = null;
    await _persist();

    final reachable = await _canReachServer();
    unawaited(syncNow());
    notifyListeners();

    return CompletionResult(
      xpAwarded: xp,
      levelsGained: levelUp.levelsGained,
      player: _player,
      pendingSync: true,
      online: reachable,
    );
  }
}
