import 'package:shared_preferences/shared_preferences.dart';

import '../session.dart';

/// The outcome of comparing a finished puzzle with the player's best time.
class BestTime {
  const BestTime({required this.bestMs, required this.beaten});

  /// The best time for this board size, including the puzzle just finished.
  final int bestMs;

  /// True when the puzzle just finished was faster than an earlier best.
  final bool beaten;
}

/// The player's fastest solve for each board size. Kept on this device only, one set per account.
class BestTimes {
  BestTimes._();

  static String _key(int gridSize) {
    final session = Session.current;
    return 'best_time_${session.email ?? session.guestId}_$gridSize';
  }

  static Future<BestTime> record(int gridSize, int elapsedMs) async {
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getInt(_key(gridSize));
    if (before != null && before <= elapsedMs) return BestTime(bestMs: before, beaten: false);
    await prefs.setInt(_key(gridSize), elapsedMs);
    return BestTime(bestMs: elapsedMs, beaten: before != null);
  }
}
