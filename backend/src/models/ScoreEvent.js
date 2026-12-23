const mongoose = require('mongoose');

// One row per change to a player's score. A solved puzzle adds points and a hint takes some away.
// Keeping rows (instead of only a running total) lets the leaderboard add up any period:
// this week, this month, or all time.
const scoreEventSchema = new mongoose.Schema({
  player: { type: mongoose.Schema.Types.ObjectId, ref: 'Player', required: true, index: true },
  reason: { type: String, enum: ['puzzle', 'hint'], required: true },
  // Set for puzzles played on the server (website) and for synced phone puzzles.
  puzzle: { type: mongoose.Schema.Types.ObjectId, ref: 'Puzzle' },
  // Set for hints reported by a phone. The phone's puzzle id makes re-sending the same hints harmless.
  clientId: { type: String },
  hints: { type: Number, default: 0 }, // how many hints this row covers
  points: { type: Number, default: 0 }, // hint points this row covers (positive number)
  delta: { type: Number, required: true }, // points added (+) or taken away (-)
  // For a solved puzzle: how long it took, in ms. Breaks ties on the leaderboard. Null = not yet filled in.
  elapsedMs: { type: Number, default: null },
  createdAt: { type: Date, default: Date.now },
});

scoreEventSchema.index({ createdAt: 1, player: 1 });
// A solved puzzle scores once, even if the same result is sent twice.
scoreEventSchema.index(
  { puzzle: 1, reason: 1 },
  { unique: true, partialFilterExpression: { reason: 'puzzle' } }
);
// A phone's hints are stored once per puzzle and updated in place when more are reported.
scoreEventSchema.index(
  { player: 1, clientId: 1 },
  { unique: true, partialFilterExpression: { reason: 'hint', clientId: { $type: 'string' } } }
);

module.exports = mongoose.model('ScoreEvent', scoreEventSchema);
