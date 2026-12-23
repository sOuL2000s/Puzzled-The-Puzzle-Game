const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const config = require('../config');
const Player = require('../models/Player');
const Puzzle = require('../models/Puzzle');
const ScoreEvent = require('../models/ScoreEvent');
const { applyXp } = require('./puzzle');
const { clearRankingCache } = require('./scoring');

const EMAIL_RE = /^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$/;
const GUEST_ID_RE = /^[A-Za-z0-9-]{8,64}$/;

function normaliseEmail(raw) {
  return typeof raw === 'string' ? raw.trim().toLowerCase() : '';
}

function cleanName(raw) {
  return typeof raw === 'string' ? raw.replace(/\s+/g, ' ').trim() : '';
}

// Each check returns an error message for the player, or null when the value is fine.
function validateEmail(email) {
  if (!email) return 'Please enter your email address.';
  if (email.length > 254 || !EMAIL_RE.test(email)) {
    return "That doesn't look like a valid email address. Check for typos, e.g. name@example.com.";
  }
  return null;
}

function validatePassword(password) {
  if (typeof password !== 'string' || password.length === 0) return 'Please choose a password.';
  if (password.length < 8) return 'Your password needs at least 8 characters.';
  if (password.length > 72) return 'Your password can be at most 72 characters.';
  if (!/[A-Za-z]/.test(password) || !/[0-9]/.test(password)) {
    return 'Your password needs at least one letter and one number.';
  }
  return null;
}

function validateName(name) {
  if (name.length > 40) return 'Please keep your name under 40 characters.';
  return null;
}

function isGuestId(id) {
  return typeof id === 'string' && GUEST_ID_RE.test(id);
}

function hashPassword(password) {
  return bcrypt.hash(password, 10);
}

function checkPassword(password, hash) {
  return bcrypt.compare(password, hash);
}

function signToken(userId) {
  return jwt.sign({ sub: String(userId) }, config.jwtSecret, { expiresIn: config.jwtTtl });
}

// Returns the user id inside a valid token. Throws if the token is bad or expired.
function verifyToken(token) {
  const payload = jwt.verify(token, config.jwtSecret);
  return payload.sub;
}

function publicUser(user) {
  return { id: String(user._id), email: user.email, name: user.name || '' };
}

// The one player record that belongs to an account.
function ensureAccountPlayer(userId) {
  return Player.findOneAndUpdate(
    { user: userId },
    { $setOnInsert: { user: userId, playerId: `acct-${userId}` } },
    { upsert: true, new: true }
  );
}

// Rebuilds level, XP and totals from the account's finished puzzles, so the numbers always
// match the puzzle history.
async function recomputeStats(player) {
  const done = await Puzzle.find({ player: player._id, status: 'completed' })
    .select('xpAwarded moves')
    .lean();
  let totalXp = 0;
  let totalMoves = 0;
  for (const p of done) {
    totalXp += p.xpAwarded || 0;
    totalMoves += p.moves || 0;
  }
  player.level = 1;
  player.xp = 0;
  applyXp(player, totalXp);
  player.puzzlesSolved = done.length;
  player.totalMoves = totalMoves;

  const [scoreTotal] = await ScoreEvent.aggregate([
    { $match: { player: player._id } },
    { $group: { _id: null, score: { $sum: '$delta' } } },
  ]);
  player.score = scoreTotal ? scoreTotal.score : 0;
  await player.save();
}

// Moves everything a guest device played (finished and unfinished puzzles) into the account,
// so logging in or signing up never leaves progress behind. Duplicate results are dropped.
async function mergeGuestIntoAccount(accountPlayer, guestId) {
  if (!isGuestId(guestId)) return false;
  const guest = await Player.findOne({ playerId: guestId, user: null });
  if (!guest || String(guest._id) === String(accountPlayer._id)) return false;

  const guestPuzzles = await Puzzle.find({ player: guest._id });
  for (const puzzle of guestPuzzles) {
    puzzle.player = accountPlayer._id;
    try {
      await puzzle.save();
    } catch (err) {
      if (err && err.code === 11000) {
        // The same result is already on the account, so keep that copy and its score.
        await ScoreEvent.deleteMany({ puzzle: puzzle._id });
        await Puzzle.deleteOne({ _id: puzzle._id });
      } else {
        throw err;
      }
    }
  }
  // Points (and hint costs) that the guest earned move with the player.
  await ScoreEvent.updateMany({ player: guest._id }, { $set: { player: accountPlayer._id } });
  // Keep the daily streak from whichever side was played most recently, and the best of both.
  const bestDailyStreak = Math.max(accountPlayer.bestDailyStreak || 0, guest.bestDailyStreak || 0);
  if (guest.lastDailyDate && (!accountPlayer.lastDailyDate || guest.lastDailyDate > accountPlayer.lastDailyDate)) {
    accountPlayer.dailyStreak = guest.dailyStreak || 0;
    accountPlayer.lastDailyDate = guest.lastDailyDate;
  }
  accountPlayer.bestDailyStreak = bestDailyStreak;
  await Player.deleteOne({ _id: guest._id });
  await recomputeStats(accountPlayer);
  clearRankingCache();
  return true;
}

module.exports = {
  normaliseEmail,
  cleanName,
  validateEmail,
  validatePassword,
  validateName,
  isGuestId,
  hashPassword,
  checkPassword,
  signToken,
  verifyToken,
  publicUser,
  ensureAccountPlayer,
  mergeGuestIntoAccount,
  recomputeStats,
};
