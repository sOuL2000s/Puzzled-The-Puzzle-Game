const mongoose = require('mongoose');

const playerSchema = new mongoose.Schema(
  {
    playerId: { type: String, required: true, unique: true, index: true },
    level: { type: Number, default: 1 },
    xp: { type: Number, default: 0 },
    puzzlesSolved: { type: Number, default: 0 },
    // Leaderboard points: solved puzzles add their reward, hints take points away.
    // Always equal to the sum of this player's ScoreEvents (see services/scoring.js).
    score: { type: Number, default: 0 },
    totalMoves: { type: Number, default: 0 },
    // Set for logged-in accounts. Each account has exactly one player record.
    user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', default: null },
  },
  { timestamps: true }
);

playerSchema.index(
  { user: 1 },
  { unique: true, partialFilterExpression: { user: { $type: 'objectId' } } }
);

module.exports = mongoose.model('Player', playerSchema);
