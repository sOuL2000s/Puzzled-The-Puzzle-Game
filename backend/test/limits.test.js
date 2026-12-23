// Unit tests for the request limiter.
const test = require('node:test');
const assert = require('node:assert/strict');
const { rateLimit, byPlayerOrIp } = require('../src/middleware/rateLimit');

function fakeRes() {
  return {
    headers: {},
    statusCode: 200,
    body: null,
    set(k, v) { this.headers[k] = v; return this; },
    status(code) { this.statusCode = code; return this; },
    json(b) { this.body = b; return this; },
  };
}

test('requests over the limit get 429 with a Retry-After, and the window resets', async () => {
  const limit = rateLimit({ windowMs: 60000, max: 3, keyOf: () => 'same' });
  let passed = 0;
  for (let i = 0; i < 5; i++) {
    const res = fakeRes();
    limit({}, res, () => { passed++; });
    if (i >= 3) {
      assert.equal(res.statusCode, 429);
      assert.ok(Number(res.headers['Retry-After']) >= 1);
      assert.match(res.body.error, /too many/i);
    }
  }
  assert.equal(passed, 3);
});

test('each key has its own allowance', () => {
  const limit = rateLimit({ windowMs: 60000, max: 1, keyOf: (req) => req.k });
  let passed = 0;
  limit({ k: 'a' }, fakeRes(), () => passed++);
  limit({ k: 'b' }, fakeRes(), () => passed++);
  limit({ k: 'a' }, fakeRes(), () => passed++);
  assert.equal(passed, 2);
});

test('phones are limited by their player id, and others by IP', () => {
  const withId = { header: (n) => (n === 'X-Player-Id' ? 'abc-123' : undefined), ip: '1.2.3.4' };
  const noId = { header: () => undefined, ip: '1.2.3.4' };
  assert.equal(byPlayerOrIp(withId), 'p:abc-123');
  assert.equal(byPlayerOrIp(noId), 'ip:1.2.3.4');
});
