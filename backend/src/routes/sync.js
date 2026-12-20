const router = require('express').Router();
const Puzzle = require('../models/Puzzle');
const Player = require('../models/Player');
const { requirePlayer } = require('../middleware/player');
const {
  isValidPermutation,
  isSolved,
  computeReward,
  applyXp,
  publicPlayer,
} = require('../services/puzzle');

// Phones send finished puzzles in small batches so each request stays well under the body limit.
const MAX_ITEMS = 50;
const IMAGE_PREFIX = 'https://raw.githubusercontent.com/';
const MAX_ELAPSED_MS = 7 * 24 * 60 * 60 * 1000;

// Checks one offline result. Returns a clean object, or null if it is not a real solve.
function parseItem(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const { clientId, imageId, imageUrl, gridSize, tiles, moves, elapsedMs, completedAt } = raw;

  if (typeof clientId !== 'string' || clientId.length < 1 || clientId.length > 64) return null;
  if (typeof imageId !== 'string' || imageId.length < 1 || imageId.length > 64) return null;
  if (typeof imageUrl !== 'string' || imageUrl.length > 500 || !imageUrl.startsWith(IMAGE_PREFIX)) {
    return null;
  }
  if (!Number.isInteger(gridSize) || gridSize < 3 || gridSize > 8) return null;
  if (!isValidPermutation(tiles, gridSize * gridSize) || !isSolved(tiles)) return null;

  const moveCount = Math.floor(Number(moves));
  const elapsed = Math.floor(Number(elapsedMs));
  if (!Number.isFinite(moveCount) || moveCount < 0) return null;
  if (!Number.isFinite(elapsed) || elapsed < 0 || elapsed > MAX_ELAPSED_MS) return null;

  let done = new Date(completedAt);
  if (Number.isNaN(done.getTime())) done = new Date();

  return {
    clientId,
    imageId,
    imageUrl,
    gridSize,
    tiles,
    moves: moveCount,
    elapsedMs: elapsed,
    completedAt: done,
  };
}

// POST /api/sync
// Body: { completions: [ { clientId, imageId, imageUrl, gridSize, tiles, moves, elapsedMs, completedAt } ] }
// Sending an empty list just returns the player's current stats.
router.post('/', requirePlayer, async (req, res, next) => {
  try {
    const list = req.body && Array.isArray(req.body.completions) ? req.body.completions : [];
    if (list.length > MAX_ITEMS) {
      return res.status(400).json({ error: `Send at most ${MAX_ITEMS} results at a time` });
    }

    const player = await Player.findById(req.player._id);
    let applied = 0;
    let duplicates = 0;
    let rejected = 0;

    for (const raw of list) {
      const item = parseItem(raw);
      if (!item) {
        rejected++;
        continue;
      }

      const xp = computeReward(item.gridSize, item.elapsedMs);
      try {
        // Create the record first. The unique index stops the same result being counted twice,
        // even if two requests race each other.
        await Puzzle.create({
          player: player._id,
          clientId: item.clientId,
          imageId: item.imageId,
          imageUrl: item.imageUrl,
          level: player.level,
          gridSize: item.gridSize,
          tiles: item.tiles,
          moves: item.moves,
          elapsedMs: item.elapsedMs,
          status: 'completed',
          xpAwarded: xp,
          completedAt: item.completedAt,
        });
      } catch (err) {
        if (err && err.code === 11000) {
          duplicates++;
          continue;
        }
        throw err;
      }

      applyXp(player, xp);
      player.puzzlesSolved += 1;
      player.totalMoves += item.moves;
      await player.save();
      applied++;
    }

    res.json({ player: publicPlayer(player), applied, duplicates, rejected });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
