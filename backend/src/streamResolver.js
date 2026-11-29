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
      max: 150,
      ttl: 20 * 60 * 1000 // 20 minutes
    });
  }

  async resolveUpstream({ id, uri, quality = 'auto', node }) {
    const cacheKey = `${id}::${quality}`;
    const cached = this.urlCache.get(cacheKey);
    if (cached) return cached;

    let trackUri = uri;
    let directUrl = null;
    let sourceName = 'http';

    if (!trackUri || !/^https?:\/\//i.test(trackUri)) {
      const loaded = await this.lavalinkClient.loadTracks(id, node);
      if (loaded.tracks.length > 0) {
        trackUri = loaded.tracks[0].uri;
        directUrl = loaded.tracks[0].directUrl;
        sourceName = loaded.tracks[0].sourceName;
      }
    }

    if (directUrl && /^https?:\/\//i.test(directUrl)) {
      const entry = { url: directUrl, qualityLabel: 'Source Direct', sourceName };
      this.urlCache.set(cacheKey, entry);
      return entry;
    }

    if (!trackUri) {
      throw new Error('Track URI could not be resolved from Lavalink');
    }

    if (/\.(mp3|m4a|aac|ogg|opus|wav|flac)(\?.*)?$/i.test(trackUri) || sourceName === 'http') {
      const entry = { url: trackUri, qualityLabel: 'Original Stream', sourceName };
      this.urlCache.set(cacheKey, entry);
      return entry;
    }

    // Resolve direct native audio URL without re-encoding via yt-dlp
    // M4A/AAC plays natively on both Android ExoPlayer and Windows WinRT MediaPlayer
    const selector = quality === 'saver'
      ? 'worstaudio[ext=m4a]/bestaudio[abr<=96]/bestaudio'
      : 'bestaudio[ext=m4a]/bestaudio[acodec^=mp4a]/bestaudio';

    const { stdout } = await execFileAsync(
      this.ytDlpBin,
      [
        '--no-playlist',
        '--no-warnings',
        '-f',
        selector,
        '--print',
        '%(ext)s|%(abr)s|%(url)s',
        trackUri
      ],
      { timeout: 15000, maxBuffer: 1024 * 1024 }
    );

    const line = stdout.trim().split('\n').pop() || '';
    const parts = line.split('|');
    const resolvedUrl = parts.slice(2).join('|').trim();
    if (!resolvedUrl || !/^https?:\/\//i.test(resolvedUrl)) {
      throw new Error('Upstream audio URL unavailable for this track');
    }

    const ext = (parts[0] || 'audio').toUpperCase();
    const abrNum = Math.round(Number(parts[1] || 0));
    const qualityLabel = abrNum > 0 ? `${ext} ${abrNum} kbps` : `${ext} Source`;

    const entry = { url: resolvedUrl, qualityLabel, sourceName };
    this.urlCache.set(cacheKey, entry);
    return entry;
  }

  async pipeStream(req, res, { id, uri, quality = 'auto', node }) {
    const resolved = await this.resolveUpstream({ id, uri, quality, node });
    const headers = { 'User-Agent': 'Spitizen/1.0.0' };
    if (req.headers.range) {
      headers.Range = req.headers.range;
    }

    const controller = new AbortController();
    req.on('close', () => controller.abort());

    const upstream = await fetch(resolved.url, { headers, signal: controller.signal });
    if (!upstream.ok && upstream.status !== 206) {
      this.urlCache.delete(`${id}::${quality}`);
      res.status(502).json({ error: `Upstream audio returned HTTP ${upstream.status}` });
      return;
    }

    const contentType = upstream.headers.get('content-type') || 'audio/mp4';
    res.status(upstream.status);
    res.setHeader('Content-Type', contentType);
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
