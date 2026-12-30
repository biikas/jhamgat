// Run after npm run build, with a Flutter release in public/app.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { readFileSync } from 'node:fs';

test('QR login and Flutter boot with a simulated approval', { timeout: 20000 }, async t => {
  const mock = createServer((req, res) => {
    res.setHeader('Content-Type', 'application/json');
    if (req.url === '/api/link/start') {
      res.end(JSON.stringify({ linkId: 'sample', pollSecret: 'test-poll-secret', qr: 'jhamgat-link:sample.test', ttlSeconds: 60 }));
    } else if (req.url === '/api/link/poll') {
      res.end(JSON.stringify({ status: 'LINKED', token: 'test-session', expiresAt: new Date(Date.now()+60000).toISOString() }));
    } else res.writeHead(404).end();
  });
  mock.listen(0, '127.0.0.1');
  await once(mock, 'listening');
  t.after(() => mock.close());
  const port = process.env.TEST_PORT || '18544';
  const origin = 'http://127.0.0.1:' + port;
  const server = spawn(process.execPath, ['node_modules/next/dist/bin/next', 'start', '-H', '127.0.0.1', '-p', port], {
    env: { ...process.env, WEB_ORIGIN: origin, WEB_PROXY_SECRET: 'x'.repeat(40),
      JHAMGAT_API_ORIGIN: 'http://127.0.0.1:' + mock.address().port }
  });
  t.after(() => server.kill());
  for await (const chunk of server.stdout) {
    if (chunk.toString().includes('Ready in')) break;
  }
  assert.equal(server.exitCode, null);
  const login = await (await fetch(origin)).text();
  assert.doesNotMatch(login, /<script[^>]+src=|__APP_VERSION__|__LOGIN_CSS__/);
  const version = readFileSync('public/app/VERSION', 'utf8').trim();
  assert.ok(login.includes("location.replace('/chats')"));
  assert.equal((await fetch(origin + '/chats', {redirect:'manual'})).status, 307);
  const post = (action, cookie = '', from = origin) => fetch(origin + '/bff/link/' + action,
    { method: 'POST', headers: { origin: from, cookie } });
  assert.equal((await post('start', '', 'https://example.com')).status, 403);
  const start = await post('start');
  const data = await start.json();
  assert.match(data.image, /^data:image\/png;base64,/);
  assert.ok(!JSON.stringify(data).includes('test-poll-secret'));
  const pollCookie = start.headers.get('set-cookie');
  assert.match(pollCookie, /HttpOnly/i);
  const poll = await post('poll', pollCookie.split(';')[0]);
  assert.deepEqual(await poll.json(), { status: 'LINKED' });
  const session = poll.headers.get('set-cookie');
  assert.match(session, /HttpOnly/i);
  const redirect = await fetch(origin, { redirect: 'manual', headers: { cookie: session.split(';')[0] } });
  assert.equal(redirect.status, 307);
  assert.equal(redirect.headers.get('location'), '/chats');
  const chat = await fetch(origin + '/chats', {headers: {cookie: session.split(';')[0]}});
  assert.equal(chat.status, 200);
  assert.match(chat.headers.get('cache-control'), /no-store/);
  assert.match(await chat.text(), /Chats · Jhamgat/);
  const launch = await fetch(origin + '/app');
  assert.match(launch.headers.get('cache-control'), /no-store/);
  const html = await launch.text();
  assert.ok(html.includes('/app/' + version + '/'));
  assert.match(html, /_flutter.loader.load/);
  assert.match(html, /startup-worker.js/);
  assert.match(html, /Try again/);
  assert.doesNotMatch(html, /__JW_HINTS__/);
  const worker = await fetch(origin + '/startup-worker.js');
  assert.match(worker.headers.get('content-type'), /javascript/);
  const modulePath = '/app/' + version + '/canvaskit/skwasm.js';
  const backup = await fetch(origin + '/startup' + modulePath + '/asset');
  assert.equal(backup.status, 200);
  assert.match(backup.headers.get('content-type'), /javascript/);
  assert.equal(await backup.text(), readFileSync('public' + modulePath, 'utf8'));
  assert.doesNotMatch(html, /src="flutter_bootstrap.js"/);
});
