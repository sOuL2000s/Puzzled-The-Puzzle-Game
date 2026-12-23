const router = require('express').Router();
const { requireAccount } = require('../middleware/player');
const { PERIODS, buildLeaderboard } = require('../services/scoring');

// The offset is in minutes from UTC (India is +330). Keep it within the real range of time zones.
function clampOffset(raw) {
  const n = Math.round(Number(raw));
  if (!Number.isFinite(n)) return 0;
  return Math.min(Math.max(n, -840), 840);
}

// GET /api/leaderboard?period=week|month|all&utcOffset=330
// Only account holders can see the leaderboard, and only account holders are ranked on it.
router.get('/', requireAccount, async (req, res, next) => {
  try {
    const period = PERIODS.includes(req.query.period) ? req.query.period : 'week';
    const board = await buildLeaderboard({
      period,
      utcOffsetMin: clampOffset(req.query.utcOffset),
      viewerPlayerId: req.player._id,
    });
    res.json(board);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
