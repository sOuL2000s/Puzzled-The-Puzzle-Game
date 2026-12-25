import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../models/models.dart';

enum NetworkState { unknown, online, offline }

/// An error the player can read. [needsInternet] lets the screen show a "turn on internet" message.
class GameException implements Exception {
  GameException(this.message, {this.needsInternet = false});

  final String message;
  final bool needsInternet;

  @override
  String toString() => message;
}

const kNeedInternetPicture =
    "This puzzle's picture is not saved on this phone, and you are offline. "
    'Turn on Wi-Fi or mobile data, then tap Retry. '
    'You can also download puzzles for offline play from the home screen.';

const kNoOfflinePuzzles =
    "You're offline and no puzzle pictures are saved on this phone yet. "
    'Turn on Wi-Fi or mobile data to get a new puzzle, or download puzzles '
    'from the home screen before you go offline.';

/// Turns any error into a sentence the player can act on.
String friendlyError(Object e) {
  if (e is GameException) return e.message;
  if (e is ApiException) return e.message;
  return 'Could not reach the server. Check your internet connection and try again.';
}

/// Where the game gets its data. The website talks to the server only.
/// The phone app plays from local storage and syncs with the server when online.
abstract class GameRepository extends ChangeNotifier {
  /// True on Android and iOS, where puzzles can be played without internet.
  bool get canPlayOffline;

  /// Level, XP and solved count. Null only while the first load is still running.
  Player? get player;

  NetworkState get network;

  /// Finished puzzles waiting to be saved to the server.
  int get pendingCount;

  /// Picture count saved on this phone for offline play.
  int get offlinePuzzleCount;

  bool get syncing;

  /// Loads the player's stats.
  Future<void> refresh();

  /// Sends waiting results to the server and refreshes the stats.
  Future<void> syncNow();

  /// The puzzle the player left unfinished, or null.
  Future<Puzzle?> resumePuzzle();

  /// Starts a new random puzzle. Throws [GameException] when it cannot.
  Future<Puzzle> newPuzzle();

  /// The picture bytes for a puzzle. Throws [GameException] when it cannot.
  Future<Uint8List> imageBytes(Puzzle p);

  /// Saves the board state so the player can continue later.
  Future<void> saveProgress(Puzzle p);

  /// Records a solved puzzle and returns the reward.
  Future<CompletionResult> complete(Puzzle p);

  /// Uses a hint on [p] at [level] (1 or 2). Takes away the hint cost and returns the move to show.
  /// Throws [GameException] when it cannot.
  Future<HintResult> hint(Puzzle p, int level);

  /// Pays for one look at the finished picture of [p]. Costs points every time.
  /// Throws when the points could not be taken; the picture should then stay hidden.
  Future<PeekResult> peek(Puzzle p);

  /// Today's daily challenge status and streak. Needs internet.
  Future<DailyStatus> dailyStatus();

  /// Starts or resumes today's daily challenge. Needs internet.
  Future<Puzzle> dailyPuzzle();

  /// True while hint costs on this phone have not reached the server yet.
  bool get hasUnsyncedHints => false;

  /// Clears the account's stats from this device after logging out.
  Future<void> resetStatsForLogout();

  /// Downloads [count] pictures for offline play. Returns how many were new.
  Future<int> downloadForOffline(int count, {void Function(int done, int total)? onProgress});
}
