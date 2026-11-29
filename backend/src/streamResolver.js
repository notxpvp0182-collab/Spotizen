import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { Readable } from 'node:stream';
import { LRUCache } from 'lru-cache';

const execFileAsync = promisify(execFile);

export class StreamResolver {
  constructor({ ytDlpBin = 'yt-dlp', lavalinkClient }) {
    this.ytDlpBin = ytDlpBin;
    this.lavalinkClient = lavalinkClient;
    this.urlCache = new LRUCache({
      max: 250,
      ttl: 25 * 60 * 1000
    });
  }

  async resolveUpstream({ id, uri, quality = 'auto', node }) {
    const cacheKey = `${id}::${quality}`;
    const cached = this.urlCache.get(cacheKey);
    if (cached) return cached;

    let trackUri = uri;
    let directUrl = null;
    let sourceName = 'http';
    let title = '';
    let artist = '';

    if (!trackUri || !/^https?:\/\//i.test(trackUri) || !/\.(mp3|m4a|aac|ogg|opus)(\?.*)?$/i.test(trackUri)) {
      try {
        const loaded = await this.lavalinkClient.loadTracks(trackUri || id, node);
        if (loaded.tracks.length > 0) {
          trackUri = loaded.tracks[0].uri || trackUri;
          directUrl = loaded.tracks[0].directUrl;
          sourceName = loaded.tracks[0].sourceName;
          title = loaded.tracks[0].title || '';
          artist = loaded.tracks[0].artist || '';
        }
      } catch {}
    }

    if (directUrl && /^https?:\/\//i.test(directUrl)) {
      const entry = { url: directUrl, qualityLabel: 'Direct Source', sourceName };
      this.urlCache.set(cacheKey, entry);
      return entry;
    }

    if (trackUri && (/\.(mp3|m4a|aac|ogg|opus|wav|flac)(\?.*)?$/i.test(trackUri) || sourceName === 'http')) {
      const entry = { url: trackUri, qualityLabel: 'Original Stream', sourceName };
      this.urlCache.set(cacheKey, entry);
      return entry;
    }

    // 1. Pure Node.js High-Speed Audio Resolution (No yt-dlp needed on Pterodactyl!)
    const query = `${title} ${artist}`.trim() || id;
    const saavn = await this._trySaavn(query, quality);
    if (saavn) {
      this.urlCache.set(cacheKey, saavn);
      return saavn;
    }

    const ytId = this._extractYtId(id, trackUri);
    if (ytId) {
      const piped = await this._tryPiped(ytId);
      if (piped) {
        this.urlCache.set(cacheKey, piped);
        return piped;
      }
    }

    // 2. Fallback to yt-dlp if installed on host
    if (trackUri) {
      try {
        const selector = quality === 'saver'
          ? 'worstaudio[ext=m4a]/bestaudio[abr<=96]/bestaudio'
          : 'bestaudio[ext=m4a]/bestaudio[acodec^=mp4a]/bestaudio';
        const { stdout } = await execFileAsync(
          this.ytDlpBin,
          ['--no-playlist', '--no-warnings', '-f', selector, '--print', '%(ext)s|%(abr)s|%(url)s', trackUri],
          { timeout: 12000, maxBuffer: 1024 * 1024 }
        );
        const line = stdout.trim().split('\n').pop() || '';
        const parts = line.split('|');
        const resolvedUrl = parts.slice(2).join('|').trim();
        if (resolvedUrl && /^https?:\/\//i.test(resolvedUrl)) {
          const entry = { url: resolvedUrl, qualityLabel: 'M4A Stream', sourceName };
          this.urlCache.set(cacheKey, entry);
          return entry;
        }
      } catch {}
    }

    throw new Error('Upstream audio stream could not be resolved');
  }

  async _trySaavn(query, quality) {
    if (!query) return null;
    const urls = [
      `https://saavn.sumit.co/api/search/songs?query=${encodeURIComponent(query)}&limit=2`,
      `https://jiosaavn-api-privatecvc2.vercel.app/search/songs?query=${encodeURIComponent(query)}&limit=2`
    ];
    for (const u of urls) {
      try {
        const res = await fetch(u, { signal: AbortSignal.timeout(3500) });
        if (!res.ok) continue;
        const json = await res.json();
        const list = json?.data?.results;
        if (!Array.isArray(list) || list.length === 0) continue;
        const dl = list[0]?.downloadUrl;
        if (!Array.isArray(dl) || dl.length === 0) continue;
        const target = quality === 'saver' ? '96kbps' : '320kbps';
        let bestUrl = null;
        for (const item of dl) {
          const link = item?.url || item?.link;
          if (link) {
            bestUrl = link;
            if (item?.quality === target) break;
          }
        }
        if (bestUrl) return { url: bestUrl, qualityLabel: `AAC ${target}`, sourceName: 'lavalink-cdn' };
      } catch {}
    }
    return null;
  }

  _extractYtId(id, uri) {
    if (/^[a-zA-Z0-9_-]{11}$/.test(id || '')) return id;
    const m = /(?:v=|youtu\.be\/)([a-zA-Z0-9_-]{11})/.exec(uri || '');
    return m ? m[1] : null;
  }

  async _tryPiped(videoId) {
    const hosts = [
      'https://pipedapi.kavin.rocks',
      'https://api.piped.private.coffee',
      'https://pipedapi.adminforge.de'
    ];
    for (const h of hosts) {
      try {
        const res = await fetch(`${h}/streams/${videoId}`, { signal: AbortSignal.timeout(3500) });
        if (!res.ok) continue;
        const data = await res.json();
        const streams = data?.audioStreams || [];
        const m4a = streams.find((s) => String(s?.mimeType).includes('mp4')) || streams[0];
        if (m4a?.url) {
          return { url: m4a.url, qualityLabel: 'M4A Stream', sourceName: 'youtube' };
        }
      } catch {}
    }
    return null;
  }

  async pipeStream(req, res, { id, uri, quality = 'auto', node }) {
    const resolved = await this.resolveUpstream({ id, uri, quality, node });
    const headers = { 'User-Agent': 'Spotizen/1.1.0' };
    if (req.headers.range) headers.Range = req.headers.range;

    const controller = new AbortController();
    req.on('close', () => controller.abort());

    const upstream = await fetch(resolved.url, { headers, signal: controller.signal });
    if (!upstream.ok && upstream.status !== 206) {
      this.urlCache.delete(`${id}::${quality}`);
      res.status(502).json({ error: `Upstream audio returned HTTP ${upstream.status}` });
      return;
    }

    res.status(upstream.status);
    res.setHeader('Content-Type', upstream.headers.get('content-type') || 'audio/mp4');
    res.setHeader('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
    res.setHeader('X-Spitizen-Quality', resolved.qualityLabel);
    res.setHeader('X-Spitizen-Source', resolved.sourceName);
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
