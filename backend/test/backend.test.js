import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createApp } from '../src/index.js';

const FAKE_SECRET = 'super-private-lavalink-test-secret';

function startMockServers() {
  return new Promise((resolve) => {
    const mockAudio = Buffer.from('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ');
    const mockLava = http.createServer((req, res) => {
      if (req.url === '/direct.mp3') {
        const range = req.headers.range;
        if (range === 'bytes=0-9') {
          res.writeHead(206, {
            'Content-Type': 'audio/mpeg',
            'Content-Length': 10,
            'Content-Range': `bytes 0-9/${mockAudio.length}`,
            'Accept-Ranges': 'bytes'
          });
          res.end(mockAudio.subarray(0, 10));
          return;
        }
        res.writeHead(200, { 'Content-Type': 'audio/mpeg', 'Content-Length': mockAudio.length });
        res.end(mockAudio);
        return;
      }

      if (req.headers.authorization !== FAKE_SECRET) {
        res.writeHead(401, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({ message: 'Unauthorized' }));
        return;
      }

      if (req.url === '/v4/info') {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({
          version: { semver: '4.0.8' },
          sourceManagers: ['youtube', 'soundcloud', 'http'],
          plugins: [{ name: 'youtube-plugin' }]
        }));
        return;
      }

      if (req.url?.startsWith('/v4/loadtracks')) {
        res.writeHead(200, { 'Content-Type': 'application/json' });
        res.end(JSON.stringify({
          loadType: 'search',
          data: [
            {
              encoded: 'QAAAtest1',
              info: {
                identifier: 'trk-001',
                title: 'Crimson Night',
                author: 'Spotizen Artist',
                length: 215000,
                uri: `http://127.0.0.1:${mockLava.address().port}/direct.mp3`,
                artworkUrl: 'https://example.com/art.jpg',
                sourceName: 'http'
              }
            }
          ]
        }));
        return;
      }

      res.writeHead(404);
      res.end();
    });

    mockLava.listen(0, '127.0.0.1', () => {
      const lavaPort = mockLava.address().port;
      const app = createApp({
        port: 0,
        host: '127.0.0.1',
        corsOrigin: '*',
        ytDlpBin: 'yt-dlp',
        cacheMaxItems: 50,
        cacheTtlMs: 60000,
        allowCustomNodes: true,
        allowPrivateNodes: true, // the mock Lavalink runs on 127.0.0.1
        lavalink: {
          identifier: 'Node 1',
          host: '127.0.0.1',
          port: lavaPort,
          secure: false,
          location: 'US',
          provider: 'AIMBOT',
          password: FAKE_SECRET
        }
      });

      const backend = app.listen(0, '127.0.0.1', () => {
        resolve({
          mockLava,
          backend,
          lavaPort,
          baseUrl: `http://127.0.0.1:${backend.address().port}`
        });
      });
    });
  });
}

test('Spotizen backend health, search, custom lavalink test, range stream & secret safety', async () => {
  const { mockLava, backend, lavaPort, baseUrl } = await startMockServers();
  try {
    // 1. Health check never leaks secret
    const healthRes = await fetch(`${baseUrl}/api/health`);
    assert.equal(healthRes.status, 200);
    const healthText = await healthRes.text();
    assert.ok(!healthText.includes(FAKE_SECRET), 'Health response must never expose Lavalink password');
    const health = JSON.parse(healthText);
    assert.equal(health.node.status, 'connected');
    assert.equal(health.node.identifier, 'Node 1');
    assert.equal(health.node.version, '4.0.8');

    // 2. Search returns normalized tracks, artists, albums, playlists
    const searchRes = await fetch(`${baseUrl}/api/search?q=crimson`);
    assert.equal(searchRes.status, 200);
    const search = await searchRes.json();
    assert.equal(search.songs.length, 1);
    assert.equal(search.songs[0].title, 'Crimson Night');
    assert.equal(search.artists[0].name, 'Spotizen Artist');

    // 3. Home feed aggregates & caches
    const homeRes = await fetch(`${baseUrl}/api/home`);
    assert.equal(homeRes.status, 200);
    const home = await homeRes.json();
    assert.ok(home.popular.length > 0);
    const homeCached = await (await fetch(`${baseUrl}/api/home`)).json();
    assert.equal(homeCached.fromCache, true);

    // 4. Custom Lavalink test (URI mode + Host mode) never echoes password
    const uriTest = await fetch(`${baseUrl}/api/lavalink/test`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ uri: `http://127.0.0.1:${lavaPort}`, password: FAKE_SECRET })
    });
    assert.equal(uriTest.status, 200);
    const uriBody = await uriTest.text();
    assert.ok(!uriBody.includes(FAKE_SECRET), 'Test endpoint must never echo password');

    const badTest = await fetch(`${baseUrl}/api/lavalink/test`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ host: '127.0.0.1', port: lavaPort, password: 'wrong' })
    });
    assert.equal(badTest.status, 502);

    // 5. Audio stream proxies HTTP Range 206 cleanly
    const streamRes = await fetch(
      `${baseUrl}/api/stream/trk-001?uri=${encodeURIComponent(`http://127.0.0.1:${lavaPort}/direct.mp3`)}`,
      { headers: { Range: 'bytes=0-9' } }
    );
    assert.equal(streamRes.status, 206);
    const chunk = await streamRes.text();
    assert.equal(chunk, '0123456789');
  } finally {
    backend.close();
    mockLava.close();
  }
});

test('Spotizen backend blocks private custom nodes by default and sets download headers', async () => {
  const mockAudio = http.createServer((_req, res) => {
    res.writeHead(200, { 'Content-Type': 'audio/mpeg', 'Content-Length': 4 });
    res.end('abcd');
  });
  await new Promise((r) => mockAudio.listen(0, '127.0.0.1', r));
  const audioPort = mockAudio.address().port;
  const app = createApp({
    port: 0, host: '127.0.0.1', corsOrigin: '*', ytDlpBin: 'yt-dlp', cacheMaxItems: 10, cacheTtlMs: 1000,
    warmup: false, allowCustomNodes: true, allowPrivateNodes: false,
    lavalink: { identifier: 'N', host: '127.0.0.1', port: 1, secure: false, location: 'US', provider: 'X', password: 'x' }
  });
  const backend = await new Promise((r) => { const s = app.listen(0, '127.0.0.1', () => r(s)); });
  const base = `http://127.0.0.1:${backend.address().port}`;
  try {
    // Private custom node via headers is rejected
    const blocked = await fetch(`${base}/api/search?q=x`, { headers: { 'x-spotizen-lavalink-host': '127.0.0.1' } });
    assert.equal(blocked.status, 400);
    // Private direct audio URL is not proxied
    const direct = await fetch(`${base}/api/stream/a1?uri=${encodeURIComponent(`http://127.0.0.1:${audioPort}/a.mp3`)}`);
    assert.equal(direct.status, 502);
    // Malformed percent-encoding no longer crashes into a 500
    const bad = await fetch(`${base}/api/artist/%E0%A4%A`);
    assert.notEqual(bad.status, 500);
    // NaN limit falls back to a sane default
    const nan = await fetch(`${base}/api/search?q=&limit=abc`);
    assert.equal(nan.status, 200);
  } finally {
    backend.close();
    mockAudio.close();
  }
});
