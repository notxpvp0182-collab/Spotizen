import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { Readable } from 'node:stream';
import { LRUCache } from 'lru-cache';
import { VERSION } from './version.js';
import { assertPublicUrl, contentDisposition, extensionForMime } from './utils.js';

const execFileAsync = promisify(execFile);

const AUDIO_FILE_RE = /\.(mp3|m4a|aac|ogg|opus|wav|flac)(\?.*)?$/i;
const SAAVN_ENDPOINTS = [
  'https://saavn.sumit.co/api/search/songs',
  'https://jiosaavn-api-privatecvc2.vercel.app/search/songs'
];
const PIPED_HOSTS = [
  'https://pipedapi.kavin.rocks',
  'https://api.piped.private.coffee',
  'https://pipedapi.adminforge.de'
];

function normalize(text) {
  return String(text || '').toLowerCase().replace(/[^a-z0-9]/g, '');
}

function cleanTitle(title) {
  return String(title || '')
    .replace(/\([^)]*\)|\[[^\]]*\]/g, '')
    .replace(/\b(official|video|audio|lyric|lyrics|hd|4k|mv|version|cover|remix|full song)\b/gi, '')
    .replace(/\s+/g, ' ')
    .trim();
}

/** Resolves with the first task that returns a truthy value; null if all fail. */
function firstSuccess(tasks) {
  if (tasks.length === 0) return Promise.resolve(null);
  return new Promise((resolve) => {
    let remaining = tasks.length;
    const fail = () => {
      remaining -= 1;
      if (remaining <= 0) resolve(null);
    };
    for (const task of tasks) {
      Promise.resolve(task).then((value) => (value ? resolve(value) : fail()), fail);
    }
  });
}

export class StreamResolver {
  constructor({ ytDlpBin = 'yt-dlp', lavalinkClient, allowPrivateHosts = false }) {
    this.ytDlpBin = ytDlpBin;
    this.allowPrivateHosts = allowPrivateHosts;
    this.lavalinkClient = lavalinkClient;
    this.innertubeReady = false;
    this.urlCache = new LRUCache({ max: 400, ttl: 25 * 60 * 1000 });
    this.inFlight = new Map();
  }

  /** Opens connections to the audio sources early so the first song starts faster. */
  async warmUp() {
    const hosts = [...SAAVN_ENDPOINTS, PIPED_HOSTS[0]];
    await Promise.allSettled(
      hosts.map((u) => fetch(new URL(u).origin, { method: 'HEAD', signal: AbortSignal.timeout(3000) }))
    );
  }

  /** Resolve upcoming tracks in the background so tapping them starts instantly. */
  prefetchTracks(tracks, node) {
    const list = Array.isArray(tracks) ? tracks : [];
    for (const t of list.slice(0, 4)) {
      if (!t || !t.id || t.sourceName === 'local') continue;
      this.resolveUpstream({
        id: String(t.id),
        uri: t.uri || undefined,
        title: t.title || '',
        artist: t.artist || '',
        quality: 'auto',
        node
      }).catch(() => {});
    }
  }

  async resolveUpstream({ id, uri, title = '', artist = '', quality = 'auto', node }) {
    const cacheKey = `${id}::${quality}`;
    const cached = this.urlCache.get(cacheKey);
    if (cached) return cached;

    // Many players ask for the same song at once (probe + stream + prefetch): resolve only once.
    if (this.inFlight.has(cacheKey)) return this.inFlight.get(cacheKey);
    const promise = this._resolve({ id, uri, title, artist, quality, node })
      .then((entry) => {
        this.urlCache.set(cacheKey, entry);
        return entry;
      })
      .finally(() => this.inFlight.delete(cacheKey));
    this.inFlight.set(cacheKey, promise);
    return promise;
  }

  async _resolve({ id, uri, title, artist, quality, node }) {
    // 1) Direct audio file URL: nothing to resolve.
    if (uri && /^https?:\/\//i.test(uri) && AUDIO_FILE_RE.test(uri)) {
      // Never let the app turn this server into a proxy for internal/LAN addresses.
      if (!this.allowPrivateHosts) await assertPublicUrl(uri);
      return { url: uri, qualityLabel: 'Original Stream', sourceName: 'http' };
    }

    const ytId = this._extractYtId(id, uri);
    let songTitle = title;
    let songArtist = artist;

    // 2) Title/artist missing: ask Lavalink only for the metadata (rare path).
    if (!songTitle) {
      try {
        const loaded = await this.lavalinkClient.loadTracks(uri || id, node, 6000);
        const first = loaded.tracks[0];
        if (first) {
          songTitle = first.title || '';
          songArtist = first.artist || '';
          if (first.directUrl && /^https?:\/\//i.test(first.directUrl)) {
            return { url: first.directUrl, qualityLabel: 'Direct Source', sourceName: first.sourceName };
          }
        }
      } catch {
        // continue with whatever we have
      }
    }

    // 3) Race every fast source at the same time; first working stream wins.
    const baseTitle = cleanTitle(songTitle) || songTitle;
    const query = `${baseTitle} ${songArtist}`.trim() || id;
    const winner = await firstSuccess([
      this._trySaavn(query, baseTitle, quality),
      ytId ? this._tryPiped(ytId) : null
    ].filter(Boolean));
    if (winner) return winner;

    // 4) Last resort: yt-dlp, if it is installed on the host.
    const target = uri || (ytId ? `https://www.youtube.com/watch?v=${ytId}` : null);
    if (target) {
      try {
        const selector = quality === 'saver'
          ? 'worstaudio[ext=m4a]/bestaudio[abr<=96]/bestaudio'
          : 'bestaudio[ext=m4a]/bestaudio[acodec^=mp4a]/bestaudio';
        const { stdout } = await execFileAsync(
          this.ytDlpBin,
          ['--no-playlist', '--no-warnings', '-f', selector, '--print', '%(ext)s|%(abr)s|%(url)s', target],
          { timeout: 12000, maxBuffer: 1024 * 1024 }
        );
        const line = stdout.trim().split('\n').pop() || '';
        const resolvedUrl = line.split('|').slice(2).join('|').trim();
        if (resolvedUrl && /^https?:\/\//i.test(resolvedUrl)) {
          return { url: resolvedUrl, qualityLabel: 'M4A Stream', sourceName: 'youtube' };
        }
      } catch {
        // fall through
      }
    }

    throw new Error('Upstream audio stream could not be resolved');
  }

  async _trySaavn(query, expectedTitle, quality) {
    if (!query) return null;
    const expected = normalize(expectedTitle);
    const attempts = SAAVN_ENDPOINTS.map(async (endpoint) => {
      const res = await fetch(`${endpoint}?query=${encodeURIComponent(query)}&limit=3`, {
        signal: AbortSignal.timeout(2500)
      });
      if (!res.ok) return null;
      const json = await res.json();
      const list = json?.data?.results;
      if (!Array.isArray(list) || list.length === 0) return null;

      const matched = list.find((item) => {
        const name = normalize(item?.name);
        if (expected.length < 3) return true;
        return name.includes(expected.slice(0, 7)) || expected.includes(name.slice(0, 7));
      });
      const downloads = matched?.downloadUrl;
      if (!Array.isArray(downloads) || downloads.length === 0) return null;

      const target = quality === 'saver' ? '96kbps' : '320kbps';
      let bestUrl = null;
      for (const item of downloads) {
        const link = item?.url || item?.link;
        if (link) {
          bestUrl = link;
          if (item?.quality === target) break;
        }
      }
      return bestUrl
        ? { url: bestUrl, qualityLabel: `AAC ${target}`, sourceName: 'saavn' }
        : null;
    });
    return firstSuccess(attempts.map((p) => p.catch(() => null)));
  }

  _extractYtId(id, uri) {
    if (/^[a-zA-Z0-9_-]{11}$/.test(id || '')) return id;
    const m = /(?:v=|youtu\.be\/|shorts\/)([a-zA-Z0-9_-]{11})/.exec(uri || '');
    return m ? m[1] : null;
  }

  async _tryPiped(videoId) {
    const attempts = PIPED_HOSTS.map(async (host) => {
      const res = await fetch(`${host}/streams/${videoId}`, { signal: AbortSignal.timeout(3000) });
      if (!res.ok) return null;
      const data = await res.json();
      const streams = (data?.audioStreams || []).filter((s) => s?.url);
      const m4a = streams.find((s) => String(s?.mimeType).includes('mp4')) || streams[0];
      return m4a?.url ? { url: m4a.url, qualityLabel: 'M4A Stream', sourceName: 'youtube' } : null;
    });
    return firstSuccess(attempts.map((p) => p.catch(() => null)));
  }

  async pipeStream(req, res, { id, uri, title = '', artist = '', quality = 'auto', node, asDownload = false, filename = '' }) {
    const headers = { 'User-Agent': `Spotizen/${VERSION}` };
    if (req.headers.range) headers.Range = req.headers.range;

    // Abort the upstream request when the listener leaves (res 'close' is the reliable signal).
    const controller = new AbortController();
    res.on('close', () => {
      if (!res.writableFinished) controller.abort();
    });

    // Cached stream links expire: if the first try fails, drop the link and resolve a fresh one once.
    let resolved = null;
    let upstream = null;
    let lastStatus = 0;
    for (let attempt = 0; attempt < 2 && !upstream; attempt += 1) {
      resolved = await this.resolveUpstream({ id, uri, title, artist, quality, node });
      const candidate = await fetch(resolved.url, { headers, signal: controller.signal });
      if (candidate.ok || candidate.status === 206) {
        upstream = candidate;
      } else {
        lastStatus = candidate.status;
        this.urlCache.delete(`${id}::${quality}`);
        try {
          await candidate.body?.cancel();
        } catch {
          // ignore
        }
      }
    }
    if (!upstream) {
      res.status(502).json({ error: `Upstream audio returned HTTP ${lastStatus}` });
      return;
    }

    const mime = upstream.headers.get('content-type') || resolved.mimeType || 'audio/mp4';
    res.status(upstream.status);
    res.setHeader('Content-Type', mime);
    res.setHeader('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
    res.setHeader('X-Spotizen-Quality', resolved.qualityLabel);
    res.setHeader('X-Spotizen-Source', resolved.sourceName);
    if (asDownload) {
      res.setHeader('Content-Disposition', contentDisposition(filename || title || id, extensionForMime(mime)));
    }
    if (upstream.headers.get('content-length')) {
      res.setHeader('Content-Length', upstream.headers.get('content-length'));
    }
    if (upstream.headers.get('content-range')) {
      res.setHeader('Content-Range', upstream.headers.get('content-range'));
    }
    if (!upstream.body) {
      res.end();
      return;
    }
    const nodeStream = Readable.fromWeb(upstream.body);
    nodeStream.on('error', () => {
      if (!res.headersSent) res.status(500).end();
      else res.end();
    });
    nodeStream.pipe(res);
  }
}
