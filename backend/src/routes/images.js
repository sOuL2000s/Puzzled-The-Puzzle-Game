const router = require('express').Router();
const { loadCatalog } = require('../services/github');
const { attributionFor } = require('../services/attribution');

const MAX_SAMPLE = 50;

// GET /api/images/sample?count=10
// Returns random picture references (id, path, url). The picture bytes come straight from GitHub,
// and the app stores them on the phone so puzzles can be played offline.
router.get('/sample', async (req, res, next) => {
  try {
    const parsed = parseInt(req.query.count, 10);
    const count = Math.min(MAX_SAMPLE, Math.max(1, Number.isFinite(parsed) ? parsed : 10));

    const items = await loadCatalog();
    const pool = items.slice();
    // Partial Fisher-Yates shuffle: only the first `count` positions are needed.
    const take = Math.min(count, pool.length);
    for (let i = 0; i < take; i++) {
      const j = i + Math.floor(Math.random() * (pool.length - i));
      [pool[i], pool[j]] = [pool[j], pool[i]];
    }

    const picked = pool.slice(0, take);
    // Credits come along, so a puzzle saved on a phone can show where its picture is from offline.
    const images = await Promise.all(
      picked.map(async ({ id, path, url }) => ({
        id,
        path,
        url,
        attribution: await attributionFor(path),
      }))
    );
    res.json({ images, total: items.length });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
