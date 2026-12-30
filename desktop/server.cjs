// The desktop app's own "server": everything the pages fetch from jhamgat://app/ is answered here, in the main
// process. Pages never see the sign-in token. It lives only here, saved to disk encrypted by the OS (Keychain on
// macOS, DPAPI on Windows), and is added to each API request on its way to the Jhamgat server.
const fs = require('node:fs');
const path = require('node:path');
const { app, safeStorage } = require('electron');
const QRCode = require('qrcode');

const { ORIGIN } = require('./origin.cjs');
/** The Jhamgat API: the server's public IP, as the phone app uses. Override with JHAMGAT_API or api.json. */
const DEFAULT_API = 'http://103.198.9.103:7788';
const MAX_UPLOAD = 50 * 1024 * 1024;
/** Never reachable from the pages: sign-in codes and linking go through /bff here; the rest is not for clients. */
const DENY = [/^auth\/otp/, /^link\//, /^dev\//, /^admin/, /^support\/recovery/];

function apiBase() {
  if (process.env.JHAMGAT_API) return process.env.JHAMGAT_API.replace(/\/+$/, '');
  try {
    const c = JSON.parse(fs.readFileSync(path.join(app.getPath('userData'), 'api.json'), 'utf8'));
    if (typeof c.api === 'string' && /^https?:\/\/[^/]+$/.test(c.api.replace(/\/+$/, ''))) return c.api.replace(/\/+$/, '');
  } catch {}
  return DEFAULT_API;
}

/** "Mozilla/5.0 (Windows NT 10.0; Win64; x64) … JhamgatDesktop/0.2.0": the server names the device from this. */
function userAgent() {
  const os = process.platform === 'win32' ? 'Windows NT 10.0; Win64; x64'
    : process.platform === 'darwin' ? 'Macintosh; Intel Mac OS X 10_15_7' : 'X11; Linux x86_64';
  return `Mozilla/5.0 (${os}) AppleWebKit/537.36 (KHTML, like Gecko) JhamgatDesktop/${app.getVersion()} Chrome/${process.versions.chrome} Electron/${process.versions.electron} Safari/537.36`;
}

// ---- the token ----------------------------------------------------------------------------------------------
let token = null;
const tokenFile = () => path.join(app.getPath('userData'), 'session.bin');

async function loadToken() {
  try {
    const raw = fs.readFileSync(tokenFile());
    if (!(await safeStorage.isAsyncEncryptionAvailable())) return void (token = null);
    const { result, shouldReEncrypt } = await safeStorage.decryptStringAsync(raw);
    token = result || null;
    if (token && shouldReEncrypt) await saveToken(token);
  } catch {
    token = null;
  }
}

async function saveToken(t) {
  token = t;
  try {
    // No OS encryption (some Linux desktops): keep it in memory only; sign in again next launch.
    if (await safeStorage.isAsyncEncryptionAvailable()) {
      const data = await safeStorage.encryptStringAsync(t);
      if (token === t) fs.writeFileSync(tokenFile(), data, { mode: 0o600 });
    }
  } catch {}
}

function forgetToken() {
  token = null;
  try { fs.rmSync(tokenFile(), { force: true }); } catch {}
}

const signedIn = () => !!token;

// ---- helpers ------------------------------------------------------------------------------------------------
const json = (body, status = 200, extra = {}) => new Response(JSON.stringify(body), {
  status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store', ...extra },
});
const offline = () => json({ code: 'OFFLINE', message: 'Can’t reach Jhamgat. Check your internet connection.' }, 502);

async function upstream(p, init = {}, withToken = true) {
  const headers = new Headers(init.headers || {});
  headers.set('User-Agent', userAgent());
  if (!headers.has('Accept')) headers.set('Accept', 'application/json');
  if (withToken && token) headers.set('Authorization', `Bearer ${token}`);
  return fetch(apiBase() + p, { ...init, headers, redirect: 'manual', signal: init.signal || AbortSignal.timeout(70000) });
}

async function readJson(req) {
  try { return await req.json(); } catch { return {}; }
}

// ---- sign-in: QR code from the phone, or a code by SMS ---------------------------------------------------------
let link = null; // { linkId, pollSecret, until } for the code on screen

async function linkStart() {
  const r = await upstream('/api/link/desktop/start', { method: 'POST' }, false);
  const body = await r.json().catch(() => ({}));
  if (!r.ok) return json({ message: body.message || 'Couldn’t get a code. Try again.' }, r.status);
  link = { linkId: body.linkId, pollSecret: body.pollSecret, until: Date.now() + body.ttlSeconds * 1000 };
  const image = await QRCode.toDataURL(body.qr, { width: 528, margin: 2, color: { dark: '#0f1b2d' } });
  return json({ image, ttlSeconds: body.ttlSeconds });
}

async function linkPoll() {
  if (!link) return json({ status: 'EXPIRED' });
  const current = link;
  const r = await upstream('/api/link/desktop/poll', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ linkId: current.linkId, pollSecret: current.pollSecret }),
  }, false);
  const body = await r.json().catch(() => ({ status: 'WAITING' }));
  if (body.status === 'LINKED' && body.token) {
    await saveToken(body.token);
    link = null;
    return json({ status: 'LINKED' });
  }
  if (body.status === 'EXPIRED' || Date.now() > current.until + 5000) {
    if (link === current) link = null;
    return json({ status: 'EXPIRED' });
  }
  return json({ status: 'WAITING' });
}

async function otpRequest(req) {
  const { phone } = await readJson(req);
  const r = await upstream('/api/auth/otp/request', {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ phone: String(phone || '') }),
  }, false);
  const body = await r.json().catch(() => ({}));
  if (!r.ok) return json({ code: body.code, message: body.message || 'Couldn’t send a code. Try again.', details: body.details }, r.status);
  // devCode only exists on a development server.
  return json({ phone: body.phone, expiresInSeconds: body.expiresInSeconds, resendInSeconds: body.resendInSeconds, devCode: body.devCode });
}

async function otpVerify(req) {
  const { phone, code } = await readJson(req);
  const r = await upstream('/api/auth/otp/verify', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ phone: String(phone || ''), code: String(code || ''), client: 'DESKTOP' }),
  }, false);
  const body = await r.json().catch(() => ({}));
  if (!r.ok || !body.token) return json({ code: body.code, message: body.message || 'That code didn’t work. Try again.' }, r.ok ? 500 : r.status);
  await saveToken(body.token);
  return json({ ok: true });
}

async function logout() {
  if (token) await upstream('/api/auth/logout', { method: 'POST', signal: AbortSignal.timeout(8000) }).catch(() => null);
  forgetToken();
  return json({ ok: true });
}

// ---- the API, with the token added --------------------------------------------------------------------------
async function proxy(req, url) {
  const p = url.pathname.slice('/api/'.length);
  const parts = p.split('/');
  if (parts.some((s) => s === '..' || s === '.') || DENY.some((d) => d.test(p))) return json({ code: 'FORBIDDEN', message: 'Not allowed.' }, 403);
  if (!token) return json({ code: 'UNAUTHENTICATED', message: 'Sign in to continue.' }, 401);
  const headers = {};
  for (const k of ['content-type', 'accept', 'range', 'if-none-match', 'if-modified-since']) {
    const v = req.headers.get(k);
    if (v) headers[k] = v;
  }
  let body;
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    body = await req.arrayBuffer();
    if (body.byteLength > MAX_UPLOAD) return json({ code: 'TOO_BIG', message: 'That file is too big (50 MB at most).' }, 413);
  }
  let r;
  try {
    r = await upstream('/api/' + p + url.search, { method: req.method, headers, body, signal: req.signal });
  } catch (e) {
    if (req.signal?.aborted) return json({ code: 'CANCELLED' }, 499);
    return offline();
  }
  const out = new Headers();
  for (const k of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag', 'last-modified', 'content-disposition']) {
    const v = r.headers.get(k);
    if (v) out.set(k, v);
  }
  out.set('Cache-Control', parts[0] === 'files' && r.ok ? 'private, max-age=3600' : 'no-store');
  if (r.status === 401) forgetToken();
  return new Response(r.status === 204 || r.status === 304 ? null : r.body, { status: r.status, headers: out });
}

/** The GIF library: public files on the API server. */
async function media(rel) {
  if (!/^gifs\/[a-z0-9_./-]+$/i.test(rel) || rel.split('/').some((s) => s === '..' || s === '.')) return new Response('Not found', { status: 404 });
  const r = await upstream('/jhamgat-media/' + rel, { headers: { Accept: '*/*' } }, false).catch(() => null);
  if (!r || !r.ok) return new Response('Not found', { status: 404 });
  return new Response(r.body, { headers: { 'Content-Type': r.headers.get('content-type') || 'application/octet-stream', 'Cache-Control': 'public, max-age=604800' } });
}

// ---- pages --------------------------------------------------------------------------------------------------
const pagesDir = path.join(__dirname, 'renderer');
const CSP = "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; media-src 'self' blob:; connect-src 'self' https://api.klipy.com https://api.giphy.com; font-src 'self' data:; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'";
const cache = {};
function page(name) {
  const html = cache[name] ?? (cache[name] = fs.readFileSync(path.join(pagesDir, name), 'utf8'));
  return new Response(html, { headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store', 'Content-Security-Policy': CSP } });
}
const redirect = (to) => new Response(null, { status: 302, headers: { Location: ORIGIN + to } });

async function handle(req) {
  const url = new URL(req.url);
  if (url.host !== 'app') return new Response('Not found', { status: 404 });
  const p = url.pathname;
  try {
    if (p.startsWith('/api/')) return await proxy(req, url);
    if (p.startsWith('/jhamgat-media/')) return await media(p.slice('/jhamgat-media/'.length));
    if (p.startsWith('/animation/')) {
      const code = p.slice('/animation/'.length);
      return /^[0-9a-f_]{2,48}$/.test(code) ? await media(`gifs/noto/a/${code}.webp`) : new Response('Not found', { status: 404 });
    }
    if (p.startsWith('/bff/')) {
      if (req.method !== 'POST') return json({ message: 'Not allowed.' }, 405);
      switch (p) {
        case '/bff/state': return json({ signedIn: signedIn(), api: apiBase(), version: app.getVersion() });
        case '/bff/link/start': return await linkStart();
        case '/bff/link/poll': return await linkPoll();
        case '/bff/otp/request': return await otpRequest(req);
        case '/bff/otp/verify': return await otpVerify(req);
        case '/bff/logout': return await logout();
        case '/bff/screen/choose': return await screenChoice(req);
        case '/bff/ink/open': case '/bff/ink/push': case '/bff/ink/close': case '/bff/ink/out':
        case '/bff/ink/tool': case '/bff/ink/undo': case '/bff/ink/clear': {
          const body = await req.json().catch(() => ({}));
          const ok = await inkHandler(p.slice('/bff/ink/'.length), body);
          return json({ ok: ok !== false }, ok === false ? 409 : 200);
        }
        case '/bff/update/state': return json(updates('state'));
        case '/bff/update/install': updates('install'); return json({ ok: true });
        case '/bff/titlebar': {
          const body = await req.json().catch(() => ({}));
          titleBar(!!body.dark);
          return json({ ok: true });
        }
      }
      return json({ message: 'Not found.' }, 404);
    }
    if (p === '/' || p === '/index.html') return signedIn() ? redirect('/chats') : page('login.html');
    if (p === '/chats' || p.startsWith('/chats/')) return signedIn() ? page('chats.html') : redirect('/');
    if (p === '/ink' || p === '/ink-tools') return signedIn() ? page('ink.html') : new Response('', { status: 404 });
    if (p === '/jhamgat-icon.png') return new Response(fs.readFileSync(path.join(pagesDir, 'jhamgat-icon.png')), { headers: { 'Content-Type': 'image/png' } });
    return new Response('Not found', { status: 404 });
  } catch (e) {
    if (p.startsWith('/api/') || p.startsWith('/bff/')) return offline();
    return new Response('Something went wrong.', { status: 500 });
  }
}

// ---- screen sharing: main.cjs asks the page which screen or window to share; the page answers here -------------
let screenPending = null; // { ids: Set<string>, done(id|null) }
let titleBar = () => {};
let inkHandler = async () => false;
let updates = () => ({});
function onUpdate(fn) { updates = fn; }
function onInk(fn) { inkHandler = fn; }
function onTitleBar(fn) { titleBar = fn; }
function askScreen(ids, done) {
  if (screenPending) screenPending.done(null);
  screenPending = { ids: new Set(ids), done };
}
async function screenChoice(req) {
  const body = await req.json().catch(() => ({}));
  const pending = screenPending;
  screenPending = null;
  if (!pending) return json({ ok: false }, 409);
  const id = typeof body.id === 'string' && pending.ids.has(body.id) ? body.id : null;
  pending.done(id);
  return json({ ok: true });
}

module.exports = { ORIGIN, handle, loadToken, signedIn, apiBase, DEFAULT_API, userAgent, askScreen, onTitleBar, onInk, onUpdate };
