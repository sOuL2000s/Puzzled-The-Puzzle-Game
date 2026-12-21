const router = require('express').Router();
const User = require('../models/User');
const Player = require('../models/Player');
const { requireAccount } = require('../middleware/player');
const auth = require('../services/auth');
const { publicPlayer } = require('../services/puzzle');

// Brute-force protection: after 10 wrong passwords for one email, block that email for 15 minutes.
const MAX_FAILURES = 10;
const WINDOW_MS = 15 * 60 * 1000;
const failures = new Map();

function isBlocked(key) {
  const entry = failures.get(key);
  if (!entry) return false;
  if (Date.now() - entry.first > WINDOW_MS) {
    failures.delete(key);
    return false;
  }
  return entry.count >= MAX_FAILURES;
}

function recordFailure(key) {
  const entry = failures.get(key);
  if (!entry || Date.now() - entry.first > WINDOW_MS) {
    failures.set(key, { count: 1, first: Date.now() });
  } else {
    entry.count += 1;
  }
}

// POST /api/auth/signup  { email, password, name?, playerId? }
// playerId is this device's guest id. Any progress made as a guest moves into the new account.
router.post('/signup', async (req, res, next) => {
  try {
    const body = req.body || {};
    const email = auth.normaliseEmail(body.email);
    const name = auth.cleanName(body.name);
    const problem =
      auth.validateEmail(email) || auth.validatePassword(body.password) || auth.validateName(name);
    if (problem) return res.status(400).json({ error: problem });

    if (await User.exists({ email })) {
      return res.status(409).json({
        error: 'An account with this email already exists. Try logging in instead.',
      });
    }

    let user;
    try {
      user = await User.create({
        email,
        name,
        passwordHash: await auth.hashPassword(body.password),
      });
    } catch (err) {
      if (err && err.code === 11000) {
        return res.status(409).json({ error: 'An account with this email already exists.' });
      }
      throw err;
    }

    const account = await auth.ensureAccountPlayer(user._id);
    await auth.mergeGuestIntoAccount(account, body.playerId);
    const player = await Player.findById(account._id);

    res.status(201).json({
      token: auth.signToken(user._id),
      user: auth.publicUser(user),
      player: publicPlayer(player),
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/auth/login  { email, password, playerId? }
router.post('/login', async (req, res, next) => {
  try {
    const body = req.body || {};
    const email = auth.normaliseEmail(body.email);
    const password = typeof body.password === 'string' ? body.password : '';
    if (!email || !password) {
      return res.status(400).json({ error: 'Enter your email and password.' });
    }
    if (isBlocked(email)) {
      return res.status(429).json({
        error: 'Too many failed attempts. Wait 15 minutes, then try again.',
      });
    }

    const user = await User.findOne({ email });
    const ok = user && (await auth.checkPassword(password, user.passwordHash));
    if (!ok) {
      recordFailure(email);
      return res.status(401).json({ error: 'That email and password do not match an account.' });
    }
    failures.delete(email);

    user.lastLoginAt = new Date();
    await user.save();

    const account = await auth.ensureAccountPlayer(user._id);
    await auth.mergeGuestIntoAccount(account, body.playerId);
    const player = await Player.findById(account._id);

    res.json({
      token: auth.signToken(user._id),
      user: auth.publicUser(user),
      player: publicPlayer(player),
    });
  } catch (err) {
    next(err);
  }
});

// GET /api/auth/me - who is logged in, and their stats. Used to restore a session on startup.
router.get('/me', requireAccount, async (req, res, next) => {
  try {
    const user = await User.findById(req.user.id);
    if (!user) return res.status(401).json({ error: 'Please log in again.' });
    res.json({ user: auth.publicUser(user), player: publicPlayer(req.player) });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
