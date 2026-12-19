// Game rules: grid size per level, shuffling, validation, XP and level-ups.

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
  };
}

module.exports = {
  gridSizeForLevel,
  xpForLevel,
  isSolved,
  isValidPermutation,
  shuffledTiles,
  computeReward,
  applyXp,
  publicPlayer,
};
