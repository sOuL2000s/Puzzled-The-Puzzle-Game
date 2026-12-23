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
    hintsUsed: { type: Number, default: 0 },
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
  },
  { timestamps: true }
);

puzzleSchema.index({ player: 1, status: 1 });
puzzleSchema.index({ player: 1, imageId: 1 });
puzzleSchema.index(
  { player: 1, clientId: 1 },
  { unique: true, partialFilterExpression: { clientId: { $type: 'string' } } }
);

module.exports = mongoose.model('Puzzle', puzzleSchema);
