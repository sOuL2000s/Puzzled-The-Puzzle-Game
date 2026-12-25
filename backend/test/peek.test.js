// The peek route, with the database replaced by plain objects. Run with: npm test (in backend/).
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Puzzle = require('../src/models/Puzzle');
const Player = require('../src/models/Player');
const ScoreEvent = require('../src/models/ScoreEvent');
const router = require('../src/routes/puzzles');
const { PEEK_COST } = require('../src/services/puzzle');

const ID = '0123456789abcdef01234567';

// Runs the route's own handler, after the sign-in step.
async function peek({ puzzle, player }) {
  const events = [];
  Puzzle.findOne = async () => puzzle;
  Player.findById = async () => player;
  ScoreEvent.create = async (row) => events.push(row);
  const layer = router.stack.find((l) => l.route && l.route.path === '/:id/peek');
  const out = { status: 200 };
  const res = {
    status(code) { out.status = code; return this; },
    json(body) { out.body = body; return this; },
  };
  await layer.route.stack[0].handle({ params: { id: ID }, player: { _id: 'me' }, body: {} }, res, (err) => { throw err; });
  return { ...out, events };
}

test('every peek takes 5 points and is added to the hint totals', async () => {
  const puzzle = { _id: ID, hintsUsed: 1, hintPoints: 10, save: async () => {} };
  const player = { _id: 'me', score: 7, save: async () => {} };

  const first = await peek({ puzzle, player });
  assert.deepEqual(first.body, { cost: 5, hintsUsed: 2, hintPoints: 15, score: 2 });
  assert.equal(first.events.length, 1);
  assert.equal(first.events[0].delta, -5);
  assert.equal(first.events[0].reason, 'hint');

  const second = await peek({ puzzle, player });
  assert.deepEqual(second.body, { cost: 5, hintsUsed: 3, hintPoints: 20, score: -3 });
});

test('a finished or unknown puzzle cannot be peeked at, and costs nothing', async () => {
  const player = { _id: 'me', score: 7, save: async () => {} };
  const r = await peek({ puzzle: null, player });
  assert.equal(r.status, 404);
  assert.equal(player.score, 7);
  assert.equal(r.events.length, 0);
});

test('the app shows the same peek price as the server charges', () => {
  const rules = fs.readFileSync(path.join(__dirname, '../../app/lib/game_rules.dart'), 'utf8');
  assert.equal(Number(/kPeekCost = (\d+)/.exec(rules)[1]), PEEK_COST);
});
