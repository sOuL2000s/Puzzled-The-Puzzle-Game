// Friends: short codes to add someone, requests that must be accepted, and the lists that follow.
const crypto = require('crypto');
const User = require('../models/User');
const Friendship = require('../models/Friendship');

// No easy-to-confuse characters (0/O, 1/I/L), so codes can be read out loud or typed.
const CODE_CHARS = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const CODE_LENGTH = 8;

function newCode() {
  let code = '';
  for (let i = 0; i < CODE_LENGTH; i++) {
    code += CODE_CHARS[crypto.randomInt(CODE_CHARS.length)];
  }
  return code;
}

// Returns this account's friend code, creating one the first time it is needed.
async function ensureFriendCode(userId) {
  const existing = await User.findById(userId).select('friendCode');
  if (existing && existing.friendCode) return existing.friendCode;
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = newCode();
    try {
      const updated = await User.findOneAndUpdate(
        { _id: userId, friendCode: null },
        { $set: { friendCode: code } },
        { new: true }
      );
      if (updated) return updated.friendCode;
      // Another request set a code first, so use that one.
      const again = await User.findById(userId).select('friendCode');
      if (again && again.friendCode) return again.friendCode;
    } catch (err) {
      if (!(err && err.code === 11000)) throw err; // code clash: try another
    }
  }
  throw new Error('Could not create a friend code');
}

function normaliseCode(raw) {
  return typeof raw === 'string' ? raw.replace(/[\s-]/g, '').toUpperCase() : '';
}

function findBetween(a, b) {
  return Friendship.findOne({
    $or: [
      { requester: a, addressee: b },
      { requester: b, addressee: a },
    ],
  });
}

// How `otherId` relates to `meId`: self, friend, incoming (they asked me), outgoing (I asked them), none.
async function relationBetween(meId, otherId) {
  if (String(meId) === String(otherId)) return 'self';
  const row = await findBetween(meId, otherId);
  if (!row) return 'none';
  if (row.status === 'accepted') return 'friend';
  return String(row.requester) === String(meId) ? 'outgoing' : 'incoming';
}

// Account ids of everyone who is an accepted friend of this account.
async function friendUserIds(userId) {
  const rows = await Friendship.find({
    status: 'accepted',
    $or: [{ requester: userId }, { addressee: userId }],
  }).lean();
  return rows.map((r) => (String(r.requester) === String(userId) ? r.addressee : r.requester));
}

module.exports = {
  ensureFriendCode,
  normaliseCode,
  findBetween,
  relationBetween,
  friendUserIds,
};
