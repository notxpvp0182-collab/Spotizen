import fs from 'node:fs';
import path from 'node:path';

const ERROR_LOG_PATH = path.resolve(process.cwd(), 'error.txt');
const MAX_LOG_BYTES = 2 * 1024 * 1024; // 2 MB cap so disk never fills

function sanitize(text) {
  let out = String(text ?? '');
  const secret = process.env.LAVALINK_PASSWORD;
  if (secret && secret.length > 2) {
    out = out.split(secret).join('[REDACTED]');
  }
  out = out.replace(/(authorization|x-spotizen-lavalink-auth)["']?\s*[:=]\s*["']?[^\s,"'}]+/gi, '$1: [REDACTED]');
  return out;
}

function rotateIfNeeded() {
  try {
    if (fs.existsSync(ERROR_LOG_PATH)) {
      const stat = fs.statSync(ERROR_LOG_PATH);
      if (stat.size > MAX_LOG_BYTES) {
        const content = fs.readFileSync(ERROR_LOG_PATH, 'utf8');
        fs.writeFileSync(ERROR_LOG_PATH, content.slice(-262144), 'utf8');
      }
    }
  } catch {}
}

export function logInfo(context, message) {
  const ts = new Date().toISOString();
  console.log(`[${ts}] [INFO] [${context}] ${sanitize(message)}`);
}

export function logError(context, err, extra = null) {
  const ts = new Date().toISOString();
  const msg = err instanceof Error ? err.message : String(err ?? 'Unknown error');
  const stack = err instanceof Error && err.stack ? `\n${err.stack}` : '';
  const meta = extra ? `\nMeta: ${JSON.stringify(extra)}` : '';
  const entry = `[${ts}] [ERROR] [${context}] ${sanitize(msg)}${sanitize(meta)}${sanitize(stack)}\n${'-'.repeat(72)}\n`;

  console.error(entry);
  try {
    rotateIfNeeded();
    fs.appendFileSync(ERROR_LOG_PATH, entry, 'utf8');
  } catch {}
}
