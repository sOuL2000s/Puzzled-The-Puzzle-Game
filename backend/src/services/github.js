const { githubRepo, githubBranch, githubDir, githubToken, catalogTtlMs } = require('../config');

const IMAGE_RE = /\.(jpe?g|png|webp)$/i;

// In-memory catalog of image file references only (no image bytes, no DB).
let cache = { items: [], fetchedAt: 0 };

function rawUrl(filePath) {
  const encoded = filePath.split('/').map(encodeURIComponent).join('/');
  return `https://raw.githubusercontent.com/${githubRepo}/${githubBranch}/${encoded}`;
}

async function loadCatalog() {
  if (cache.items.length && Date.now() - cache.fetchedAt < catalogTtlMs) {
    return cache.items;
  }
  if (!githubRepo.includes('/') || githubRepo === 'owner/repo') {
    throw new Error('IMAGE_REPO is not configured. Set it in backend/.env (owner/repo).');
  }

  const headers = { Accept: 'application/vnd.github+json', 'User-Agent': 'puzzled-api' };
  if (githubToken) headers.Authorization = `Bearer ${githubToken}`;

  const url = `https://api.github.com/repos/${githubRepo}/git/trees/${githubBranch}?recursive=1`;
  const res = await fetch(url, { headers });
  if (!res.ok) throw new Error(`GitHub tree request failed (${res.status})`);
  const data = await res.json();

  if (data.truncated) {
    console.warn('GitHub tree was truncated; set IMAGE_DIR to a smaller folder.');
  }

  const prefix = githubDir ? `${githubDir.replace(/\/$/, '')}/` : '';
  const items = data.tree
    .filter((e) => e.type === 'blob' && e.path.startsWith(prefix) && IMAGE_RE.test(e.path))
    .map((e) => ({ id: e.sha, path: e.path, url: rawUrl(e.path) }));

  if (!items.length) throw new Error('No images found in the configured repo/folder.');

  cache = { items, fetchedAt: Date.now() };
  return items;
}

// Picks a random image, avoiding ids the player has already seen when possible.
async function pickRandomImage(excludeIds) {
  const items = await loadCatalog();
  const fresh = items.filter((i) => !excludeIds.has(i.id));
  const pool = fresh.length ? fresh : items;
  return pool[Math.floor(Math.random() * pool.length)];
}

module.exports = { loadCatalog, pickRandomImage };
