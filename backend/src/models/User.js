const mongoose = require('mongoose');

const userSchema = new mongoose.Schema(
  {
    email: { type: String, required: true, unique: true, lowercase: true, trim: true },
    name: { type: String, default: '' },
    passwordHash: { type: String, required: true },
    lastLoginAt: { type: Date },
    // A short code others type in to add this account as a friend. Given out lazily.
    // Left unset (not null) until first needed, so the unique index only covers real codes.
    friendCode: { type: String },
  },
  { timestamps: true }
);

userSchema.index({ friendCode: 1 }, { unique: true, sparse: true });

module.exports = mongoose.model('User', userSchema);
