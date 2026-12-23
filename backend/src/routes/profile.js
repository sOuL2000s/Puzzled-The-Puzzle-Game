const router = require('express').Router();
const mongoose = require('mongoose');
const User = require('../models/User');
const Player = require('../models/Player');
const { requireAccount } = require('../middleware/player');
const auth = require('../services/auth');
const { relationBetween } = require('../services/friends');
const { badgesFor } = require('../services/badges');
const { displayName, clearRankingCache } = require('../services/scoring');

router.use(requireAccount);

// Public profile: the name, level, totals and badges. Never the email address.
async function profileFor(userId, viewerId) {
  const user = await User.findById(userId).select('name createdAt').lean();
  if (!user) return null;
  const player = await Player.findOne({ user: userId }).lean();
  const stats = player || {};
  const relation = await relationBetween(viewerId, userId);
  return {
    id: String(user._id),
    name: displayName({ name: user.name, userId: user._id }),
    level: stats.level || 1,
    puzzlesSolved: stats.puzzlesSolved || 0,
    score: stats.score || 0,
    bestDailyStreak: stats.bestDailyStreak || 0,
    joinedAt: user.createdAt,
    relation,
    badges: player ? await badgesFor(player) : [],
  };
}

// GET /api/profile/me - your own profile
router.get('/me', async (req, res, next) => {
  try {
    res.json(await profileFor(req.user.id, req.user.id));
  } catch (err) {
    next(err);
  }
});

// PATCH /api/profile/me  { name } - change the name shown to friends and on the leaderboard
router.patch('/me', async (req, res, next) => {
  try {
    const name = auth.cleanName(req.body && req.body.name);
    const problem = auth.validateName(name);
    if (problem) return res.status(400).json({ error: problem });
    await User.updateOne({ _id: req.user.id }, { $set: { name } });
    // Boards store names, so drop the cached ranking so the new name shows at once.
    clearRankingCache();
    res.json(await profileFor(req.user.id, req.user.id));
  } catch (err) {
    next(err);
  }
});

// GET /api/profile/:userId - another account's public profile
router.get('/:userId', async (req, res, next) => {
  try {
    if (!mongoose.isValidObjectId(req.params.userId)) return res.status(400).json({ error: 'Invalid player id' });
    const profile = await profileFor(req.params.userId, req.user.id);
    if (!profile) return res.status(404).json({ error: 'Player not found' });
    res.json(profile);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
