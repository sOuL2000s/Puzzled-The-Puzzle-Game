// Badges earned by a player. Each one is worked out from the player's own records, so nothing has
// to be stored. Clean solve and speed use the server's own puzzle records, which phone results do not
// always carry, so those two are only counted for puzzles played on the website.
const Puzzle = require('../models/Puzzle');

const BADGES = [
  { id: 'first', title: 'First solve', description: 'Solve your first puzzle' },
  { id: 'clean', title: 'Clean solve', description: 'Solve a puzzle without a hint or a peek' },
  { id: 'speed', title: 'Speedster', description: 'Solve a 3×3 puzzle in under a minute' },
  { id: 'big', title: 'Big board', description: 'Solve a 6×6 puzzle or bigger' },
  { id: 'week', title: 'Seven-day streak', description: 'Finish the daily challenge 7 days in a row' },
  { id: 'century', title: 'Centurion', description: 'Solve 100 puzzles' },
  { id: 'level10', title: 'Level 10', description: 'Reach level 10' },
];

async function badgesFor(player) {
  const online = { player: player._id, status: 'completed', synced: { $ne: true } };
  const [clean, speed, big] = await Promise.all([
    Puzzle.exists({ ...online, hintsUsed: 0 }),
    Puzzle.exists({ ...online, gridSize: 3, elapsedMs: { $lt: 60000 } }),
    Puzzle.exists({ ...online, gridSize: { $gte: 6 } }),
  ]);
  const earned = {
    first: (player.puzzlesSolved || 0) >= 1,
    clean: Boolean(clean),
    speed: Boolean(speed),
    big: Boolean(big),
    week: (player.bestDailyStreak || 0) >= 7,
    century: (player.puzzlesSolved || 0) >= 100,
    level10: (player.level || 1) >= 10,
  };
  return BADGES.map((b) => ({ ...b, earned: earned[b.id] === true }));
}

module.exports = { BADGES, badgesFor };
