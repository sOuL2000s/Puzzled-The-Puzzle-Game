const path = require('path');
const fs = require('fs');
const express = require('express');
const cors = require('cors');
const mongoose = require('mongoose');
const config = require('./config');
const { connectDb } = require('./db');
const { startKeepAlive } = require('./keepAlive');
const playersRouter = require('./routes/players');
const puzzlesRouter = require('./routes/puzzles');
const syncRouter = require('./routes/sync');
const imagesRouter = require('./routes/images');
const authRouter = require('./routes/auth');
const accountRouter = require('./routes/account');
const leaderboardRouter = require('./routes/leaderboard');
const dailyRouter = require('./routes/daily');
const friendsRouter = require('./routes/friends');
const profileRouter = require('./routes/profile');
const { syncScoreHistory } = require('./services/scoring');

const { rateLimit, byPlayerOrIp } = require('./middleware/rateLimit');

const app = express();
// Render puts the app behind one proxy. Trust it, so each visitor's own IP address is used for limits.
app.set('trust proxy', 1);
app.use(cors());
app.use(express.json({ limit: '100kb' }));

// Reports whether the database is connected, so clients can wait for a fully working API.
app.get('/api/health', (req, res) =>
  res.json({ ok: true, db: mongoose.connection.readyState === 1 })
);
// Limits stop abuse and password guessing. Ordinary play stays far below them.
app.use(
  '/api/auth',
  rateLimit({ windowMs: 60 * 1000, max: 60, message: 'Too many sign-in attempts. Please wait a minute.' })
);
app.use('/api/sync', rateLimit({ windowMs: 60 * 1000, max: 30, keyOf: byPlayerOrIp }));
app.use('/api/puzzles', rateLimit({ windowMs: 60 * 1000, max: 240, keyOf: byPlayerOrIp }));
app.use('/api/me', playersRouter);
app.use('/api/puzzles', puzzlesRouter);
app.use('/api/sync', syncRouter);
app.use('/api/images', imagesRouter);
app.use('/api/auth', authRouter);
app.use('/api/account', accountRouter);
app.use('/api/leaderboard', leaderboardRouter);
app.use('/api/daily', dailyRouter);
app.use('/api/friends', friendsRouter);
app.use('/api/profile', profileRouter);

// Website: serve the Flutter web build from the same origin if it exists.
const webDir = path.resolve(__dirname, '..', config.webDir);
if (fs.existsSync(webDir)) {
  app.use(express.static(webDir));
}

app.use('/api', (req, res) => res.status(404).json({ error: 'Not found' }));

// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  console.error(err);
  res.status(err.status || 500).json({ error: err.message || 'Server error' });
});

if (!config.jwtSecretIsSet) {
  console.warn('JWT_SECRET is not set. Logins will reset on every restart. Set JWT_SECRET in your hosting settings.');
}

connectDb()
  .then(async () => {
    // Fills in leaderboard points for puzzles finished before the leaderboard existed.
    try {
      const added = await syncScoreHistory();
      if (added) console.log(`Added leaderboard points for ${added} earlier puzzle(s)`);
    } catch (err) {
      console.error('Could not update leaderboard history:', err);
    }
    app.listen(config.port, () => {
      console.log(`Puzzled API on http://localhost:${config.port}`);
      startKeepAlive();
    });
  })
  .catch((err) => {
    console.error('Failed to start:', err);
    process.exit(1);
  });
