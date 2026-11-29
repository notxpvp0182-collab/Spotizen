import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';

// Loads ".env". Some phones/file managers hide dot-files, so "env.txt" works too.
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
for (const name of ['.env', 'env.txt']) {
  const file = path.join(ROOT, name);
  if (fs.existsSync(file)) {
    dotenv.config({ path: file });
    break;
  }
}
dotenv.config(); // also honour a .env in the working directory (never overrides real env vars)

const flag = (value, fallback) => {
  if (value === undefined || value === '') return fallback;
  return String(value).toLowerCase() === 'true';
};

export function loadConfig(env = process.env) {
  return {
    port: Number(env.PORT || env.SERVER_PORT || 8787),
    host: env.HOST || '0.0.0.0',
    warmup: String(env.WARMUP || 'true').toLowerCase() !== 'false',
    githubToken: env.GITHUB_TOKEN || '',
    githubRepo: env.GITHUB_REPO || '',
    corsOrigin: env.CORS_ORIGIN || '*',
    ytDlpBin: env.YTDLP_BIN || 'yt-dlp',
    cacheMaxItems: Number(env.CACHE_MAX_ITEMS || 500),
    cacheTtlMs: Number(env.CACHE_TTL_MS || 300000),
    // Users may point the app at their own Lavalink node (Settings > Custom Lavalink).
    allowCustomNodes: flag(env.ALLOW_CUSTOM_NODES, true),
    // Keep false in production: stops the app from making this server call localhost/LAN addresses.
    allowPrivateNodes: flag(env.ALLOW_PRIVATE_NODES, false),
    lavalink: {
      identifier: env.LAVALINK_IDENTIFIER || 'Node 1',
      host: env.LAVALINK_HOST || 'ms1.nexiohost.in',
      port: Number(env.LAVALINK_PORT || 8024),
      secure: String(env.LAVALINK_SECURE || 'false').toLowerCase() === 'true',
      location: env.LAVALINK_LOCATION || 'US',
      provider: env.LAVALINK_PROVIDER || 'AIMBOT',
      password: env.LAVALINK_PASSWORD || ''
    }
  };
}
