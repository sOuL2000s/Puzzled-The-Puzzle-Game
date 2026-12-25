import 'dart:math' as math;

import 'models/models.dart';

// These rules mirror backend/src/services/puzzle.js. The server re-checks every
// finished puzzle it receives, so the phone's copy only needs to match for play.

int gridSizeForLevel(int level) => math.min(3 + (level - 1) ~/ 2, 8);

int xpForLevel(int level) => 100 * level;

bool isSolved(List<int> tiles) {
  for (var i = 0; i < tiles.length; i++) {
    if (tiles[i] != i) return false;
  }
  return true;
}

/// Random arrangement of the pieces that is never already solved.
List<int> shuffledTiles(int gridSize, math.Random rng) {
  final total = gridSize * gridSize;
  final tiles = List<int>.generate(total, (i) => i);
  do {
    for (var i = total - 1; i > 0; i--) {
      final j = rng.nextInt(i + 1);
      final tmp = tiles[i];
      tiles[i] = tiles[j];
      tiles[j] = tmp;
    }
  } while (isSolved(tiles));
  return tiles;
}

/// Points taken away for each hint. Level 1 marks the tile to move; level 2 also shows where it goes.
/// Keep in step with HINT_COSTS in backend/src/services/puzzle.js.
const Map<int, int> kHintCosts = {1: 10, 2: 20};

int hintCost(int level) => kHintCosts[level] ?? 0;

/// Points taken away each time the player looks at the finished picture.
/// Keep in step with PEEK_COST in backend/src/services/puzzle.js.
const int kPeekCost = 5;

/// One move that puts a tile in its place: the tile at [fromSlot] goes to [toSlot].
class HintMove {
  const HintMove(this.fromSlot, this.toSlot);

  final int fromSlot;
  final int toSlot;
}

/// Names one tile that is out of place. Returns null when the board is solved.
/// Same rule as the server, so a phone hint and a website hint match.
HintMove? hintFor(List<int> tiles) {
  for (var slot = 0; slot < tiles.length; slot++) {
    if (tiles[slot] != slot) {
      return HintMove(tiles.indexOf(slot), slot);
    }
  }
  return null;
}

int computeReward(int gridSize, int elapsedMs) {
  final base = gridSize * gridSize * 10;
  final speedBonus = math.max(0, 120 - elapsedMs ~/ 1000);
  return base + speedBonus;
}

class LevelUp {
  LevelUp(this.player, this.levelsGained);

  final Player player;
  final int levelsGained;
}

/// Adds XP, levelling up as needed. Surplus XP carries over.
LevelUp applyXp(Player p, int amount) {
  var level = p.level;
  var xp = p.xp + amount;
  var gained = 0;
  while (xp >= xpForLevel(level)) {
    xp -= xpForLevel(level);
    level += 1;
    gained += 1;
  }
  return LevelUp(p.copyWith(level: level, xp: xp), gained);
}
