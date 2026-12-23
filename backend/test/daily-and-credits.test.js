// Unit tests for the daily challenge rules, hint levels and image credits.
const test = require('node:test');
const assert = require('node:assert/strict');
const { dateKey, previousDateKey, dailyPlan, streakAfterCompletion, effectiveStreak } = require('../src/services/daily');
const { parseCsv, toAttributionMap } = require('../src/services/attribution');
const { computeHint, hintCost } = require('../src/services/puzzle');

test('the daily date is the UTC calendar day', () => {
  assert.equal(dateKey(new Date('2026-12-23T23:59:00Z')), '2026-12-23');
  assert.equal(previousDateKey('2027-01-01'), '2026-12-31');
});

test('the daily picture and shuffle are the same for everyone, and change each day', () => {
  const items = Array.from({ length: 40 }, (_, i) => ({ id: 'id' + i, path: `Images/p${i}.jpg`, url: 'u' }));
  const a = dailyPlan('2026-12-23', items);
  const b = dailyPlan('2026-12-23', [...items].reverse());
  assert.equal(a.item.path, b.item.path);
  assert.deepEqual(a.tiles, b.tiles);
  assert.equal(a.gridSize, 4);
  assert.ok(!a.tiles.every((t, i) => t === i), 'never starts solved');
  assert.notEqual(dailyPlan('2026-12-24', items).item.path, a.item.path);
});

test('finishing today starts or extends the streak, and a missed day resets it', () => {
  const today = '2026-12-23';
  const fresh = streakAfterCompletion({ dailyStreak: 0, bestDailyStreak: 0, lastDailyDate: null }, today);
  assert.deepEqual([fresh.streak, fresh.best], [1, 1]);

  const continued = streakAfterCompletion({ dailyStreak: 4, bestDailyStreak: 4, lastDailyDate: '2026-12-22' }, today);
  assert.deepEqual([continued.streak, continued.best], [5, 5]);

  const missed = streakAfterCompletion({ dailyStreak: 9, bestDailyStreak: 9, lastDailyDate: '2026-12-20' }, today);
  assert.deepEqual([missed.streak, missed.best], [1, 9], 'best is kept after a reset');

  const again = streakAfterCompletion({ dailyStreak: 3, bestDailyStreak: 3, lastDailyDate: today }, today);
  assert.equal(again.streak, 3, 'finishing twice in one day does not add to the streak');
});

test('the streak shown is 0 once a whole day has been missed', () => {
  const today = '2026-12-23';
  assert.equal(effectiveStreak({ dailyStreak: 6, lastDailyDate: today }, today), 6);
  assert.equal(effectiveStreak({ dailyStreak: 6, lastDailyDate: '2026-12-22' }, today), 6, 'yesterday still counts until today ends');
  assert.equal(effectiveStreak({ dailyStreak: 6, lastDailyDate: '2026-12-21' }, today), 0);
});

test('hint levels: level 1 names only the tile, level 2 also names the spot', () => {
  assert.deepEqual(computeHint([1, 0, 2], 1), { fromSlot: 1, toSlot: null });
  assert.deepEqual(computeHint([1, 0, 2], 2), { fromSlot: 1, toSlot: 0 });
  assert.equal(computeHint([0, 1, 2], 2), null);
  assert.equal(hintCost(1), 10);
  assert.equal(hintCost(2), 20);
});

test('credits: quoted commas, escaped quotes and line breaks in fields are read correctly', () => {
  assert.deepEqual(parseCsv('a,"b, ""q""\nx",c\r\n1,2,3'), [
    ['a', 'b, "q"\nx', 'c'],
    ['1', '2', '3'],
  ]);
});

test('credits: only https source links are kept', () => {
  const csv = 'Location,Name,Description,FileName,SourceName,SourceUrl\n' +
    'Here,Lake,Nice,Here-Lake.jpg,Wikipedia,https://en.wikipedia.org/wiki/File:Lake.jpg\n' +
    'There,Hill,Nice,There-Hill.jpg,Blog,javascript:alert(1)\n';
  const m = toAttributionMap(csv);
  assert.deepEqual(m.get('here-lake.jpg'), { title: 'Lake', source: 'Wikipedia', sourceUrl: 'https://en.wikipedia.org/wiki/File:Lake.jpg' });
  assert.equal(m.get('there-hill.jpg').sourceUrl, null);
});
