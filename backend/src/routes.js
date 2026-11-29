import fs from 'node:fs';
import path from 'node:path';
import express from 'express';
import { LRUCache } from 'lru-cache';
import { logError } from './logger.js';
import { UpdateService } from './updates.js';
import { VERSION } from './version.js';
import { assertPublicHost, assertPublicUrl, clampInt, safeDecode } from './utils.js';

const HOME_SEED_QUERIES = [
  { key: 'popular', query: 'top hits global music' },
  { key: 'recommended', query: 'hindi bangla chill pop hits' }
];

export function createApiRouter({ lavalinkClient, streamResolver, config }) {
  const router = express.Router();
  const cache = new LRUCache({
    max: config.cacheMaxItems,
    ttl: config.cacheTtlMs
  });
  const inFlightRequests = new Map();

  async function singleFlight(key, fn) {
    if (inFlightRequests.has(key)) return inFlightRequests.get(key);
    const p = fn().finally(() => inFlightRequests.delete(key));
    inFlightRequests.set(key, p);
    return p;
  }

  async function validateCustomNode(node) {
    if (!config.allowCustomNodes) throw new Error('Custom Lavalink nodes are disabled on this server');
    if (config.allowPrivateNodes) return;
    if (node.uri) await assertPublicUrl(node.uri);
    else await assertPublicHost(node.host);
  }

  function resolveNodeFromRequest(req) {
    const customUri = req.header('x-spotizen-lavalink-uri');
    const customHost = req.header('x-spotizen-lavalink-host');
    const customPort = req.header('x-spotizen-lavalink-port');
    const customSecure = req.header('x-spotizen-lavalink-secure');
    const customPassword = req.header('x-spotizen-lavalink-auth');

    if (customUri || customHost) {
      return {
        identifier: 'Custom Node',
        uri: customUri || undefined,
        host: customHost || undefined,
        port: customPort ? Number(customPort) : undefined,
        secure: String(customSecure || 'false').toLowerCase() === 'true',
        password: customPassword || ''
      };
    }
    return config.lavalink;
  }

  // Validate any custom Lavalink node the app sends (headers) once, before the routes use it.
  router.use(async (req, res, next) => {
    try {
      req.spotizenNode = resolveNodeFromRequest(req);
      if (req.spotizenNode !== config.lavalink) await validateCustomNode(req.spotizenNode);
      next();
    } catch (err) {
      res.status(400).json({ error: err?.message || 'Invalid Lavalink node' });
    }
  });

  router.get('/health', async (_req, res) => {
    const health = await lavalinkClient.checkHealth(config.lavalink);
    res.json({
      service: 'Spotizen Backend',
      version: VERSION,
      uptimeSeconds: Math.round(process.uptime()),
      innertubeReady: streamResolver.innertubeReady,
      cachedStreams: streamResolver.urlCache.size,
      node: {
        identifier: config.lavalink.identifier,
        location: config.lavalink.location,
        provider: config.lavalink.provider,
        status: health.status,
        latencyMs: health.latencyMs,
        version: health.version || null,
        sources: health.sources || []
      }
    });
  });

  router.post('/lavalink/test', async (req, res) => {
    const { uri, host, port, secure, password } = req.body || {};
    const useDefault = !uri && !host;
    const targetNode = useDefault
      ? config.lavalink
      : {
          identifier: 'Custom Node',
          uri: uri ? String(uri) : undefined,
          host: host ? String(host) : undefined,
          port: port ? Number(port) : 2333,
          secure: Boolean(secure),
          password: password ? String(password) : ''
        };
    if (!useDefault) {
      try {
        await validateCustomNode(targetNode);
      } catch (err) {
        return res.status(400).json({ status: 'failed', latencyMs: null, version: null, sources: [], message: err.message });
      }
    }
    const health = await lavalinkClient.checkHealth(targetNode);
    res.status(health.status === 'connected' ? 200 : 502).json({
      status: health.status,
      latencyMs: health.latencyMs,
      version: health.version || null,
      sources: health.sources || [],
      message: health.message || (health.status === 'connected' ? 'Connected to Lavalink' : 'Connection failed')
    });
  });

  // ---- Home feed: instant from memory/disk, refreshed quietly in the background ----
  const HOME_FRESH_MS = 8 * 60 * 1000;
  const HOME_STALE_MS = 12 * 60 * 60 * 1000;
  const HOME_LIMITS = [14, 8, 12];
  const homeStore = new Map();
  const cacheDir = path.join(process.cwd(), 'cache');

  async function buildHome(limit, node) {
    const [popRes, recRes] = await Promise.all([
      lavalinkClient.search(HOME_SEED_QUERIES[0].query, { limit, node }),
      lavalinkClient.search(HOME_SEED_QUERIES[1].query, { limit, node })
    ]);
    return {
      quickPicks: [...popRes.songs.slice(0, 3), ...recRes.songs.slice(0, 3)],
      recommended: recRes.songs.slice(0, limit),
      popular: popRes.songs.slice(0, limit),
      albums: [...popRes.albums, ...recRes.albums].slice(0, limit),
      artists: [...popRes.artists, ...recRes.artists].slice(0, limit),
      playlists: [...popRes.playlists, ...recRes.playlists].slice(0, 8),
      fromCache: false
    };
  }

  function refreshHome(limit) {
    return singleFlight(`home-refresh:${limit}`, async () => {
      const built = await buildHome(limit, config.lavalink);
      if (built.popular.length > 0) {
        const entry = { data: built, at: Date.now() };
        homeStore.set(limit, entry);
        if (config.warmup) {
          fs.promises
            .mkdir(cacheDir, { recursive: true })
            .then(() => fs.promises.writeFile(path.join(cacheDir, `home-${limit}.json`), JSON.stringify(entry)))
            .catch(() => {});
        }
        try {
          streamResolver.prefetchTracks(built.quickPicks, config.lavalink);
        } catch (err) {
          logError('home prefetch', err);
        }
      }
      return built;
    });
  }

  if (config.warmup) {
    // Restore the last feed from disk so the very first request after a restart is instant.
    for (const limit of HOME_LIMITS) {
      try {
        const raw = fs.readFileSync(path.join(cacheDir, `home-${limit}.json`), 'utf8');
        const entry = JSON.parse(raw);
        if (entry?.data?.popular?.length > 0) homeStore.set(limit, entry);
      } catch {
        // no saved feed yet
      }
    }
    const warm = async () => {
      for (const limit of HOME_LIMITS) {
        await refreshHome(limit).catch((err) => logError('home warm-up', err));
      }
    };
    setTimeout(warm, 500).unref();
    setInterval(warm, HOME_FRESH_MS).unref();
  }

  router.get('/home', async (req, res) => {
    const limit = clampInt(req.query.limit, 12, 4, 25);
    const node = req.spotizenNode;
    const isCustom = node !== config.lavalink;

    try {
      if (isCustom) {
        return res.json(await buildHome(limit, node));
      }
      const entry = homeStore.get(limit);
      if (entry && Date.now() - entry.at <= HOME_STALE_MS) {
        if (Date.now() - entry.at > HOME_FRESH_MS) refreshHome(limit).catch(() => {});
        return res.json({ ...entry.data, fromCache: true });
      }
      return res.json(await refreshHome(limit));
    } catch (err) {
      logError('GET /api/home', err);
      return res.status(502).json({ error: 'Unable to load home feed', details: err?.message });
    }
  });

  router.get('/search', async (req, res) => {
    const q = String(req.query.q || '').trim();
    const type = ['all', 'songs', 'artists', 'albums', 'playlists'].includes(String(req.query.type)) ? String(req.query.type) : 'all';
    const limit = clampInt(req.query.limit, 20, 1, 30);
    const offset = clampInt(req.query.offset, 0, 0, 1000);
    if (!q) return res.json({ songs: [], artists: [], albums: [], playlists: [] });

    const node = req.spotizenNode;
    const isCustom = node !== config.lavalink;
    const cacheKey = `search:${q.toLowerCase()}:${type}:${limit}:${offset}`;

    if (!isCustom && cache.has(cacheKey)) {
      return res.json(cache.get(cacheKey));
    }

    try {
      const results = await singleFlight(isCustom ? `custom-s-${Date.now()}` : cacheKey, async () => {
        const data = await lavalinkClient.search(q, { type, limit, offset, node });
        if (!isCustom) cache.set(cacheKey, data);
        return data;
      });
      return res.json(results);
    } catch (err) {
      logError('GET /api/search', err, { q, type });
      return res.status(502).json({ error: 'Search failed', details: err?.message });
    }
  });

  router.get('/artist/:name', async (req, res) => {
    const name = safeDecode(req.params.name).trim();
    if (!name) return res.status(400).json({ error: 'Artist name required' });
    const node = req.spotizenNode;
    const isCustom = node !== config.lavalink;
    const cacheKey = `artist:${name.toLowerCase()}`;
    if (!isCustom && cache.has(cacheKey)) return res.json(cache.get(cacheKey));

    try {
      const results = await lavalinkClient.search(name, { type: 'all', limit: 20, node });
      const payload = {
        id: `artist-${encodeURIComponent(name)}`,
        name,
        artworkUrl: results.songs[0]?.artworkUrl || null,
        topTracks: results.songs,
        albums: results.albums
      };
      if (!isCustom) cache.set(cacheKey, payload);
      return res.json(payload);
    } catch (err) {
      logError('GET /api/artist', err, { name });
      return res.status(502).json({ error: err?.message || 'Failed to load artist' });
    }
  });

  router.get('/album/:id', async (req, res) => {
    const id = safeDecode(req.params.id).trim();
    const title = String(req.query.title || id);
    const artist = String(req.query.artist || '');
    const node = req.spotizenNode;

    try {
      const query = artist ? `${title} ${artist}` : title;
      const results = await lavalinkClient.search(query, { type: 'songs', limit: 20, node });
      return res.json({
        id,
        title,
        artist: artist || results.songs[0]?.artist || 'Various Artists',
        artworkUrl: results.songs[0]?.artworkUrl || null,
        trackCount: results.songs.length,
        tracks: results.songs
      });
    } catch (err) {
      logError('GET /api/album', err, { id, title });
      return res.status(502).json({ error: err?.message || 'Failed to load album' });
    }
  });

  // ---- App updates (private GitHub repo, token stays on this server) ----
  const updates = new UpdateService({ token: config.githubToken, repo: config.githubRepo });

  router.get('/update/latest', async (req, res) => {
    const platform = String(req.query.platform || 'android') === 'windows' ? 'windows' : 'android';
    const current = String(req.query.current || '0.0.0');
    if (!updates.configured) {
      return res.json({ updateAvailable: false, configured: false });
    }
    try {
      return res.json({ configured: true, ...(await updates.check(platform, current)) });
    } catch (err) {
      logError('GET /api/update/latest', err);
      return res.status(502).json({ error: 'Unable to check for updates' });
    }
  });

  router.get('/update/download/:platform', async (req, res) => {
    if (!updates.configured) return res.status(503).json({ error: 'Updates are not configured' });
    const platform = req.params.platform === 'windows' ? 'windows' : 'android';
    try {
      await updates.pipeAsset(req, res, platform);
    } catch (err) {
      if (err?.name !== 'AbortError') logError('GET /api/update/download', err);
      if (!res.headersSent) res.status(502).json({ error: 'Update download failed' });
    }
  });

  router.post('/prefetch', (req, res) => {
    const tracks = Array.isArray(req.body?.tracks) ? req.body.tracks : [];
    const node = req.spotizenNode;
    streamResolver.prefetchTracks(tracks, node);
    res.json({ queued: Math.min(tracks.length, 4) });
  });

  router.get('/resolve/:id', async (req, res) => {
    const id = safeDecode(req.params.id).trim();
    const uri = req.query.uri ? String(req.query.uri) : undefined;
    const title = req.query.title ? String(req.query.title) : '';
    const artist = req.query.artist ? String(req.query.artist) : '';
    const quality = ['auto', 'high', 'saver'].includes(String(req.query.quality))
      ? String(req.query.quality)
      : 'auto';
    const node = req.spotizenNode;

    try {
      const resolved = await streamResolver.resolveUpstream({ id, uri, title, artist, quality, node });
      res.json({
        url: resolved.url,
        qualityLabel: resolved.qualityLabel,
        sourceName: resolved.sourceName,
        mimeType: resolved.mimeType || 'audio/mp4'
      });
    } catch (err) {
      logError('GET /api/resolve', err, { id, title });
      res.status(502).json({ error: 'Stream could not be resolved', details: err?.message });
    }
  });

  router.get('/stream/:id', async (req, res) => {
    const id = safeDecode(req.params.id).trim();
    const uri = req.query.uri ? String(req.query.uri) : undefined;
    const title = req.query.title ? String(req.query.title) : '';
    const artist = req.query.artist ? String(req.query.artist) : '';
    const quality = ['auto', 'high', 'saver'].includes(String(req.query.quality))
      ? String(req.query.quality)
      : 'auto';
    const node = req.spotizenNode;

    try {
      await streamResolver.pipeStream(req, res, { id, uri, title, artist, quality, node, asDownload: false });
    } catch (err) {
      if (err?.name !== 'AbortError') {
        logError('GET /api/stream', err, { id, title });
      }
      if (!res.headersSent) {
        res.status(502).json({ error: 'Audio stream unavailable', details: err?.message });
      }
    }
  });

  router.get('/download/:id', async (req, res) => {
    const id = safeDecode(req.params.id).trim();
    const uri = req.query.uri ? String(req.query.uri) : undefined;
    const title = req.query.title ? String(req.query.title) : id;
    const artist = req.query.artist ? String(req.query.artist) : '';
    const quality = ['auto', 'high', 'saver'].includes(String(req.query.quality))
      ? String(req.query.quality)
      : 'high';
    const node = req.spotizenNode;

    try {
      await streamResolver.pipeStream(req, res, {
        id,
        uri,
        title,
        artist,
        quality,
        node,
        asDownload: true,
        filename: artist ? `${title} - ${artist}` : title
      });
    } catch (err) {
      logError('GET /api/download', err, { id, title });
      if (!res.headersSent) {
        res.status(502).json({ error: 'Download failed', details: err?.message });
      }
    }
  });

  return router;
}
