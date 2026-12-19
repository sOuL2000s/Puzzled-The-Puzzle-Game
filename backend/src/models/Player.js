const mongoose = require('mongoose');

const playerSchema = new mongoose.Schema(
  {
    playerId: { type: String, required: true, unique: true, index: true },
    level: { type: Number, default: 1 },
    xp: { type: Number, default: 0 },
    puzzlesSolved: { type: Number, default: 0 },
    totalMoves: { type: Number, default: 0 },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Player', playerSchema);
