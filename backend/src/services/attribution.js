// Credits for each picture. The image repo keeps an Images.csv next to the pictures, with a name,
// a description and where the photo came from. We match each picture by its file name.
const path = require('path');
const { githubRepo, githubBranch, catalogTtlMs } = require('../config');

const RETRY_AFTER_FAILURE_MS = 15 * 60 * 1000;
let cache = { byFileName: new Map(), fetchedAt: 0, failed: false };

// Reads CSV text into rows of fields. Handles quoted fields, "" escapes and line breaks inside quotes.
function parseCsv(text) {
  const rows = [];
  let row = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (quoted) {
      if (ch === '"' && text[i + 1] === '"') {
        field += '"';
        i++;
      } else if (ch === '"') {
        quoted = false;
      } else {
        field += ch;
      }
    } else if (ch === '"') {
      quoted = true;
    } else if (ch === ',') {
      row.push(field);
      field = '';
    } else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else {
      field += ch;
    }
  }
  if (field.length || row.length) {
    row.push(field);
    rows.push(row);
  }
  return rows.filter((r) => r.some((f) => f.trim() !== ''));
}

// Only links to https pages are shown to players.
function safeUrl(raw) {
  try {
    const u = new URL(String(raw || '').trim());
    return u.protocol === 'https:' ? u.toString() : null;
  } catch (_) {
    return null;
  }
}

function toAttributionMap(csvText) {
  const [header, ...rows] = parseCsv(csvText);
  if (!header) return new Map();
  const col = (name) => header.findIndex((h) => h.trim().toLowerCase() === name);
  const iFile = col('filename');
  const iName = col('name');
  const iSource = col('sourcename');
  const iUrl = col('sourceurl');
  const map = new Map();
  if (iFile < 0) return map;
  for (const r of rows) {
    const file = (r[iFile] || '').trim();
    if (!file) continue;
    map.set(file.toLowerCase(), {
      title: (r[iName] || '').trim(),
      source: (r[iSource] || '').trim(),
      sourceUrl: safeUrl(r[iUrl]),
    });
  }
  return map;
}

async function loadAttributions() {
  const fresh = cache.fetchedAt && Date.now() - cache.fetchedAt < catalogTtlMs;
  if (fresh && !cache.failed) return cache.byFileName;
  if (cache.failed && Date.now() - cache.fetchedAt < RETRY_AFTER_FAILURE_MS) return cache.byFileName;
  try {
    const url = `https://raw.githubusercontent.com/${githubRepo}/${githubBranch}/Images.csv`;
    const res = await fetch(url);
    if (!res.ok) throw new Error(`Images.csv request failed (${res.status})`);
    cache = { byFileName: toAttributionMap(await res.text()), fetchedAt: Date.now(), failed: false };
  } catch (err) {
    // Credits are a nice-to-have. A failed download must never stop a puzzle from loading.
    console.warn('Could not load image credits:', err.message);
    cache = { byFileName: cache.byFileName, fetchedAt: Date.now(), failed: true };
  }
  return cache.byFileName;
}

// Credits for one picture path, or null when we have none.
async function attributionFor(imagePath) {
  if (!imagePath) return null;
  const map = await loadAttributions();
  const hit = map.get(path.basename(imagePath).toLowerCase());
  if (!hit || (!hit.title && !hit.source)) return null;
  return hit;
}

module.exports = { parseCsv, toAttributionMap, attributionFor, loadAttributions };
