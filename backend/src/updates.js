import { Readable } from 'node:stream';
import { VERSION } from './version.js';

const GITHUB_API = 'https://api.github.com';
const CACHE_MS = 2 * 60 * 1000;

function versionParts(v) {
  return String(v || '')
    .replace(/^v/i, '')
    .split('+')[0]
    .split('.')
    .map((n) => Number.parseInt(n, 10) || 0);
}

export function isNewerVersion(candidate, current) {
  const a = versionParts(candidate);
  const b = versionParts(current);
  for (let i = 0; i < Math.max(a.length, b.length); i += 1) {
    const x = a[i] || 0;
    const y = b[i] || 0;
    if (x !== y) return x > y;
  }
  return false;
}

function pickAsset(assets, platform) {
  const list = Array.isArray(assets) ? assets : [];
  if (platform === 'windows') {
    return (
      list.find((a) => /setup.*\.exe$/i.test(a.name)) ||
      list.find((a) => /\.exe$/i.test(a.name)) ||
      null
    );
  }
  return list.find((a) => /\.apk$/i.test(a.name)) || null;
}

/**
 * App updates from a PRIVATE GitHub repo.
 * The GitHub token lives only in the server .env (GITHUB_TOKEN) and is never sent to the app.
 * Mark a release as a forced update by writing [mandatory] in its release notes.
 */
export class UpdateService {
  constructor({ token = '', repo = '' } = {}) {
    this.token = String(token || '').trim();
    this.repo = String(repo || '').trim();
    this.cache = null;
  }

  get configured() {
    return Boolean(this.token && /^[\w.-]+\/[\w.-]+$/.test(this.repo));
  }

  _headers(extra = {}) {
    return {
      Authorization: `Bearer ${this.token}`,
      'User-Agent': `Spotizen-Backend/${VERSION}`,
      'X-GitHub-Api-Version': '2022-11-28',
      ...extra
    };
  }

  async latestRelease() {
    if (this.cache && Date.now() - this.cache.at < CACHE_MS) return this.cache.data;
    const res = await fetch(`${GITHUB_API}/repos/${this.repo}/releases/latest`, {
      headers: this._headers({ Accept: 'application/vnd.github+json' }),
      signal: AbortSignal.timeout(8000)
    });
    if (!res.ok) throw new Error(`GitHub returned HTTP ${res.status}`);
    const data = await res.json();
    this.cache = { at: Date.now(), data };
    return data;
  }

  async check(platform, currentVersion) {
    const release = await this.latestRelease();
    const asset = pickAsset(release.assets, platform);
    const version = String(release.tag_name || '').replace(/^v/i, '');
    const notes = String(release.body || '');
    const available = Boolean(asset) && isNewerVersion(version, currentVersion);
    return {
      updateAvailable: available,
      version,
      notes: notes.replace(/\[mandatory\]/gi, '').trim().slice(0, 1500),
      mandatory: available && /\[mandatory\]/i.test(notes),
      sizeBytes: asset ? asset.size : 0,
      downloadPath: `/api/update/download/${platform}`
    };
  }

  async pipeAsset(req, res, platform) {
    const release = await this.latestRelease();
    const asset = pickAsset(release.assets, platform);
    if (!asset) {
      res.status(404).json({ error: 'No installer found for this platform' });
      return;
    }
    const headers = this._headers({ Accept: 'application/octet-stream' });
    if (req.headers.range) headers.Range = req.headers.range;

    const controller = new AbortController();
    res.on('close', () => {
      if (!res.writableFinished) controller.abort();
    });

    // fetch drops the Authorization header when GitHub redirects to its file storage, which is what we want.
    const upstream = await fetch(`${GITHUB_API}/repos/${this.repo}/releases/assets/${asset.id}`, {
      headers,
      signal: controller.signal,
      redirect: 'follow'
    });
    if (!upstream.ok && upstream.status !== 206) {
      res.status(502).json({ error: `GitHub returned HTTP ${upstream.status}` });
      return;
    }

    res.status(upstream.status);
    res.setHeader('Content-Type', platform === 'windows' ? 'application/octet-stream' : 'application/vnd.android.package-archive');
    res.setHeader('Content-Disposition', `attachment; filename="${asset.name}"`);
    res.setHeader('Accept-Ranges', upstream.headers.get('accept-ranges') || 'bytes');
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
    const stream = Readable.fromWeb(upstream.body);
    stream.on('error', () => res.end());
    stream.pipe(res);
  }
}
