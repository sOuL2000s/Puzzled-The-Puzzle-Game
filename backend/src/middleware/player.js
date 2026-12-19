const Player = require('../models/Player');

const ID_RE = /^[A-Za-z0-9-]{8,64}$/;

// Identifies the anonymous player by the X-Player-Id header and upserts their record.
// Replace with real auth (e.g. JWT / OAuth) when you add accounts.
async function requirePlayer(req, res, next) {
  const playerId = req.header('X-Player-Id');
  if (!playerId || !ID_RE.test(playerId)) {
    return res.status(400).json({ error: 'Missing or invalid X-Player-Id header' });
  }
  try {
    req.player = await Player.findOneAndUpdate(
      { playerId },
      { $setOnInsert: { playerId } },
      { upsert: true, new: true }
    );
    next();
  } catch (err) {
    next(err);
  }
}

module.exports = { requirePlayer };
