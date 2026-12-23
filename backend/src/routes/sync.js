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
  MIN_MS_PER_MOVE,
  HINT_COSTS,
} = require('../services/puzzle');
const { recordPuzzleScore, recordPhoneHints } = require('../services/scoring');

// Phones send finished puzzles in small batches so each request stays well under the body limit.
const MAX_ITEMS = 50;
const IMAGE_PREFIX = 'https://raw.githubusercontent.com/';
const MAX_ELAPSED_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_HINTS = 1000;
const MAX_HINT_POINTS = 1000 * Math.max(...Object.values(HINT_COSTS));

// Phones may count at most this many finished puzzles in any 24 hours. Honest players rarely reach it.
const MAX_SYNCED_PER_DAY = 30;
// And at most this many points from phone results in any 24 hours (a 3x3 solve is worth up to ~210).
const MAX_SYNCED_POINTS_PER_DAY = 3000;
const DAY_MS = 24 * 60 * 60 * 1000;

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
  if (!Number.isFinite(moveCount) || moveCount < 1) return null;
  if (!Number.isFinite(elapsed) || elapsed < 0 || elapsed > MAX_ELAPSED_MS) return null;
  // A solve needs at least one swap per move, each taking a human-possible amount of time.
  if (elapsed < moveCount * MIN_MS_PER_MOVE) return null;

  // The phone's clock is not trusted, so a finish time in the future is treated as now.
  let done = new Date(completedAt);
  if (Number.isNaN(done.getTime()) || done.getTime() > Date.now()) done = new Date();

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

// Checks one hint report: the phone's puzzle has had `hints` hints costing `points` in total.
function parseHint(raw) {
  if (!raw || typeof raw !== 'object') return null;
  const { clientId, hints, points } = raw;
  if (typeof clientId !== 'string' || clientId.length < 1 || clientId.length > 64) return null;
  const count = Number(hints);
  const cost = Number(points);
  if (!Number.isInteger(count) || count < 1 || count > MAX_HINTS) return null;
  if (!Number.isInteger(cost) || cost < 1 || cost > MAX_HINT_POINTS) return null;
  return { clientId, hints: count, points: cost };
}

// POST /api/sync
// Body: {
//   completions: [ { clientId, imageId, imageUrl, gridSize, tiles, moves, elapsedMs, completedAt } ],
//   hints:       [ { clientId, hints, points } ]   // running hint totals for phone puzzles
// }
// Points are dated when the server receives them. Sending empty lists just returns the stats.
router.post('/', requirePlayer, async (req, res, next) => {
  try {
    const body = req.body || {};
    const list = Array.isArray(body.completions) ? body.completions : [];
    const hintList = Array.isArray(body.hints) ? body.hints : [];
    if (list.length > MAX_ITEMS || hintList.length > MAX_ITEMS) {
      return res.status(400).json({ error: `Send at most ${MAX_ITEMS} results at a time` });
    }

    const player = await Player.findById(req.player._id);
    const now = new Date();
    let applied = 0;
    let duplicates = 0;
    let rejected = 0;

    // Phone puzzles counted in the last 24 hours, so a flood of fake results is capped.
    const dayStart = new Date(now.getTime() - DAY_MS);
    const [recent] = await Puzzle.aggregate([
      {
        $match: {
          player: player._id,
          synced: true,
          status: 'completed',
          createdAt: { $gte: dayStart },
        },
      },
      { $group: { _id: null, count: { $sum: 1 }, points: { $sum: '$xpAwarded' } } },
    ]);
    let syncedToday = recent ? recent.count : 0;
    let pointsToday = recent ? recent.points : 0;

    // Hints first, so the score is right before any new solves are added.
    for (const raw of hintList) {
      const hint = parseHint(raw);
      if (!hint) {
        rejected++;
        continue;
      }
      await recordPhoneHints(player, hint.clientId, hint.hints, hint.points, now);
    }
    await player.save();

    for (const raw of list) {
      const item = parseItem(raw);
      const xp = item ? computeReward(item.gridSize, item.elapsedMs) : 0;
      if (!item || syncedToday >= MAX_SYNCED_PER_DAY || pointsToday + xp > MAX_SYNCED_POINTS_PER_DAY) {
        rejected++;
        continue;
      }
      let doc;
      try {
        // Create the record first. The unique index stops the same result being counted twice,
        // even if two requests race each other.
        doc = await Puzzle.create({
          player: player._id,
          clientId: item.clientId,
          synced: true,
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
      await recordPuzzleScore(player, doc, xp, now);
      await player.save();
      syncedToday++;
      pointsToday += xp;
      applied++;
    }

    await player.save();
    res.json({ player: publicPlayer(player), applied, duplicates, rejected });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
