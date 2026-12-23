const router = require('express').Router();
const { requireAccount } = require('../middleware/player');
const Player = require('../models/Player');
const { PERIODS, buildLeaderboard } = require('../services/scoring');
const { friendUserIds } = require('../services/friends');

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
    // scope=friends: only you and your accepted friends.
    let onlyPlayerIds;
    if (req.query.scope === 'friends') {
      const friends = await friendUserIds(req.user.id);
      const players = await Player.find({ user: { $in: [req.user.id, ...friends] } }).select('_id').lean();
      onlyPlayerIds = players.map((p) => p._id);
    }
    const board = await buildLeaderboard({
      period,
      utcOffsetMin: clampOffset(req.query.utcOffset),
      viewerPlayerId: req.player._id,
      onlyPlayerIds,
    });
    board.scope = onlyPlayerIds ? 'friends' : 'everyone';
    res.json(board);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
