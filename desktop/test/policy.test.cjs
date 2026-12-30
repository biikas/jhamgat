const test = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const { allowed, external, popout, restrictSession, restrictWindow } = require('../policy.cjs');

test('only jhamgat://app may be shown in the window', () => {
  for (const url of ['jhamgat://app/', 'jhamgat://app/chats', 'jhamgat://app/api/groups']) assert.ok(allowed(url), url);
  for (const url of ['jhamgat://evil/', 'https://web.jhamgat.com', 'http://103.198.9.103:7788/', 'file:///etc/passwd',
    'javascript:alert(1)', 'jhamgat://user:pw@app/', 'data:text/html,x', 'invalid']) assert.equal(allowed(url), false, url);
});

test('web links may go to the system browser, nothing else', () => {
  assert.ok(external('https://maps.google.com/?q=Patan'));
  assert.ok(external('http://example.org'));
  for (const url of ['file:///etc/passwd', 'javascript:alert(1)', 'smb://host/share', 'https://u:p@example.org', 'jhamgat://app/']) {
    assert.equal(external(url), false, url);
  }
});

test('popups are denied; clicked web links open outside; other navigation is blocked', () => {
  const contents = new EventEmitter();
  const opened = [];
  let handler;
  contents.setWindowOpenHandler = (h) => { handler = h; };
  restrictWindow(contents, (u) => opened.push(u));
  assert.deepEqual(handler({ url: 'https://example.org/' }), { action: 'deny' });
  assert.deepEqual(handler({ url: 'file:///x' }), { action: 'deny' });
  assert.deepEqual(opened, ['https://example.org/']);
  for (const name of ['will-navigate', 'will-frame-navigate', 'will-redirect']) {
    let blocked = 0;
    const preventDefault = () => blocked++;
    contents.emit(name, { url: 'jhamgat://app/chats', preventDefault });
    assert.equal(blocked, 0, name);
    contents.emit(name, { url: 'https://example.org', preventDefault });
    assert.equal(blocked, 1, name);
  }
  let webview = 0;
  contents.emit('will-attach-webview', { preventDefault: () => webview++ });
  assert.equal(webview, 1);
});

test('only a chat may pop out into its own window, with the app’s own window settings', () => {
  assert.ok(popout('jhamgat://app/chats?chat=12'));
  for (const url of ['jhamgat://app/chats?chat=0', 'jhamgat://app/chats?chat=1&x=2', 'jhamgat://app/?chat=1',
    'jhamgat://app/chats?chat=abc', 'https://evil.example/chats?chat=1', 'jhamgat://evil/chats?chat=1']) assert.equal(popout(url), false, url);
  const contents = new EventEmitter();
  let handler;
  contents.setWindowOpenHandler = (h) => { handler = h; };
  const opened = [];
  restrictWindow(contents, (u) => opened.push(u), () => ({ width: 460, webPreferences: { sandbox: true } }));
  assert.deepEqual(handler({ url: 'jhamgat://app/chats?chat=5' }),
    { action: 'allow', overrideBrowserWindowOptions: { width: 460, webPreferences: { sandbox: true } } });
  assert.deepEqual(handler({ url: 'jhamgat://app/api/groups' }), { action: 'deny' });
  assert.deepEqual(handler({ url: 'https://example.org/' }), { action: 'deny' });
  assert.deepEqual(opened, ['https://example.org/']);
});

test('microphone and camera: from the app only, after the OS says yes; nothing else', async () => {
  const session = new EventEmitter();
  let request, check;
  session.setPermissionRequestHandler = (h) => { request = h; };
  session.setPermissionCheckHandler = (h) => { check = h; };
  let osAnswer = true;
  restrictSession(session, async () => osAnswer);
  const ask = (details) => new Promise((done) => request(null, 'media', done, details));
  assert.equal(await ask({ requestingUrl: 'jhamgat://app/chats', mediaTypes: ['audio'] }), true);
  assert.equal(await ask({ requestingUrl: 'jhamgat://app/chats', mediaTypes: ['video'] }), true);
  assert.equal(await ask({ requestingUrl: 'jhamgat://app/chats', mediaTypes: ['audio', 'video'] }), true);
  assert.equal(await ask({ requestingUrl: 'https://example.org', mediaTypes: ['video'] }), false);
  assert.equal(await ask({ requestingUrl: 'jhamgat://app/chats', mediaTypes: [] }), false);
  assert.equal(await ask({ requestingUrl: 'https://example.org', mediaTypes: ['audio'] }), false);
  osAnswer = false;
  assert.equal(await ask({ requestingUrl: 'jhamgat://app/chats', mediaTypes: ['audio'] }), false);
  assert.equal(check(null, 'media', 'jhamgat://app', { mediaType: 'audio' }), true);
  assert.equal(check(null, 'media', 'jhamgat://app', { mediaType: 'video' }), true);
  assert.equal(check(null, 'media', 'https://example.org', { mediaType: 'video' }), false);
  assert.equal(check(null, 'media', 'https://example.org', { mediaType: 'audio' }), false);
});

test('only notifications, copying and full screen are granted, and only to the app', () => {
  const session = new EventEmitter();
  let request, check;
  session.setPermissionRequestHandler = (h) => { request = h; };
  session.setPermissionCheckHandler = (h) => { check = h; };
  restrictSession(session);
  const ask = (permission, url) => { let a; request(null, permission, (r) => { a = r; }, { requestingUrl: url }); return a; };
  assert.equal(ask('notifications', 'jhamgat://app/chats'), true);
  assert.equal(ask('notifications', 'https://example.org'), false);
  for (const p of ['geolocation', 'openExternal', 'midi', 'hid', 'serial']) assert.equal(ask(p, 'jhamgat://app/'), false, p);
  assert.equal(check(null, 'notifications', 'jhamgat://app'), true);
  assert.equal(check(null, 'media', 'jhamgat://app'), false);
});
