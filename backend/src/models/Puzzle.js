const mongoose = require('mongoose');

// One document per puzzle. The image itself is NOT stored; we keep its
// reference (git blob sha + path + raw URL) and the puzzle's tile state.
const puzzleSchema = new mongoose.Schema(
  {
    player: { type: mongoose.Schema.Types.ObjectId, ref: 'Player', required: true, index: true },
    imageId: { type: String, required: true }, // git blob sha from the image repo
    imagePath: { type: String },
    imageUrl: { type: String, required: true },
    level: { type: Number, required: true },
    gridSize: { type: Number, required: true },
    // tiles[slot] = index of the piece currently sitting in that slot
    tiles: { type: [Number], required: true },
    moves: { type: Number, default: 0 },
    hintsUsed: { type: Number, default: 0 }, // hints and peeks
    hintPoints: { type: Number, default: 0 }, // total points spent on hints and peeks for this puzzle
    // Set for the daily challenge: the UTC date (YYYY-MM-DD). Only one per player per day.
    dailyDate: { type: String },
    // Where the picture comes from, shown under the board. Null when unknown.
    attribution: { type: mongoose.Schema.Types.Mixed, default: null },
    elapsedMs: { type: Number, default: 0 },
    status: {
      type: String,
      enum: ['in_progress', 'completed', 'abandoned'],
      default: 'in_progress',
      index: true,
    },
    xpAwarded: { type: Number, default: 0 },
    completedAt: { type: Date },
    // Set for puzzles finished offline on a phone. The phone's own id makes
    // re-sending the same result harmless (it is only counted once).
    clientId: { type: String },
    // True for results that came from a phone's offline queue (counted against the daily sync limit).
    synced: { type: Boolean, default: false },
  },
  { timestamps: true }
);

puzzleSchema.index({ player: 1, status: 1 });
puzzleSchema.index({ player: 1, imageId: 1 });
puzzleSchema.index(
  { player: 1, dailyDate: 1 },
  { unique: true, partialFilterExpression: { dailyDate: { $type: 'string' } } }
);
puzzleSchema.index(
  { player: 1, clientId: 1 },
  { unique: true, partialFilterExpression: { clientId: { $type: 'string' } } }
);

module.exports = mongoose.model('Puzzle', puzzleSchema);
