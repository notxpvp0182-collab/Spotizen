const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

function isInsideSpotifyWave(nx, ny) {
  const angle = -8.5 * Math.PI / 180;
  const rx = nx * Math.cos(angle) - ny * Math.sin(angle);
  const ry = nx * Math.sin(angle) + ny * Math.cos(angle);

  const waves = [
    { cy: 0.72, r: 1.12, w: 0.19, maxX: 0.56 },
    { cy: 0.78, r: 0.90, w: 0.165, maxX: 0.45 },
    { cy: 0.84, r: 0.68, w: 0.145, maxX: 0.34 }
  ];

  for (const wv of waves) {
    const dx = rx;
    const dy = ry - wv.cy;
    const dist = Math.sqrt(dx * dx + dy * dy);
    if (ry < 0.35 && Math.abs(rx) <= wv.maxX && Math.abs(dist - wv.r) <= wv.w / 2) {
      return true;
    }
    for (const sign of [-1, 1]) {
      const ex = sign * wv.maxX;
      const ey = wv.cy - Math.sqrt(Math.max(0, wv.r * wv.r - ex * ex));
      if (Math.sqrt((rx - ex) ** 2 + (ry - ey) ** 2) <= wv.w / 2) return true;
    }
  }
  return false;
}

function renderLauncherPixel(x, y, size) {
  const nx = ((x + 0.5) / size) * 2 - 1;
  const ny = ((y + 0.5) / size) * 2 - 1;
  if (Math.sqrt(nx * nx + ny * ny) > 0.95) return [0, 0, 0, 0];
  if (isInsideSpotifyWave(nx, ny)) return [8, 8, 10, 255];
  return [229, 9, 20, 255];
}

function renderNotifPixel(x, y, size) {
  const nx = ((x + 0.5) / size) * 2 - 1;
  const ny = ((y + 0.5) / size) * 2 - 1;
  if (isInsideSpotifyWave(nx * 0.85, ny * 0.85)) return [255, 255, 255, 255];
  return [0, 0, 0, 0];
}

const crcTable = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
  crcTable[n] = c >>> 0;
}
function crc32(buf) {
  let c = -1;
  for (let i = 0; i < buf.length; i++) c = (c >>> 8) ^ crcTable[(c ^ buf[i]) & 0xff];
  return (c ^ -1) >>> 0;
}
function makeChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const t = Buffer.from(type, 'ascii');
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([t, data])), 0);
  return Buffer.concat([len, t, data, crc]);
}

function createPng(size, pixelFn) {
  const raw = Buffer.alloc(size * (size * 4 + 1));
  let offset = 0;
  for (let y = 0; y < size; y++) {
    raw[offset++] = 0;
    for (let x = 0; x < size; x++) {
      const [r, g, b, a] = pixelFn(x, y, size);
      raw[offset++] = r;
      raw[offset++] = g;
      raw[offset++] = b;
      raw[offset++] = a;
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8;
  ihdr[9] = 6;
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    makeChunk('IHDR', ihdr),
    makeChunk('IDAT', zlib.deflateSync(raw)),
    makeChunk('IEND', Buffer.alloc(0))
  ]);
}

function createIco(size = 64) {
  const xorSize = size * size * 4;
  const totalRes = 40 + xorSize + (size * size) / 8;
  const buf = Buffer.alloc(22 + totalRes);
  buf.writeUInt16LE(1, 2);
  buf.writeUInt16LE(1, 4);
  buf[6] = size;
  buf[7] = size;
  buf.writeUInt16LE(1, 10);
  buf.writeUInt16LE(32, 12);
  buf.writeUInt32LE(totalRes, 14);
  buf.writeUInt32LE(22, 18);
  buf.writeUInt32LE(40, 22);
  buf.writeInt32LE(size, 26);
  buf.writeInt32LE(size * 2, 30);
  buf.writeUInt16LE(1, 34);
  buf.writeUInt16LE(32, 36);
  buf.writeUInt32LE(xorSize, 42);
  let offset = 62;
  for (let y = size - 1; y >= 0; y--) {
    for (let x = 0; x < size; x++) {
      const [r, g, b, a] = renderLauncherPixel(x, y, size);
      buf[offset++] = b;
      buf[offset++] = g;
      buf[offset++] = r;
      buf[offset++] = a;
    }
  }
  return buf;
}

const resBase = 'android/app/src/main/res';
if (fs.existsSync(resBase)) {
  const anyDpi = path.join(resBase, 'mipmap-anydpi-v26');
  if (fs.existsSync(anyDpi)) fs.rmSync(anyDpi, { recursive: true, force: true });

  for (const [folder, size] of [
    ['mipmap-mdpi', 48], ['mipmap-hdpi', 72], ['mipmap-xhdpi', 96],
    ['mipmap-xxhdpi', 144], ['mipmap-xxxhdpi', 192]
  ]) {
    const dir = path.join(resBase, folder);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'ic_launcher.png'), createPng(size, renderLauncherPixel));
  }

  const oldXml = path.join(resBase, 'drawable', 'ic_notification.xml');
  if (fs.existsSync(oldXml)) fs.rmSync(oldXml, { force: true });

  for (const [folder, size] of [
    ['drawable', 48], ['drawable-mdpi', 24], ['drawable-hdpi', 36],
    ['drawable-xhdpi', 48], ['drawable-xxhdpi', 72], ['drawable-xxxhdpi', 96]
  ]) {
    const dir = path.join(resBase, folder);
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(path.join(dir, 'ic_notification.png'), createPng(size, renderNotifPixel));
  }
  console.log('Generated Android launcher & monochrome ic_notification PNGs.');
}

const winRes = 'windows/runner/resources';
if (fs.existsSync(winRes)) {
  fs.writeFileSync(path.join(winRes, 'app_icon.ico'), createIco(64));
  console.log('Generated Windows app_icon.ico.');
}
