// Leaderboard points. A solved puzzle adds its reward; each hint takes HINT_COST points away.
// Every change is stored as a ScoreEvent, so any period (week, month, all time) is a simple sum.
const Player = require('../models/Player');
const User = require('../models/User');
const Puzzle = require('../models/Puzzle');
const ScoreEvent = require('../models/ScoreEvent');
const { hintCost } = require('./puzzle');

const PERIODS = ['week', 'month', 'all'];
const LIST_SIZE = 50;

// The ranking for a period is shared by everyone, so it is worked out once and reused for a short
// while. Any change to scores clears it straight away, so players see their points at once.
const CACHE_MS = 60 * 1000;
const rankingCache = new Map();

function clearRankingCache() {
  rankingCache.clear();
}

function isDuplicateKey(err) {
  return Boolean(err) && err.code === 11000;
}

// Adds the reward for a solved puzzle. Calling it twice for the same puzzle adds it once.
// The caller saves the player afterwards.
async function recordPuzzleScore(player, puzzle, points, when) {
  try {
    await ScoreEvent.create({
      player: player._id,
      puzzle: puzzle._id,
      reason: 'puzzle',
      delta: points,
      elapsedMs: puzzle.elapsedMs || 0,
      createdAt: when || new Date(),
    });
  } catch (err) {
    if (isDuplicateKey(err)) return false;
    throw err;
  }
  player.score = (player.score || 0) + points;
  clearRankingCache();
  return true;
}

// Takes away the cost of one hint used on a server puzzle. Returns the points spent.
// The caller saves the player and the puzzle.
async function recordServerHint(player, puzzle, level, when) {
  const points = hintCost(level);
  await ScoreEvent.create({
    player: player._id,
    puzzle: puzzle._id,
    reason: 'hint',
    hints: 1,
    points,
    delta: -points,
    createdAt: when || new Date(),
  });
  player.score = (player.score || 0) - points;
  clearRankingCache();
  return points;
}

// Sets a phone puzzle's hint total. `points` is the running total spent on that puzzle, so it only
// ever goes up: a repeated or older report changes nothing. Returns 'applied' or 'duplicate'.
// The caller saves the player.
async function recordPhoneHints(player, clientId, hints, points, when) {
  const at = when && when.getTime() <= Date.now() ? when : new Date();
  const existing = await ScoreEvent.findOne({ player: player._id, clientId, reason: 'hint' });
  if (existing && existing.points >= points) return 'duplicate';

  const delta = -points;
  if (existing) {
    player.score = (player.score || 0) + (delta - existing.delta);
    existing.delta = delta;
    existing.points = points;
    existing.hints = hints;
    existing.createdAt = at;
    await existing.save();
  } else {
    await ScoreEvent.create({
      player: player._id,
      clientId,
      reason: 'hint',
      hints,
      points,
      delta,
      createdAt: at,
    });
    player.score = (player.score || 0) + delta;
  }
  clearRankingCache();
  return 'applied';
}

// The first moment of the period, in UTC. `utcOffsetMin` is the player's offset from UTC in minutes
// (India is +330), so weeks start on Monday and months on the 1st in the player's own time.
// Returns null for 'all'.
function periodStart(period, utcOffsetMin = 0, now = new Date()) {
  if (period === 'all') return null;
  const local = new Date(now.getTime() + utcOffsetMin * 60000);
  const y = local.getUTCFullYear();
  const m = local.getUTCMonth();
  const d = local.getUTCDate();
  let startLocal;
  if (period === 'month') {
    startLocal = Date.UTC(y, m, 1);
  } else {
    const daysSinceMonday = (local.getUTCDay() + 6) % 7;
    startLocal = Date.UTC(y, m, d - daysSinceMonday);
  }
  return new Date(startLocal - utcOffsetMin * 60000);
}

// Ranks rows that are already sorted (best first). Players with the same score AND the same total
// solve time share a rank, like a football table: 1, 2, 2, 4. A tie on score alone is still broken
// by time, so those players get different ranks.
function rankRows(rows) {
  let rank = 0;
  let previous = null;
  rows.forEach((row, index) => {
    const sameAsPrevious =
      previous !== null && row.score === previous.score && row.timeMs === previous.timeMs;
    if (!sameAsPrevious) rank = index + 1;
    row.rank = rank;
    previous = row;
  });
  return rows;
}

function displayName(row) {
  const name = (row.name || '').trim();
  return name || `Solver #${String(row.userId).slice(-4)}`;
}

// Everyone's ranked rows for a period, best first. Cached as described above.
async function rankedRows(period, utcOffsetMin, now) {
  const key = `${period}|${utcOffsetMin}`;
  const hit = rankingCache.get(key);
  if (hit && Date.now() - hit.at < CACHE_MS) return hit.rows;
  const rows = await queryRankedRows(period, utcOffsetMin, now);
  rankingCache.set(key, { at: Date.now(), rows });
  return rows;
}

async function queryRankedRows(period, utcOffsetMin, now) {
  const start = periodStart(period, utcOffsetMin, now);
  const match = start ? { createdAt: { $gte: start } } : {};

  const rows = await ScoreEvent.aggregate([
    { $match: match },
    {
      $group: {
        _id: '$player',
        score: { $sum: '$delta' },
        solved: { $sum: { $cond: [{ $eq: ['$reason', 'puzzle'] }, 1, 0] } },
        // Total time spent solving in the period: the tie-breaker (less time ranks higher).
        timeMs: { $sum: { $cond: [{ $eq: ['$reason', 'puzzle'] }, { $ifNull: ['$elapsedMs', 0] }, 0] } },
      },
    },
    {
      $lookup: {
        from: Player.collection.collectionName,
        localField: '_id',
        foreignField: '_id',
        as: 'player',
      },
    },
    { $unwind: '$player' },
    { $match: { 'player.user': { $ne: null } } },
    {
      $lookup: {
        from: User.collection.collectionName,
        localField: 'player.user',
        foreignField: '_id',
        as: 'user',
      },
    },
    { $unwind: '$user' },
    {
      $project: {
        _id: 0,
        playerId: '$_id',
        score: 1,
        solved: 1,
        timeMs: 1,
        name: '$user.name',
        userId: '$user._id',
      },
    },
  ]);

  rows.sort(
    (a, b) =>
      b.score - a.score ||
      a.timeMs - b.timeMs ||
      b.solved - a.solved ||
      displayName(a).localeCompare(displayName(b))
  );
  rankRows(rows);
  return rows;
}

// Leaderboard for one period. Only account holders are ranked; guest devices are left out.
// `onlyPlayerIds` limits the board to those players (used for the friends board). Ranks are then
// worked out among them only.
async function buildLeaderboard({ period, utcOffsetMin = 0, viewerPlayerId, onlyPlayerIds, now = new Date() }) {
  const start = periodStart(period, utcOffsetMin, now);
  let rows = (await rankedRows(period, utcOffsetMin, now)).map((r) => ({ ...r }));
  if (onlyPlayerIds) {
    const allowed = new Set(onlyPlayerIds.map((id) => String(id)));
    rows = rankRows(rows.filter((r) => allowed.has(String(r.playerId))));
  }

  const viewerId = viewerPlayerId ? String(viewerPlayerId) : null;
  const toEntry = (row) => ({
    rank: row.rank,
    userId: String(row.userId),
    name: displayName(row),
    score: row.score,
    solved: row.solved,
    timeMs: row.timeMs,
    isYou: viewerId !== null && String(row.playerId) === viewerId,
  });
  const mine = rows.find((row) => viewerId !== null && String(row.playerId) === viewerId);

  return {
    period,
    startsAt: start ? start.toISOString() : null,
    totalPlayers: rows.length,
    entries: rows.slice(0, LIST_SIZE).map(toEntry),
    you: mine ? toEntry(mine) : null,
  };
}

// Brings older data up to date. Puzzles finished before the leaderboard existed get a score row
// from their finish time, and every player's cached score is set from their rows. Safe to run on
// every start: it only adds what is missing.
async function syncScoreHistory() {
  const scored = new Set(
    (await ScoreEvent.distinct('puzzle', { reason: 'puzzle' })).map((id) => String(id))
  );
  const finished = await Puzzle.find({ status: 'completed' })
    .select('player xpAwarded completedAt elapsedMs')
    .lean();

  let added = 0;
  for (const p of finished) {
    if (scored.has(String(p._id))) continue;
    try {
      await ScoreEvent.create({
        player: p.player,
        puzzle: p._id,
        reason: 'puzzle',
        delta: p.xpAwarded || 0,
        elapsedMs: p.elapsedMs || 0,
        createdAt: p.completedAt || new Date(),
      });
      added++;
    } catch (err) {
      if (!isDuplicateKey(err)) throw err;
    }
  }

  // Rows from before solve times were stored get their time from the puzzle.
  const unfilled = await ScoreEvent.find({ reason: 'puzzle', elapsedMs: null }).select('puzzle').lean();
  if (unfilled.length) {
    const puzzles = await Puzzle.find({ _id: { $in: unfilled.map((u) => u.puzzle) } })
      .select('elapsedMs')
      .lean();
    const timeBy = new Map(puzzles.map((p) => [String(p._id), p.elapsedMs || 0]));
    await ScoreEvent.bulkWrite(
      unfilled.map((u) => ({
        updateOne: {
          filter: { _id: u._id },
          update: { $set: { elapsedMs: timeBy.get(String(u.puzzle)) || 0 } },
        },
      }))
    );
  }

  const totals = await ScoreEvent.aggregate([
    { $group: { _id: '$player', score: { $sum: '$delta' } } },
  ]);
  if (totals.length) {
    await Player.bulkWrite(
      totals.map((t) => ({
        updateOne: { filter: { _id: t._id }, update: { $set: { score: t.score } } },
      }))
    );
  }
  // Players with no rows at all should show 0.
  await Player.updateMany(
    { _id: { $nin: totals.map((t) => t._id) }, score: { $ne: 0 } },
    { $set: { score: 0 } }
  );
  return added;
}

module.exports = {
  PERIODS,
  recordPuzzleScore,
  recordServerHint,
  recordPhoneHints,
  periodStart,
  rankRows,
  buildLeaderboard,
  clearRankingCache,
  displayName,
  syncScoreHistory,
};
