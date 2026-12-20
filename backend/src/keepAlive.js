// Keeps the Render free instance from sleeping while it is running.
// Render counts incoming requests, so the instance pings its own public URL
// every 10 minutes. The scheduled GitHub Actions workflow (keep-alive.yml)
// covers the case where the instance has already gone to sleep.

const INTERVAL_MS = 10 * 60 * 1000;

function startKeepAlive() {
  // RENDER_EXTERNAL_URL is set automatically by Render. KEEP_ALIVE_URL can override it.
  const base = process.env.KEEP_ALIVE_URL || process.env.RENDER_EXTERNAL_URL;
  if (!base) {
    console.log('Keep-alive disabled (no RENDER_EXTERNAL_URL or KEEP_ALIVE_URL set)');
    return;
  }

  const url = `${base.replace(/\/$/, '')}/api/health`;

  const ping = async () => {
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(30000) });
      console.log(`Keep-alive ping ${res.status}`);
    } catch (err) {
      console.warn('Keep-alive ping failed:', err.message);
    }
  };

  setInterval(ping, INTERVAL_MS);
  console.log(`Keep-alive enabled: pinging ${url} every 10 minutes`);
}

module.exports = { startKeepAlive };
