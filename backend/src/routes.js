import express from 'express';
import { LRUCache } from 'lru-cache';

const HOME_SEED_QUERIES = [
  { key: 'popular', query: 'top hits global music' },
  { key: 'recommended', query: 'indie electronic chill hits' }
];

export function createApiRouter({ lavalinkClient, streamResolver, config }) {
  const router = express.Router();
  const cache = new LRUCache({
    max: config.cacheMaxItems,
    ttl: config.cacheTtlMs
  });

  function resolveNodeFromRequest(req) {
    const customUri = req.header('x-spitizen-lavalink-uri');
    const customHost = req.header('x-spitizen-lavalink-host');
    const customPort = req.header('x-spitizen-lavalink-port');
    const customSecure = req.header('x-spitizen-lavalink-secure');
    const customPassword = req.header('x-spitizen-lavalink-auth');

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

  router.get('/health', async (_req, res) => {
    const health = await lavalinkClient.checkHealth(config.lavalink);
    res.json({
      service: 'Spitizen Backend',
      version: '1.0.0',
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
    const health = await lavalinkClient.checkHealth(targetNode);
    res.status(health.status === 'connected' ? 200 : 502).json({
      status: health.status,
      latencyMs: health.latencyMs,
      version: health.version || null,
      sources: health.sources || [],
      message: health.message || (health.status === 'connected' ? 'Connected to Lavalink' : 'Connection failed')
    });
  });

  router.get('/home', async (req, res) => {
    const limit = Math.min(25, Math.max(4, Number(req.query.limit || 12)));
    const node = resolveNodeFromRequest(req);
    const isCustom = node !== config.lavalink;
    const cacheKey = `home:${limit}`;

    if (!isCustom && cache.has(cacheKey)) {
      return res.json({ ...cache.get(cacheKey), fromCache: true });
    }

    try {
      const [popRes, recRes] = await Promise.all([
        lavalinkClient.search(HOME_SEED_QUERIES[0].query, { limit, node }),
        lavalinkClient.search(HOME_SEED_QUERIES[1].query, { limit, node })
      ]);

      const payload = {
        quickPicks: [...popRes.songs.slice(0, 3), ...recRes.songs.slice(0, 3)],
        recommended: recRes.songs.slice(0, limit),
        popular: popRes.songs.slice(0, limit),
        albums: [...popRes.albums, ...recRes.albums].slice(0, limit),
        artists: [...popRes.artists, ...recRes.artists].slice(0, limit),
        playlists: [...popRes.playlists, ...recRes.playlists].slice(0, 8),
        fromCache: false
      };

      if (!isCustom && payload.popular.length > 0) {
        cache.set(cacheKey, payload);
      }
      return res.json(payload);
    } catch (err) {
      return res.status(502).json({
        error: 'Unable to load home feed from Lavalink',
        details: err?.message || 'Unknown error'
      });
    }
  });

  router.get('/search', async (req, res) => {
    const q = String(req.query.q || '').trim();
    const type = String(req.query.type || 'all');
    const limit = Math.min(30, Math.max(1, Number(req.query.limit || 20)));
    const offset = Math.max(0, Number(req.query.offset || 0));

    if (!q) {
      return res.json({ songs: [], artists: [], albums: [], playlists: [] });
    }

    const node = resolveNodeFromRequest(req);
    const isCustom = node !== config.lavalink;
    const cacheKey = `search:${q.toLowerCase()}:${type}:${limit}:${offset}`;

    if (!isCustom && cache.has(cacheKey)) {
      return res.json(cache.get(cacheKey));
    }

    try {
      const results = await lavalinkClient.search(q, { type, limit, offset, node });
      if (!isCustom) cache.set(cacheKey, results);
      return res.json(results);
    } catch (err) {
      return res.status(502).json({
        error: 'Lavalink search failed',
        details: err?.message || 'Unknown error'
      });
    }
  });

  router.get('/artist/:name', async (req, res) => {
    const name = decodeURIComponent(req.params.name || '').trim();
    if (!name) return res.status(400).json({ error: 'Artist name required' });

    const node = resolveNodeFromRequest(req);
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
      return res.status(502).json({ error: err?.message || 'Failed to load artist' });
    }
  });

  router.get('/album/:id', async (req, res) => {
    const id = decodeURIComponent(req.params.id || '').trim();
    const title = String(req.query.title || id);
    const artist = String(req.query.artist || '');
    const node = resolveNodeFromRequest(req);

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
      return res.status(502).json({ error: err?.message || 'Failed to load album' });
    }
  });

  router.get('/stream/:id', async (req, res) => {
    const id = decodeURIComponent(req.params.id || '').trim();
    const uri = req.query.uri ? String(req.query.uri) : undefined;
    const quality = ['auto', 'high', 'saver'].includes(String(req.query.quality))
      ? String(req.query.quality)
      : 'auto';
    const node = resolveNodeFromRequest(req);

    try {
      await streamResolver.pipeStream(req, res, { id, uri, quality, node });
    } catch (err) {
      if (!res.headersSent) {
        res.status(502).json({
          error: 'Audio stream could not be resolved',
          details: err?.message || 'Unknown stream error'
        });
      }
    }
  });

  return router;
}
