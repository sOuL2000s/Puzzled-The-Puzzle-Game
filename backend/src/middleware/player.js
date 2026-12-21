const Player = require('../models/Player');
const auth = require('../services/auth');

const ID_RE = /^[A-Za-z0-9-]{8,64}$/;

// Works out whose data a request is about:
//  - "Authorization: Bearer <token>" means a logged-in account (the account's player record).
//  - Otherwise "X-Player-Id" identifies a guest device, as before.
async function requirePlayer(req, res, next) {
  const authHeader = req.header('Authorization') || '';
  try {
    if (authHeader.startsWith('Bearer ')) {
      let userId;
      try {
        userId = auth.verifyToken(authHeader.slice(7).trim());
      } catch (_) {
        return res.status(401).json({ error: 'Your session has expired. Please log in again.' });
      }
      req.user = { id: userId };
      req.player = await auth.ensureAccountPlayer(userId);
      return next();
    }

    const playerId = req.header('X-Player-Id');
    if (!playerId || !ID_RE.test(playerId)) {
      return res.status(400).json({ error: 'Missing or invalid X-Player-Id header' });
    }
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

// Only for routes that need a real account.
function requireAccount(req, res, next) {
  const authHeader = req.header('Authorization') || '';
  if (!authHeader.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Please log in to continue.' });
  }
  return requirePlayer(req, res, (err) => {
    if (err) return next(err);
    if (!req.user) return res.status(401).json({ error: 'Please log in to continue.' });
    next();
  });
}

module.exports = { requirePlayer, requireAccount };
