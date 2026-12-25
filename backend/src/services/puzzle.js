// Game rules: grid size per level, shuffling, validation, XP, level-ups, hints and scores.

const { dateKey, effectiveStreak } = require('./daily');

// Points taken away for each hint. Level 1 only marks the tile to move; level 2 also shows where it goes.
// Keep in step with kHintCosts in app/lib/game_rules.dart.
const HINT_COSTS = { 1: 10, 2: 20 };

// Points taken away each time the player looks at the finished picture.
// Keep in step with kPeekCost in app/lib/game_rules.dart.
const PEEK_COST = 5;

function hintCost(level) {
  return HINT_COSTS[level] || 0;
}

// Anti-cheat limits for results sent from phones. They make faking scores harder, not impossible.
const MIN_MS_PER_MOVE = 300; // no one swaps tiles faster than this, on average

function gridSizeForLevel(level) {
  return Math.min(3 + Math.floor((level - 1) / 2), 8);
}

function xpForLevel(level) {
  return 100 * level;
}

function isSolved(tiles) {
  return tiles.every((t, i) => t === i);
}

function isValidPermutation(tiles, total) {
  if (!Array.isArray(tiles) || tiles.length !== total) return false;
  const seen = new Array(total).fill(false);
  for (const t of tiles) {
    if (!Number.isInteger(t) || t < 0 || t >= total || seen[t]) return false;
    seen[t] = true;
  }
  return true;
}

// Swap-based puzzle: any arrangement is solvable, so we only avoid starting solved.
function shuffledTiles(gridSize) {
  const total = gridSize * gridSize;
  const tiles = [...Array(total).keys()];
  do {
    for (let i = total - 1; i > 0; i--) {
      const j = Math.floor(Math.random() * (i + 1));
      [tiles[i], tiles[j]] = [tiles[j], tiles[i]];
    }
  } while (isSolved(tiles));
  return tiles;
}

// A hint names one tile that is out of place: move the tile at fromSlot onto toSlot to fix it.
// Level 1 returns only fromSlot. Returns null when the board is already solved.
function computeHint(tiles, level = 2) {
  const toSlot = tiles.findIndex((t, i) => t !== i);
  if (toSlot === -1) return null;
  const fromSlot = tiles.indexOf(toSlot);
  return level === 1 ? { fromSlot, toSlot: null } : { fromSlot, toSlot };
}

function computeReward(gridSize, elapsedMs) {
  const base = gridSize * gridSize * 10;
  const speedBonus = Math.max(0, 120 - Math.floor(elapsedMs / 1000));
  return base + speedBonus;
}

// Adds XP to the player, levelling up as needed. Returns number of levels gained.
function applyXp(player, amount) {
  player.xp += amount;
  let levelsGained = 0;
  while (player.xp >= xpForLevel(player.level)) {
    player.xp -= xpForLevel(player.level);
    player.level += 1;
    levelsGained += 1;
  }
  return levelsGained;
}

function publicPlayer(p) {
  return {
    level: p.level,
    xp: p.xp,
    nextLevelXp: xpForLevel(p.level),
    puzzlesSolved: p.puzzlesSolved,
    totalMoves: p.totalMoves,
    score: p.score || 0,
    dailyStreak: effectiveStreak(p, dateKey()),
  };
}

module.exports = {
  gridSizeForLevel,
  xpForLevel,
  isSolved,
  isValidPermutation,
  shuffledTiles,
  computeReward,
  computeHint,
  hintCost,
  HINT_COSTS,
  PEEK_COST,
  MIN_MS_PER_MOVE,
  applyXp,
  publicPlayer,
};
