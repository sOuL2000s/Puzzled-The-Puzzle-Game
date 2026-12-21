const router = require('express').Router();
const Puzzle = require('../models/Puzzle');
const { requirePlayer } = require('../middleware/player');
const { publicPlayer } = require('../services/puzzle');

const MAX_EXPORT = 5000;

// GET /api/account/export
// A backup file of every finished puzzle. It uses the same format as /api/sync, so importing it
// on any device (or into any account) adds the puzzles and counts each one only once.
router.get('/export', requirePlayer, async (req, res, next) => {
  try {
    // Older results that were finished on the website have no clientId yet. Give them one,
    // so re-importing the backup never counts them twice.
    const missing = await Puzzle.find({
      player: req.player._id,
      status: 'completed',
      clientId: null,
    });
    for (const p of missing) {
      p.clientId = String(p._id);
      await p.save();
    }

    const docs = await Puzzle.find({ player: req.player._id, status: 'completed' })
      .sort({ completedAt: 1 })
      .limit(MAX_EXPORT)
      .lean();

    const completions = docs.map((p) => ({
      clientId: p.clientId,
      imageId: p.imageId,
      imageUrl: p.imageUrl,
      gridSize: p.gridSize,
      tiles: p.tiles,
      moves: p.moves,
      elapsedMs: p.elapsedMs,
      completedAt: p.completedAt,
    }));

    res.json({
      format: 'puzzled-backup',
      version: 1,
      exportedAt: new Date().toISOString(),
      player: publicPlayer(req.player),
      completions,
    });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
