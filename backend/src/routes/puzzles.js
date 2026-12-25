const router = require('express').Router();
const mongoose = require('mongoose');
const Puzzle = require('../models/Puzzle');
const Player = require('../models/Player');
const { requirePlayer } = require('../middleware/player');
const { pickRandomImage } = require('../services/github');
const { attributionFor } = require('../services/attribution');
const {
  gridSizeForLevel,
  shuffledTiles,
  isSolved,
  isValidPermutation,
  computeReward,
  computeHint,
  hintCost,
  PEEK_COST,
  applyXp,
  publicPlayer,
} = require('../services/puzzle');
const { recordPuzzleScore, recordServerHint } = require('../services/scoring');
const { dateKey, streakAfterCompletion } = require('../services/daily');

router.use(requirePlayer);

// A little slack for the clock and for the time it takes the result to arrive.
const CLOCK_SLACK_MS = 5000;

const toDto = (p) => ({
  id: p._id.toString(),
  imageId: p.imageId,
  imageUrl: p.imageUrl,
  attribution: p.attribution || null,
  level: p.level,
  gridSize: p.gridSize,
  tiles: p.tiles,
  moves: p.moves,
  elapsedMs: p.elapsedMs,
  hintsUsed: p.hintsUsed || 0,
  hintPoints: p.hintPoints || 0,
  dailyDate: p.dailyDate || null,
  status: p.status,
  xpAwarded: p.xpAwarded,
  completedAt: p.completedAt,
});

// Loads the player's puzzle only if it belongs to them and is still in progress.
async function findInProgress(req, res) {
  if (!mongoose.isValidObjectId(req.params.id)) {
    res.status(400).json({ error: 'Invalid puzzle id' });
    return null;
  }
  const p = await Puzzle.findOne({
    _id: req.params.id,
    player: req.player._id,
    status: 'in_progress',
  });
  if (!p) {
    res.status(404).json({ error: 'Puzzle not found or already finished' });
    return null;
  }
  return p;
}

// GET /api/puzzles/current - resume the in-progress random puzzle, if any (daily ones have their own route)
router.get('/current', async (req, res, next) => {
  try {
    const p = await Puzzle.findOne({
      player: req.player._id,
      status: 'in_progress',
      dailyDate: null,
    }).sort({ createdAt: -1 });
    if (!p) return res.status(404).json({ error: 'No puzzle in progress' });
    res.json(toDto(p));
  } catch (err) {
    next(err);
  }
});

// POST /api/puzzles - start a new random puzzle (abandons any in-progress random one)
router.post('/', async (req, res, next) => {
  try {
    await Puzzle.updateMany(
      { player: req.player._id, status: 'in_progress', dailyDate: null },
      { $set: { status: 'abandoned' } }
    );

    const recent = await Puzzle.find({ player: req.player._id })
      .select('imageId')
      .sort({ createdAt: -1 })
      .limit(500)
      .lean();
    const seen = new Set(recent.map((d) => d.imageId));

    const img = await pickRandomImage(seen);
    const gridSize = gridSizeForLevel(req.player.level);

    const p = await Puzzle.create({
      player: req.player._id,
      imageId: img.id,
      imagePath: img.path,
      imageUrl: img.url,
      attribution: await attributionFor(img.path),
      level: req.player.level,
      gridSize,
      tiles: shuffledTiles(gridSize),
    });
    res.status(201).json(toDto(p));
  } catch (err) {
    next(err);
  }
});

// PUT /api/puzzles/:id/progress - autosave the current tile state
router.put('/:id/progress', async (req, res, next) => {
  try {
    const p = await findInProgress(req, res);
    if (!p) return;
    const { tiles, moves, elapsedMs } = req.body;
    if (!isValidPermutation(tiles, p.gridSize * p.gridSize)) {
      return res.status(400).json({ error: 'Invalid tile state' });
    }
    p.tiles = tiles;
    p.moves = Math.max(0, Math.floor(moves || 0));
    p.elapsedMs = Math.max(p.elapsedMs, Math.floor(elapsedMs || 0));
    await p.save();
    res.json(toDto(p));
  } catch (err) {
    next(err);
  }
});

// POST /api/puzzles/:id/complete - verify the solve, award points and XP, update the daily streak
router.post('/:id/complete', async (req, res, next) => {
  try {
    const p = await findInProgress(req, res);
    if (!p) return;
    const { tiles, moves, elapsedMs } = req.body;
    if (!isValidPermutation(tiles, p.gridSize * p.gridSize)) {
      return res.status(400).json({ error: 'Invalid tile state' });
    }
    if (!isSolved(tiles)) {
      return res.status(400).json({ error: 'Puzzle is not solved yet' });
    }

    const now = new Date();
    p.tiles = tiles;
    p.moves = Math.max(0, Math.floor(moves || 0));
    // Time can not run faster than the clock: the speed bonus is capped at the real time since the
    // puzzle was started (plus a small allowance for clock differences).
    const reported = Math.max(p.elapsedMs, Math.floor(Number(elapsedMs) || 0));
    const realMs = now.getTime() - p.createdAt.getTime() + CLOCK_SLACK_MS;
    p.elapsedMs = Math.max(0, Math.min(reported, realMs));

    const xp = computeReward(p.gridSize, p.elapsedMs);
    const player = await Player.findById(req.player._id);
    const levelsGained = applyXp(player, xp);
    player.puzzlesSolved += 1;
    player.totalMoves += p.moves;

    p.status = 'completed';
    p.completedAt = now;
    p.xpAwarded = xp;

    // The daily challenge also keeps the streak going.
    const today = dateKey(now);
    if (p.dailyDate && p.dailyDate === today) {
      const next = streakAfterCompletion(player, today);
      player.dailyStreak = next.streak;
      player.bestDailyStreak = next.best;
      player.lastDailyDate = next.last;
    }

    await recordPuzzleScore(player, p, xp, now);
    await Promise.all([p.save(), player.save()]);

    res.json({
      puzzle: toDto(p),
      xpAwarded: xp,
      levelsGained,
      player: publicPlayer(player),
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/puzzles/:id/hint - point at a tile that is out of place. Level 1 marks the tile to move;
// level 2 also shows where it goes. Each costs points, taken straight away.
// The phone sends the current board, as with autosave, so the hint matches what the player sees.
router.post('/:id/hint', async (req, res, next) => {
  try {
    const p = await findInProgress(req, res);
    if (!p) return;
    const { tiles, moves, elapsedMs } = req.body;
    if (!isValidPermutation(tiles, p.gridSize * p.gridSize)) {
      return res.status(400).json({ error: 'Invalid tile state' });
    }
    const level = req.body.level === 1 ? 1 : 2;
    const hint = computeHint(tiles, level);
    if (!hint) {
      return res.status(400).json({ error: 'This puzzle is already solved' });
    }

    p.tiles = tiles;
    p.moves = Math.max(0, Math.floor(moves || 0));
    p.elapsedMs = Math.max(p.elapsedMs, Math.floor(Number(elapsedMs) || 0));
    p.hintsUsed += 1;

    const player = await Player.findById(req.player._id);
    const cost = hintCost(level);
    p.hintPoints = (p.hintPoints || 0) + cost;
    await p.save();
    await recordServerHint(player, p, cost);
    await player.save();

    res.json({
      hint,
      level,
      cost,
      hintsUsed: p.hintsUsed,
      hintPoints: p.hintPoints,
      score: player.score,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/puzzles/:id/peek - pay to look at the finished picture. Costs points every time, and
// counts towards the puzzle's hint totals.
router.post('/:id/peek', async (req, res, next) => {
  try {
    const p = await findInProgress(req, res);
    if (!p) return;

    const player = await Player.findById(req.player._id);
    p.hintsUsed = (p.hintsUsed || 0) + 1;
    p.hintPoints = (p.hintPoints || 0) + PEEK_COST;
    await p.save();
    await recordServerHint(player, p, PEEK_COST);
    await player.save();

    res.json({
      cost: PEEK_COST,
      hintsUsed: p.hintsUsed,
      hintPoints: p.hintPoints,
      score: player.score,
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/puzzles/history - recently completed puzzles
router.get('/history', async (req, res, next) => {
  try {
    const docs = await Puzzle.find({ player: req.player._id, status: 'completed' })
      .sort({ completedAt: -1 })
      .limit(50)
      .select('-tiles');
    res.json(docs.map(toDto));
  } catch (err) {
    next(err);
  }
});

module.exports = router;
