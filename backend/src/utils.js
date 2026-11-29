import dns from 'node:dns/promises';
import net from 'node:net';

/** decodeURIComponent that never throws on malformed input. */
export function safeDecode(value) {
  const text = String(value ?? '');
  try {
    return decodeURIComponent(text);
  } catch {
    return text;
  }
}

/** Parses an integer query value and clamps it; falls back to `fallback` for NaN/empty. */
export function clampInt(value, fallback, min, max) {
  const n = Number.parseInt(String(value ?? ''), 10);
  if (!Number.isFinite(n)) return fallback;
  return Math.min(max, Math.max(min, n));
}

/** Makes a string safe for use as a download file name. */
export function sanitizeFilename(name, fallback = 'track') {
  const cleaned = String(name || '')
    .replace(/[\u0000-\u001f\u007f]/g, '')
    .replace(/[\\/:*?"<>|]+/g, ' ')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 120);
  return cleaned || fallback;
}

export function extensionForMime(mime) {
  const m = String(mime || '').toLowerCase();
  if (m.includes('mpeg') || m.includes('mp3')) return 'mp3';
  if (m.includes('ogg') || m.includes('opus')) return 'ogg';
  if (m.includes('webm')) return 'webm';
  if (m.includes('flac')) return 'flac';
  if (m.includes('wav')) return 'wav';
  return 'm4a';
}

export function contentDisposition(filename, ext) {
  const full = `${sanitizeFilename(filename)}.${ext}`;
  const ascii = full.replace(/[^\x20-\x7e]/g, '_').replace(/"/g, '');
  return `attachment; filename="${ascii}"; filename*=UTF-8''${encodeURIComponent(full)}`;
}

/** True for loopback, private, link-local, CGNAT and other non-public addresses. */
export function isPrivateAddress(address) {
  const ip = String(address || '').toLowerCase();
  const family = net.isIP(ip);
  if (family === 4) {
    const [a, b] = ip.split('.').map(Number);
    return (
      a === 0 ||
      a === 10 ||
      a === 127 ||
      (a === 100 && b >= 64 && b <= 127) ||
      (a === 169 && b === 254) ||
      (a === 172 && b >= 16 && b <= 31) ||
      (a === 192 && b === 168) ||
      a >= 224
    );
  }
  if (family === 6) {
    if (ip === '::' || ip === '::1') return true;
    const mapped = /^::ffff:(\d+\.\d+\.\d+\.\d+)$/.exec(ip);
    if (mapped) return isPrivateAddress(mapped[1]);
    return /^f[cd]/.test(ip) || /^fe[89ab]/.test(ip);
  }
  return false;
}

export function isPrivateHostname(hostname) {
  const host = String(hostname || '').toLowerCase().replace(/^\[|\]$/g, '').replace(/\.$/, '');
  if (!host) return true;
  if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.local') || host.endsWith('.internal')) {
    return true;
  }
  return isPrivateAddress(host);
}

/**
 * Throws if the host (or any address it resolves to) is not a public internet address.
 * Used for hosts/URLs that come from the app, so the server can't be used to reach internal services.
 */
export async function assertPublicHost(hostname) {
  if (isPrivateHostname(hostname)) throw new Error('Private or local addresses are not allowed');
  const host = String(hostname).replace(/^\[|\]$/g, '');
  if (net.isIP(host)) return;
  let records;
  try {
    records = await dns.lookup(host, { all: true });
  } catch {
    throw new Error('Host could not be resolved');
  }
  if (records.some((r) => isPrivateAddress(r.address))) {
    throw new Error('Private or local addresses are not allowed');
  }
}

export async function assertPublicUrl(urlString) {
  let parsed;
  try {
    parsed = new URL(String(urlString));
  } catch {
    throw new Error('Invalid URL');
  }
  if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
    throw new Error('Only http:// and https:// are allowed');
  }
  await assertPublicHost(parsed.hostname);
  return parsed;
}
