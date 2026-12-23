// Unit tests for the leaderboard and hint rules. Run with: npm test (in backend/).
const test = require('node:test');
const assert = require('node:assert/strict');
const { periodStart, rankRows } = require('../src/services/scoring');
const { computeHint } = require('../src/services/puzzle');

test('a hint names a misplaced tile and the slot it belongs in', () => {
  assert.deepEqual(computeHint([1, 0, 2]), { fromSlot: 1, toSlot: 0 });
  assert.deepEqual(computeHint([2, 0, 1]), { fromSlot: 1, toSlot: 0 });
  assert.equal(computeHint([0, 1, 2]), null);
});

test('swapping the hinted slots puts that tile in place', () => {
  const tiles = [2, 0, 1, 3, 4];
  const { fromSlot, toSlot } = computeHint(tiles);
  const after = [...tiles];
  [after[fromSlot], after[toSlot]] = [after[toSlot], after[fromSlot]];
  assert.equal(after[toSlot], toSlot);
});

test('weeks start on Monday in the player\'s own time zone', () => {
  // Wednesday 23 Dec 2026, 10:00 UTC is 15:30 in India, so the week began Monday 21 Dec, 00:00 IST.
  assert.equal(periodStart('week', 330, new Date('2026-12-23T10:00:00Z')).toISOString(), '2026-12-20T18:30:00.000Z');
  // Sunday 27 Dec 23:00 UTC is still the week that began Monday 21 Dec in UTC.
  assert.equal(periodStart('week', 0, new Date('2026-12-27T23:00:00Z')).toISOString(), '2026-12-21T00:00:00.000Z');
});

test('months start on the 1st in the player\'s own time zone', () => {
  // 1 Dec 02:00 UTC is 30 Nov 18:30 UTC in India's time, which is still November.
  assert.equal(periodStart('month', 330, new Date('2026-12-01T02:00:00Z')).toISOString(), '2026-11-30T18:30:00.000Z');
});

test('all time has no start date', () => {
  assert.equal(periodStart('all', 0), null);
});

test('players with the same score and the same total time share a rank', () => {
  const ranks = rankRows([
    { score: 50, timeMs: 1 },
    { score: 40, timeMs: 5 },
    { score: 40, timeMs: 5 },
    { score: 10, timeMs: 1 },
  ]).map((r) => r.rank);
  assert.deepEqual(ranks, [1, 2, 2, 4]);
});

test('a tie on score is not a tie on rank when the total times differ', () => {
  const ranks = rankRows([
    { score: 40, timeMs: 90000 },
    { score: 40, timeMs: 60000 },
  ]).map((r) => r.rank);
  assert.deepEqual(ranks, [1, 2], 'the faster total time is ahead');
});
