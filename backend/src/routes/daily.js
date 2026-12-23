const router = require('express').Router();
const Puzzle = require('../models/Puzzle');
const { requirePlayer } = require('../middleware/player');
const { loadCatalog } = require('../services/github');
const { attributionFor } = require('../services/attribution');
const { dateKey, dailyPlan, effectiveStreak } = require('../services/daily');

router.use(requirePlayer);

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
  dailyDate: p.dailyDate,
  status: p.status,
  xpAwarded: p.xpAwarded,
  completedAt: p.completedAt,
});

// GET /api/daily - today's challenge for this player, and their streak
router.get('/', async (req, res, next) => {
  try {
    const today = dateKey();
    const p = await Puzzle.findOne({ player: req.player._id, dailyDate: today });
    const status = p && p.status === 'completed' ? 'completed' : p && p.status === 'in_progress' ? 'in_progress' : 'none';
    res.json({
      date: today,
      status,
      streak: effectiveStreak(req.player, today),
      bestStreak: req.player.bestDailyStreak || 0,
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/daily/start - start today's challenge, or carry on with it. One per player per day.
router.post('/start', async (req, res, next) => {
  try {
    const today = dateKey();
    const existing = await Puzzle.findOne({ player: req.player._id, dailyDate: today });
    if (existing) {
      if (existing.status === 'completed') {
        return res.status(409).json({ error: "You have already finished today's challenge. Come back tomorrow!" });
      }
      return res.json(toDto(existing));
    }

    const plan = dailyPlan(today, await loadCatalog());
    try {
      const p = await Puzzle.create({
        player: req.player._id,
        dailyDate: today,
        imageId: plan.item.id,
        imagePath: plan.item.path,
        imageUrl: plan.item.url,
        attribution: await attributionFor(plan.item.path),
        level: req.player.level,
        gridSize: plan.gridSize,
        tiles: plan.tiles,
      });
      res.status(201).json(toDto(p));
    } catch (err) {
      // Two requests at once: the unique index keeps one, so hand back the one that was saved.
      if (err && err.code === 11000) {
        const saved = await Puzzle.findOne({ player: req.player._id, dailyDate: today });
        return res.json(toDto(saved));
      }
      throw err;
    }
  } catch (err) {
    next(err);
  }
});

module.exports = router;
