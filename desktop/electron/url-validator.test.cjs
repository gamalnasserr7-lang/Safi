'use strict';

// node --test desktop/electron/url-validator.test.cjs
//
// The same case list the Dart and Kotlin tests use, so the three
// implementations cannot drift apart without a test going red.

const test = require('node:test');
const assert = require('node:assert');
const { problem, assertHttpUrl, isLocalOrPrivateHost } = require('./url-validator.cjs');

const rejected = [
  'file:///etc/passwd',
  'file:///storage/emulated/0/DCIM/x.mp4',
  'content://media/external/video/media/42',
  'javascript:alert(1)',
  'intent://scan/#Intent;scheme=zxing;end',
  'ftp://example.com/video.mp4',
  'http://localhost:3000/video',
  'http://localhost/video',
  'http://foo.localhost/video',
  'http://127.0.0.1/video',
  'http://127.9.9.9:8080/video',
  'http://0.0.0.0/video',
  'http://10.0.0.5/video',
  'http://172.16.0.1/video',
  'http://172.31.255.254/video',
  'http://192.168.1.1/video',
  'http://169.254.1.1/video',
  'http://[::1]/video',
  'http://[::ffff:127.0.0.1]/video',
  // Node normalises the line above to this hex form before we ever see it.
  'http://[::ffff:7f00:1]/video',
  '--exec=touch /tmp/pwned',
  '-f mp4',
  '',
  '   ',
  'https://',
  'not a link',
  'https://exa\nmple.com/video',
  'https://exa\u0000mple.com/video',
];

const accepted = [
  'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
  'https://youtu.be/dQw4w9WgXcQ',
  'https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=42s',
  'https://www.facebook.com/watch?v=1234567890',
  'https://fb.watch/abcDEF123/',
  'https://www.tiktok.com/@safi.app/video/7312345678901234567',
  'https://vm.tiktok.com/ZMabc123/',
  'http://example.com/video.mp4',
  'https://172.32.0.1/video',
  'https://11.0.0.1/video',
  'https://192.169.0.1/video',
];

test('rejects what must never reach yt-dlp', () => {
  for (const url of rejected) {
    assert.ok(problem(url), `accepted ${JSON.stringify(url)}`);
    assert.throws(() => assertHttpUrl(url), `assertHttpUrl accepted ${JSON.stringify(url)}`);
  }
});

test('accepts real links', () => {
  for (const url of accepted) {
    assert.equal(problem(url), null, `rejected ${url}`);
    assert.ok(assertHttpUrl(url).startsWith('http'), url);
  }
});

test('the reasons are Arabic and specific', () => {
  assert.match(problem('file:///etc/passwd'), /http/);
  assert.match(problem('http://192.168.1.1/x'), /محلية/);
  assert.match(problem('--exec=rm -rf /'), /مش صحيح/);
});

test('private ranges are exact at the edges', () => {
  assert.equal(isLocalOrPrivateHost('172.15.255.255'), false);
  assert.equal(isLocalOrPrivateHost('172.16.0.0'), true);
  assert.equal(isLocalOrPrivateHost('172.31.255.255'), true);
  assert.equal(isLocalOrPrivateHost('172.32.0.0'), false);
  assert.equal(isLocalOrPrivateHost('192.168.255.255'), true);
  assert.equal(isLocalOrPrivateHost('192.169.0.0'), false);
  assert.equal(isLocalOrPrivateHost('10.255.255.255'), true);
  assert.equal(isLocalOrPrivateHost('11.0.0.0'), false);
});
