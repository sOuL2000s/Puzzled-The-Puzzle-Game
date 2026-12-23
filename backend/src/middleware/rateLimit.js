// A simple fixed-window limit: at most `max` requests per `windowMs` for each key.
// Keys are the player id (when sent) or the client's IP address. Memory is kept small by
// dropping windows that have ended.
function rateLimit({ windowMs, max, message, keyOf }) {
  const windows = new Map();
  let lastSweep = Date.now();

  function sweep(now) {
    if (now - lastSweep < windowMs) return;
    lastSweep = now;
    for (const [key, w] of windows) {
      if (now - w.start >= windowMs) windows.delete(key);
    }
  }

  return function limiter(req, res, next) {
    const now = Date.now();
    sweep(now);
    const key = keyOf ? keyOf(req) : req.ip;
    let w = windows.get(key);
    if (!w || now - w.start >= windowMs) {
      w = { start: now, count: 0 };
      windows.set(key, w);
    }
    w.count += 1;
    if (w.count > max) {
      const retrySec = Math.max(1, Math.ceil((windowMs - (now - w.start)) / 1000));
      res.set('Retry-After', String(retrySec));
      return res.status(429).json({ error: message || 'Too many requests. Please wait a moment and try again.' });
    }
    next();
  };
}

// Identifies the player from the guest header when it is present, so one busy phone does not
// block a whole network. Falls back to the IP address.
const byPlayerOrIp = (req) => {
  const id = req.header('X-Player-Id');
  return id ? `p:${id}` : `ip:${req.ip}`;
};

module.exports = { rateLimit, byPlayerOrIp };
