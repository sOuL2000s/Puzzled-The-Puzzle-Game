// The daily challenge: one picture and one shuffle for everyone, changing at midnight UTC.
// The plan is worked out from the date alone, so every player gets the same puzzle that day.

const DAILY_GRID = 4;

// 'YYYY-MM-DD' in UTC for the given moment.
function dateKey(now = new Date()) {
  return now.toISOString().slice(0, 10);
}

function previousDateKey(key) {
  const d = new Date(`${key}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

// FNV-1a: a small, stable hash of a string to a 32-bit number.
function hash32(text) {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return h >>> 0;
}

// mulberry32: a small seeded random generator, so the same seed always gives the same sequence.
function seededRandom(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// The picture and the starting tiles for a given date. `items` is the image catalog.
// Items are sorted by path first, so the choice does not depend on the order GitHub lists them in.
function dailyPlan(key, items) {
  if (!items.length) throw new Error('No images available for the daily challenge');
  const sorted = items.slice().sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0));
  const item = sorted[hash32(`image:${key}`) % sorted.length];

  const total = DAILY_GRID * DAILY_GRID;
  const rand = seededRandom(hash32(`tiles:${key}`));
  let tiles;
  do {
    tiles = [...Array(total).keys()];
    for (let i = total - 1; i > 0; i--) {
      const j = Math.floor(rand() * (i + 1));
      [tiles[i], tiles[j]] = [tiles[j], tiles[i]];
    }
  } while (tiles.every((t, i) => t === i));

  return { item, gridSize: DAILY_GRID, tiles };
}

// Streak after finishing today's challenge. Finishing again on the same day changes nothing.
function streakAfterCompletion(player, today) {
  if (player.lastDailyDate === today) {
    return { streak: player.dailyStreak || 0, best: player.bestDailyStreak || 0, last: today };
  }
  const continues = player.lastDailyDate === previousDateKey(today);
  const streak = continues ? (player.dailyStreak || 0) + 1 : 1;
  return { streak, best: Math.max(player.bestDailyStreak || 0, streak), last: today };
}

// The streak a player should see today. It is 0 once a whole day has been missed.
function effectiveStreak(player, today) {
  const last = player.lastDailyDate;
  if (last === today || last === previousDateKey(today)) return player.dailyStreak || 0;
  return 0;
}

module.exports = {
  DAILY_GRID,
  dateKey,
  previousDateKey,
  hash32,
  seededRandom,
  dailyPlan,
  streakAfterCompletion,
  effectiveStreak,
};
