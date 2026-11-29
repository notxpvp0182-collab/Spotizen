import dotenv from 'dotenv';

dotenv.config();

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
