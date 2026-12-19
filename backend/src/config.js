require('dotenv').config();

module.exports = {
  port: Number(process.env.PORT || 3000),
  mongoUri: process.env.MONGODB_URI || 'mongodb://localhost:27017/puzzled',
  githubRepo: process.env.IMAGE_REPO || 'djob/data-stunning',
  githubBranch: process.env.IMAGE_BRANCH || 'master',
  githubDir: process.env.IMAGE_DIR || 'Images',
  githubToken: process.env.GITHUB_TOKEN || '',
  catalogTtlMs: Number(process.env.CATALOG_TTL_MS || 24 * 60 * 60 * 1000),
  webDir: process.env.WEB_DIR || '../app/build/web',
};
