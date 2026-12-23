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
const { recordPuzzleScore, recordPhoneHints } = require('../services/scoring');

// Phones send finished puzzles in small batches so each request stays well under the body limit.
const MAX_ITEMS = 50;
const IMAGE_PREFIX = 'https://raw.githubusercontent.com/';
const MAX_ELAPSED_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_HINTS = 1000;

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

// Checks one hint report: "this puzzle has had N hints in total, last one at this time".
// Returns a clean object, or null if it is not valid.
function parseHint(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const { clientId, count, at } = raw;
  if (typeof clientId !== 'string' || clientId.length < 1 || clientId.length > 64) return null;
  const n = Number(count);
  if (!Number.isInteger(n) || n < 1 || n > MAX_HINTS) return null;
  let when = new Date(at);
  if (Number.isNaN(when.getTime())) when = new Date();
  return { clientId, count: n, at: when };
}

// POST /api/sync
// Body: {
//   completions: [ { clientId, imageId, imageUrl, gridSize, tiles, moves, elapsedMs, completedAt } ],
//   hints:       [ { clientId, count, at } ]   // hint totals for phone puzzles, sent once per change
// }
// Sending empty lists just returns the player's current stats.
router.post('/', requirePlayer, async (req, res, next) => {
  try {
    const body = req.body || {};
    const list = Array.isArray(body.completions) ? body.completions : [];
    const hintList = Array.isArray(body.hints) ? body.hints : [];
    if (list.length > MAX_ITEMS || hintList.length > MAX_ITEMS) {
      return res.status(400).json({ error: `Send at most ${MAX_ITEMS} results at a time` });
    }

    const player = await Player.findById(req.player._id);
    let applied = 0;
    let duplicates = 0;
    let rejected = 0;

    // Hints first, so the score is right before any new solves are added.
    for (const raw of hintList) {
      const hint = parseHint(raw);
      if (!hint) {
        rejected++;
        continue;
      }
      await recordPhoneHints(player, hint.clientId, hint.count, hint.at);
    }
    await player.save();

    for (const raw of list) {
      const item = parseItem(raw);
      if (!item) {
        rejected++;
        continue;
      }

      const xp = computeReward(item.gridSize, item.elapsedMs);
      let doc;
      try {
        // Create the record first. The unique index stops the same result being counted twice,
        // even if two requests race each other.
        doc = await Puzzle.create({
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
      await recordPuzzleScore(player, doc, xp, item.completedAt);
      await player.save();
      applied++;
    }

    await player.save();
    res.json({ player: publicPlayer(player), applied, duplicates, rejected });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
