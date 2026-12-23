const mongoose = require('mongoose');

// A friendship between two accounts. A request is 'pending' until the other person accepts it.
// Only one row exists per pair of accounts, whichever way the request went.
const friendshipSchema = new mongoose.Schema(
  {
    requester: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    addressee: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    status: { type: String, enum: ['pending', 'accepted'], default: 'pending' },
  },
  { timestamps: true }
);

friendshipSchema.index({ requester: 1, addressee: 1 }, { unique: true });
friendshipSchema.index({ addressee: 1, status: 1 });
friendshipSchema.index({ requester: 1, status: 1 });

module.exports = mongoose.model('Friendship', friendshipSchema);
