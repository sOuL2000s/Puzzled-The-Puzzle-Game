const router = require('express').Router();
const mongoose = require('mongoose');
const User = require('../models/User');
const Player = require('../models/Player');
const Friendship = require('../models/Friendship');
const { requireAccount } = require('../middleware/player');
const { ensureFriendCode, normaliseCode, findBetween, relationBetween } = require('../services/friends');
const { displayName } = require('../services/scoring');

router.use(requireAccount);

const CODE_LENGTH = 8;

// The people in a list, with their level and score (guests are never friends, so each has a player).
async function summarise(userIds) {
  if (!userIds.length) return new Map();
  const [users, players] = await Promise.all([
    User.find({ _id: { $in: userIds } }).select('name').lean(),
    Player.find({ user: { $in: userIds } }).select('user level score').lean(),
  ]);
  const playerBy = new Map(players.map((p) => [String(p.user), p]));
  return new Map(
    users.map((u) => {
      const p = playerBy.get(String(u._id)) || {};
      return [String(u._id), { id: String(u._id), name: displayName({ name: u.name, userId: u._id }), level: p.level || 1, score: p.score || 0 }];
    })
  );
}

// GET /api/friends - my code, my friends, and requests waiting either way
router.get('/', async (req, res, next) => {
  try {
    const me = req.user.id;
    const [code, accepted, incoming, outgoing] = await Promise.all([
      ensureFriendCode(me),
      Friendship.find({ status: 'accepted', $or: [{ requester: me }, { addressee: me }] }).lean(),
      Friendship.find({ addressee: me, status: 'pending' }).lean(),
      Friendship.find({ requester: me, status: 'pending' }).lean(),
    ]);
    const friendIds = accepted.map((r) => (String(r.requester) === String(me) ? r.addressee : r.requester));
    const people = await summarise([...friendIds, ...incoming.map((r) => r.requester), ...outgoing.map((r) => r.addressee)]);
    const pick = (ids) => ids.map((id) => people.get(String(id))).filter(Boolean);
    res.json({
      code,
      friends: pick(friendIds).sort((a, b) => b.score - a.score),
      incoming: pick(incoming.map((r) => r.requester)),
      outgoing: pick(outgoing.map((r) => r.addressee)),
    });
  } catch (err) {
    next(err);
  }
});

// POST /api/friends/request  { code }  or  { userId }  - ask someone (by friend code, or from their profile)
router.post('/request', async (req, res, next) => {
  try {
    const me = req.user.id;
    const body = req.body || {};
    let target;
    if (typeof body.userId === 'string' && mongoose.isValidObjectId(body.userId)) {
      target = await User.findById(body.userId).select('_id');
      if (!target) return res.status(404).json({ error: 'That player could not be found.' });
    } else {
      const code = normaliseCode(body.code);
      if (code.length !== CODE_LENGTH) {
        return res.status(400).json({ error: 'Friend codes have 8 letters or numbers.' });
      }
      target = await User.findOne({ friendCode: code }).select('_id');
      if (!target) return res.status(404).json({ error: 'No account has that friend code. Check it and try again.' });
    }
    if (String(target._id) === String(me)) return res.status(400).json({ error: "That's your own code!" });

    const relation = await relationBetween(me, target._id);
    if (relation === 'friend') return res.status(409).json({ error: 'You are already friends.' });
    if (relation === 'outgoing') return res.status(409).json({ error: 'You have already sent a request to this player.' });
    if (relation === 'incoming') {
      // They asked first, so asking back means yes.
      await Friendship.updateOne({ requester: target._id, addressee: me }, { $set: { status: 'accepted' } });
      return res.json({ status: 'accepted' });
    }
    await Friendship.create({ requester: me, addressee: target._id, status: 'pending' });
    res.status(201).json({ status: 'pending' });
  } catch (err) {
    if (err && err.code === 11000) return res.status(409).json({ error: 'A request between you already exists.' });
    next(err);
  }
});

// POST /api/friends/:userId/accept - say yes to a request
router.post('/:userId/accept', async (req, res, next) => {
  try {
    if (!mongoose.isValidObjectId(req.params.userId)) return res.status(400).json({ error: 'Invalid player id' });
    const row = await Friendship.findOneAndUpdate(
      { requester: req.params.userId, addressee: req.user.id, status: 'pending' },
      { $set: { status: 'accepted' } },
      { new: true }
    );
    if (!row) return res.status(404).json({ error: 'No pending request from this player.' });
    res.json({ status: 'accepted' });
  } catch (err) {
    next(err);
  }
});

// DELETE /api/friends/:userId - remove a friend, decline a request, or cancel one you sent
router.delete('/:userId', async (req, res, next) => {
  try {
    if (!mongoose.isValidObjectId(req.params.userId)) return res.status(400).json({ error: 'Invalid player id' });
    const row = await findBetween(req.user.id, req.params.userId);
    if (row) await Friendship.deleteOne({ _id: row._id });
    res.json({ ok: true });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
