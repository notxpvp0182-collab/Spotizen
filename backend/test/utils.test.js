import test from 'node:test';
import assert from 'node:assert/strict';
import {
  clampInt, contentDisposition, extensionForMime, isPrivateAddress, isPrivateHostname, safeDecode, sanitizeFilename
} from '../src/utils.js';

test('clampInt handles NaN, ranges and fallbacks', () => {
  assert.equal(clampInt('abc', 20, 1, 30), 20);
  assert.equal(clampInt(undefined, 12, 4, 25), 12);
  assert.equal(clampInt('999', 20, 1, 30), 30);
  assert.equal(clampInt('-5', 0, 0, 100), 0);
  assert.equal(clampInt('7', 20, 1, 30), 7);
});

test('safeDecode never throws', () => {
  assert.equal(safeDecode('a%20b'), 'a b');
  assert.equal(safeDecode('%E0%A4%A'), '%E0%A4%A');
});

test('private address detection', () => {
  for (const ip of ['127.0.0.1', '10.1.2.3', '192.168.0.9', '172.16.5.5', '169.254.169.254', '100.64.0.1', '0.0.0.0', '::1', 'fd00::1', 'fe80::1', '::ffff:127.0.0.1']) {
    assert.equal(isPrivateAddress(ip), true, ip);
  }
  for (const ip of ['8.8.8.8', '1.1.1.1', '172.32.0.1', '2606:4700:4700::1111']) {
    assert.equal(isPrivateAddress(ip), false, ip);
  }
  assert.equal(isPrivateHostname('localhost'), true);
  assert.equal(isPrivateHostname('box.local'), true);
  assert.equal(isPrivateHostname('ms1.nexiohost.in'), false);
});

test('download filenames are safe', () => {
  assert.equal(sanitizeFilename('A/B:C*?"<>|'), 'A B C');
  assert.equal(sanitizeFilename(''), 'track');
  assert.equal(extensionForMime('audio/mpeg'), 'mp3');
  assert.equal(extensionForMime('audio/mp4'), 'm4a');
  const cd = contentDisposition('Song - Artist', 'm4a');
  assert.ok(cd.startsWith('attachment; filename="Song - Artist.m4a"'));
});
