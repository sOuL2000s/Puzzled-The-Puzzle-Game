const router = require('express').Router();
const mongoose = require('mongoose');
const Puzzle = require('../models/Puzzle');
const Player = require('../models/Player');
const { requirePlayer } = require('../middleware/player');
const { pickRandomImage } = require('../services/github');
const {
  gridSizeForLevel,
  shuffledTiles,
  isSolved,
  isValidPermutation,
  computeReward,
  computeHint,
  applyXp,
  publicPlayer,
  HINT_COST,
} = require('../services/puzzle');
const { recordPuzzleScore, recordServerHint } = require('../services/scoring');

router.use(requirePlayer);

const toDto = (p) => ({
  id: p._id.toString(),
  imageId: p.imageId,
  imageUrl: p.imageUrl,
  level: p.level,
  gridSize: p.gridSize,
  tiles: p.tiles,
  moves: p.moves,
  elapsedMs: p.elapsedMs,
  hintsUsed: p.hintsUsed || 0,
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

// GET /api/puzzles/current - resume the in-progress puzzle, if any
router.get('/current', async (req, res, next) => {
  try {
    const p = await Puzzle.findOne({ player: req.player._id, status: 'in_progress' }).sort({
      createdAt: -1,
    });
    if (!p) return res.status(404).json({ error: 'No puzzle in progress' });
    res.json(toDto(p));
  } catch (err) {
    next(err);
  }
});

// POST /api/puzzles - start a new puzzle (abandons any in-progress one)
router.post('/', async (req, res, next) => {
  try {
    await Puzzle.updateMany(
      { player: req.player._id, status: 'in_progress' },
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

// POST /api/puzzles/:id/complete - verify the solve, award XP, level up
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

    p.tiles = tiles;
    p.moves = Math.max(0, Math.floor(moves || 0));
    p.elapsedMs = Math.max(p.elapsedMs, Math.floor(elapsedMs || 0));

    const xp = computeReward(p.gridSize, p.elapsedMs);
    const player = await Player.findById(req.player._id);
    const levelsGained = applyXp(player, xp);
    player.puzzlesSolved += 1;
    player.totalMoves += p.moves;

    p.status = 'completed';
    p.completedAt = new Date();
    p.xpAwarded = xp;

    await recordPuzzleScore(player, p, xp, p.completedAt);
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

// POST /api/puzzles/:id/hint - point at one tile that is out of place, and take points away.
// The phone sends the current board, as with autosave, so the hint matches what the player sees.
router.post('/:id/hint', async (req, res, next) => {
  try {
    const p = await findInProgress(req, res);
    if (!p) return;
    const { tiles, moves, elapsedMs } = req.body;
    if (!isValidPermutation(tiles, p.gridSize * p.gridSize)) {
      return res.status(400).json({ error: 'Invalid tile state' });
    }
    const hint = computeHint(tiles);
    if (!hint) {
      return res.status(400).json({ error: 'This puzzle is already solved' });
    }

    p.tiles = tiles;
    p.moves = Math.max(0, Math.floor(moves || 0));
    p.elapsedMs = Math.max(p.elapsedMs, Math.floor(elapsedMs || 0));
    p.hintsUsed += 1;

    const player = await Player.findById(req.player._id);
    await p.save();
    await recordServerHint(player, p, 1);
    await player.save();

    res.json({
      hint,
      hintsUsed: p.hintsUsed,
      hintCost: HINT_COST,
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
