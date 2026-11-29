import { performance } from 'node:perf_hooks';
import { VERSION } from './version.js';

export function buildLavalinkBaseUrl(node) {
  if (node.uri && typeof node.uri === 'string' && node.uri.trim().length > 0) {
    const parsed = new URL(node.uri.trim());
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
      throw new Error('Lavalink URI must use http:// or https://');
    }
    return parsed.origin;
  }
  const protocol = node.secure ? 'https' : 'http';
  const host = String(node.host || '').trim();
  const port = Number(node.port || (node.secure ? 443 : 2333));
  if (!host || Number.isNaN(port) || port < 1 || port > 65535) {
    throw new Error('Invalid Lavalink host or port');
  }
  return `${protocol}://${host}:${port}`;
}

export function normalizeTrack(raw, fallbackAlbum = '') {
  const info = raw?.info || {};
  const id = String(info.identifier || raw?.encoded || `${info.title}-${info.author}`);
  return {
    id,
    title: String(info.title || 'Unknown Title'),
    artist: String(info.author || 'Unknown Artist'),
    album: String(raw?.pluginInfo?.albumName || fallbackAlbum || info.sourceName || 'Single'),
    artworkUrl: info.artworkUrl || raw?.pluginInfo?.artworkUrl || null,
    durationMs: Number(info.length || 0),
    uri: info.uri || null,
    encoded: raw?.encoded || null,
    sourceName: String(info.sourceName || 'lavalink'),
    isrc: info.isrc || null,
    directUrl: raw?.pluginInfo?.directUrl || null
  };
}

export class LavalinkClient {
  constructor(defaultNode) {
    this.defaultNode = defaultNode;
    // Remembers nodes without the LavaSearch plugin so we stop wasting a request on every search.
    this.noLavaSearchUntil = new Map();
  }

  async request(path, { node = this.defaultNode, timeoutMs = 8000 } = {}) {
    const baseUrl = buildLavalinkBaseUrl(node);
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    const start = performance.now();
    try {
      const response = await fetch(`${baseUrl}${path}`, {
        method: 'GET',
        headers: {
          Authorization: String(node.password || ''),
          'Client-Name': `Spotizen/${VERSION}`
        },
        signal: controller.signal
      });
      const latencyMs = Math.round(performance.now() - start);
      return { response, latencyMs };
    } finally {
      clearTimeout(timer);
    }
  }

  async checkHealth(node = this.defaultNode) {
    try {
      const { response, latencyMs } = await this.request('/v4/info', { node, timeoutMs: 6000 });
      if (response.status === 401 || response.status === 403) {
        return {
          status: 'failed',
          latencyMs,
          message: 'Authentication failed (invalid Lavalink password)'
        };
      }
      if (!response.ok) {
        const ver = await this.request('/version', { node, timeoutMs: 4000 });
        if (ver.response.ok) {
          const text = await ver.response.text();
          return {
            status: 'connected',
            latencyMs: ver.latencyMs,
            version: text.trim(),
            sources: [],
            identifier: node.identifier || 'Custom Node',
            location: node.location || 'Custom',
            provider: node.provider || 'Custom'
          };
        }
        return {
          status: 'failed',
          latencyMs,
          message: `Lavalink responded with HTTP ${response.status}`
        };
      }
      const data = await response.json();
      return {
        status: 'connected',
        latencyMs,
        version: data?.version?.semver || String(data?.version || '4.x'),
        sources: Array.isArray(data?.sourceManagers) ? data.sourceManagers : [],
        plugins: Array.isArray(data?.plugins) ? data.plugins.map((p) => p.name) : [],
        identifier: node.identifier || 'Custom Node',
        location: node.location || 'Custom',
        provider: node.provider || 'Custom'
      };
    } catch (err) {
      return {
        status: 'failed',
        latencyMs: null,
        message: err?.name === 'AbortError' ? 'Connection timed out' : (err?.message || 'Connection failed')
      };
    }
  }

  async loadTracks(identifier, node = this.defaultNode, timeoutMs = 7000) {
    const encodedId = encodeURIComponent(identifier);
    const { response } = await this.request(`/v4/loadtracks?identifier=${encodedId}`, {
      node,
      timeoutMs
    });
    if (!response.ok) {
      throw new Error(`Lavalink loadtracks failed with HTTP ${response.status}`);
    }
    const payload = await response.json();
    const loadType = payload?.loadType;
    if (loadType === 'track' && payload.data) {
      return { loadType, tracks: [normalizeTrack(payload.data)], playlistName: null };
    }
    if (loadType === 'playlist' && payload.data) {
      const name = payload.data?.info?.name || 'Playlist';
      const tracks = (payload.data?.tracks || []).map((t) => normalizeTrack(t, name));
      return { loadType, tracks, playlistName: name };
    }
    if (loadType === 'search' && Array.isArray(payload.data)) {
      return { loadType, tracks: payload.data.map((t) => normalizeTrack(t)), playlistName: null };
    }
    if (loadType === 'error') {
      throw new Error(payload?.data?.message || 'Lavalink track resolution error');
    }
    return { loadType: 'empty', tracks: [], playlistName: null };
  }

  async search(query, { type = 'all', limit = 20, offset = 0, node = this.defaultNode } = {}) {
    const trimmed = String(query || '').trim();
    if (!trimmed) {
      return { songs: [], artists: [], albums: [], playlists: [] };
    }

    // Attempt LavaSearch plugin first; gracefully fall back to /v4/loadtracks
    let nodeKey = '';
    try {
      nodeKey = buildLavalinkBaseUrl(node);
    } catch {
      nodeKey = '';
    }
    const skipLavaSearch = (this.noLavaSearchUntil.get(nodeKey) || 0) > Date.now();
    try {
      if (skipLavaSearch) throw new Error('LavaSearch unavailable');
      const lavaTypes = 'track,album,artist,playlist';
      const { response } = await this.request(
        `/v4/loadsearch?query=${encodeURIComponent(`ytmsearch:${trimmed}`)}&types=${lavaTypes}`,
        { node, timeoutMs: 3500 }
      );
      if (!response.ok) {
        this.noLavaSearchUntil.set(nodeKey, Date.now() + 10 * 60 * 1000);
      }
      if (response.ok && response.status !== 204) {
        const data = await response.json();
        const songs = (data?.tracks || []).map((t) => normalizeTrack(t));
        const albums = (data?.albums || []).map((a, idx) => ({
          id: a?.plugin?.url || `alb-${idx}-${a?.info?.name || 'album'}`,
          title: a?.info?.name || 'Album',
          artist: a?.plugin?.author || 'Various Artists',
          artworkUrl: a?.plugin?.artworkUrl || null,
          trackCount: (a?.tracks || []).length,
          tracks: (a?.tracks || []).map((t) => normalizeTrack(t, a?.info?.name))
        }));
        const artists = (data?.artists || []).map((a, idx) => ({
          id: a?.plugin?.url || `art-${idx}-${a?.info?.name || 'artist'}`,
          name: a?.info?.name || 'Artist',
          artworkUrl: a?.plugin?.artworkUrl || null,
          topTracks: (a?.tracks || []).map((t) => normalizeTrack(t)),
          albums: []
        }));
        const playlists = (data?.playlists || []).map((p, idx) => ({
          id: p?.plugin?.url || `pl-${idx}-${p?.info?.name || 'playlist'}`,
          name: p?.info?.name || 'Playlist',
          description: p?.plugin?.author || 'Lavalink Playlist',
          artworkUrl: p?.plugin?.artworkUrl || null,
          tracks: (p?.tracks || []).map((t) => normalizeTrack(t, p?.info?.name)),
          isUserCreated: false
        }));
        return this._sliceByType({ songs, artists, albums, playlists }, type, limit, offset);
      }
    } catch {
      if (!skipLavaSearch && nodeKey) {
        this.noLavaSearchUntil.set(nodeKey, Date.now() + 2 * 60 * 1000);
      }
      // Fallback to standard Lavalink v4 /v4/loadtracks search
    }

    const prefixes = ['ytmsearch:', 'ytsearch:', 'scsearch:'];
    let tracks = [];
    for (const prefix of prefixes) {
      try {
        const res = await this.loadTracks(`${prefix}${trimmed}`, node, 6000);
        if (res.tracks.length > 0) {
          tracks = res.tracks;
          break;
        }
      } catch {
        // Try next enabled source prefix
      }
    }

    const artistMap = new Map();
    const albumMap = new Map();

    for (const track of tracks) {
      const artistKey = track.artist.toLowerCase();
      if (!artistMap.has(artistKey)) {
        artistMap.set(artistKey, {
          id: `artist-${encodeURIComponent(track.artist)}`,
          name: track.artist,
          artworkUrl: track.artworkUrl,
          topTracks: [track],
          albums: []
        });
      } else {
        artistMap.get(artistKey).topTracks.push(track);
      }

      const albumTitle = track.album && track.album !== 'Single' ? track.album : `${track.artist} Essentials`;
      const albumKey = `${artistKey}::${albumTitle.toLowerCase()}`;
      if (!albumMap.has(albumKey)) {
        albumMap.set(albumKey, {
          id: `album-${Buffer.from(albumKey).toString('base64url').slice(0, 24)}`,
          title: albumTitle,
          artist: track.artist,
          artworkUrl: track.artworkUrl,
          trackCount: 1,
          tracks: [track]
        });
      } else {
        const alb = albumMap.get(albumKey);
        alb.tracks.push(track);
        alb.trackCount = alb.tracks.length;
      }
    }

    const playlists = tracks.length > 0
      ? [{
          id: `mix-${Buffer.from(trimmed.toLowerCase()).toString('base64url').slice(0, 20)}`,
          name: `${trimmed} Mix`,
          description: `Generated via Lavalink for "${trimmed}"`,
          artworkUrl: tracks[0].artworkUrl,
          tracks: tracks.slice(0, 15),
          isUserCreated: false
        }]
      : [];

    return this._sliceByType(
      {
        songs: tracks,
        artists: Array.from(artistMap.values()),
        albums: Array.from(albumMap.values()),
        playlists
      },
      type,
      limit,
      offset
    );
  }

  _sliceByType(result, type, limit, offset) {
    const slice = (arr) => arr.slice(offset, offset + limit);
    if (type === 'songs') return { songs: slice(result.songs), artists: [], albums: [], playlists: [] };
    if (type === 'artists') return { songs: [], artists: slice(result.artists), albums: [], playlists: [] };
    if (type === 'albums') return { songs: [], artists: [], albums: slice(result.albums), playlists: [] };
    if (type === 'playlists') return { songs: [], artists: [], albums: [], playlists: slice(result.playlists) };
    return {
      songs: slice(result.songs),
      artists: result.artists.slice(0, Math.min(10, limit)),
      albums: result.albums.slice(0, Math.min(10, limit)),
      playlists: result.playlists.slice(0, Math.min(8, limit))
    };
  }
}
