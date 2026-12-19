const router = require('express').Router();
const { requirePlayer } = require('../middleware/player');
const { publicPlayer } = require('../services/puzzle');

router.get('/', requirePlayer, (req, res) => {
  res.json(publicPlayer(req.player));
});

module.exports = router;
