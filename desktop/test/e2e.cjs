// End-to-end run of the real desktop app against a Jhamgat server with demo data (a local dev server by default):
//   JHAMGAT_API=http://127.0.0.1:18086 E2E_OUT=/tmp/shots npx electron test/e2e.cjs
// Signs in with a code (dev servers return it), walks every section, sends a message, logs out. Screenshots and a log
// of console errors and failed requests go to E2E_OUT. Exit code 1 if anything failed.
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

process.env.JHAMGAT_API ||= 'http://127.0.0.1:18086';
process.env.JHAMGAT_PROFILE ||= fs.mkdtempSync(path.join(os.tmpdir(), 'jhamgat-e2e-'));
const OUT = process.env.E2E_OUT || fs.mkdtempSync(path.join(os.tmpdir(), 'jhamgat-shots-'));
const PHONE = process.env.E2E_PHONE || '9800000001';
fs.mkdirSync(OUT, { recursive: true });

const problems = [];
const log = (...a) => { const line = a.join(' '); console.log(line); fs.appendFileSync(path.join(OUT, 'log.txt'), line + '\n'); };

// Watch every request the pages make (server.cjs answers them all).
const server = require('../server.cjs');
const handle = server.handle;
// A local dev server has no GIF library; borrow the live one's public files (read-only, no sign-in).
const MEDIA = process.env.E2E_MEDIA || 'http://103.198.9.103:7788';
let loggedOut = false;
server.handle = async (req) => {
  const u = new URL(req.url);
  if (u.host === 'app' && (u.pathname.startsWith('/jhamgat-media/gifs/') || u.pathname.startsWith('/animation/'))) {
    const p = u.pathname.startsWith('/animation/') ? '/jhamgat-media/gifs/noto/a/' + u.pathname.slice(11) + '.webp' : u.pathname;
    const r = await fetch(MEDIA + p).catch(() => null);
    if (r && r.ok) return new Response(r.body, { headers: { 'Content-Type': r.headers.get('content-type') || 'application/octet-stream' } });
  }
  const res = await handle(req);
  if (loggedOut && res.status === 401) return res;
  if (res.status >= 400 && !(u.pathname === '/api/auth/me-session')) {
    const line = `HTTP ${res.status} ${req.method} ${u.pathname}${u.search}`;
    problems.push(line);
    log('  !', line);
  }
  return res;
};

const { app, BrowserWindow } = require('electron');
require('../main.cjs');

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let win;
let n = 0;

async function shot(name) {
  await sleep(400);
  const img = await win.webContents.capturePage();
  const file = path.join(OUT, `${String(++n).padStart(2, '0')}-${name}.png`);
  fs.writeFileSync(file, img.toPNG());
  log('  shot', path.basename(file));
}
const js = (code) => win.webContents.executeJavaScript(code, true);
async function until(code, what, ms = 15000) {
  const end = Date.now() + ms;
  while (Date.now() < end) {
    if (await js(code).catch(() => false)) return;
    await sleep(200);
  }
  problems.push('Timed out waiting for ' + what);
  log('  ! timed out waiting for', what);
  throw Error('timeout: ' + what);
}
// React inputs need the native setter, then an input event.
const type = (selector, value) => js(`(() => {
  const el = document.querySelector(${JSON.stringify(selector)});
  const proto = el instanceof HTMLTextAreaElement ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
  Object.getOwnPropertyDescriptor(proto, 'value').set.call(el, ${JSON.stringify(value)});
  el.dispatchEvent(new Event('input', { bubbles: true }));
  el.focus();
  return true;
})()`);
const clickText = (text, scope = 'button') => js(`(() => {
  const el = [...document.querySelectorAll(${JSON.stringify(scope)})].find((b) => b.textContent.trim().startsWith(${JSON.stringify(text)}));
  if (!el) return false;
  el.click();
  return true;
})()`);
// A real mouse click in the middle of an element (an expression that finds it), like a person would.
async function mouseClick(expr) {
  const r = await js(`(() => { const el = ${expr}; el.scrollIntoView({ block: 'center' }); const b = el.getBoundingClientRect(); return { x: Math.round(b.left + b.width / 2), y: Math.round(b.top + b.height / 2) }; })()`);
  await sleep(150);
  for (const type of ['mouseDown', 'mouseUp']) win.webContents.sendInputEvent({ type, x: r.x, y: r.y, button: 'left', clickCount: 1 });
  await sleep(100);
}
const click = (selector) => js(`(() => { const el = document.querySelector(${JSON.stringify(selector)}); if (!el) return false; el.click(); return true; })()`);

// E2E_ONLY="status,bills": run sign-in plus only the steps whose names contain one of these words.
const ONLY = (process.env.E2E_ONLY || '').split(',').map((x) => x.trim().toLowerCase()).filter(Boolean);
async function step(name, fn) {
  if (ONLY.length && !/sign in|QR sign-in|open a group/i.test(name) && !ONLY.some((w) => name.toLowerCase().includes(w))) return;
  log('-', name);
  try {
    await fn();
  } catch (e) {
    problems.push(`${name}: ${e.message}`);
    log('  ! failed:', e.message);
    await shot('FAILED-' + name.replace(/\W+/g, '-')).catch(() => {});
  }
}

app.whenReady().then(async () => {
  for (let i = 0; i < 50 && !(win = BrowserWindow.getAllWindows()[0]); i++) await sleep(100);
  win.webContents.on('console-message', (e) => {
    if (e.level === 'error' || e.level === 'warning') {
      const line = `console.${e.level}: ${e.message} (${e.sourceId?.split('/').pop()}:${e.lineNumber})`;
      problems.push(line);
      log('  !', line);
    }
  });
  win.focus();
  win.webContents.on('render-process-gone', (_e, d) => { problems.push('renderer gone: ' + d.reason); log('  ! renderer gone', d.reason); });
  log(`API ${server.apiBase()}  profile ${process.env.JHAMGAT_PROFILE}`);

  await sleep(1500);
  if (process.env.E2E_RESUME) {
    await step('still signed in after restarting the app', async () => {
      await until(`location.pathname === '/chats' && document.querySelectorAll('.row').length > 0`, 'chat list on launch');
      await shot('resumed');
    });
    log(problems.length ? `\n${problems.length} problem(s)` : '\nall good');
    return app.exit(problems.length ? 1 : 0);
  }
  await step('QR sign-in screen', async () => {
    await until(`!!document.querySelector('.qr-box img.qr')`, 'QR code');
    await shot('login-qr');
  });
  await step('sign in with a code', async () => {
    await click('#tab-phone');
    await type('#phone-input', PHONE);
    await shot('login-phone');
    await js(`document.getElementById('phone-form').requestSubmit(), true`);
    await until(`!document.getElementById('code-form').hidden && document.getElementById('dev').textContent.length > 0`, 'code form');
    await shot('login-code');
    const code = await js(`document.getElementById('dev').textContent.replace(/\\D/g, '')`);
    await type('#code-input', code);
    await until(`location.pathname === '/chats' && document.querySelectorAll('.row').length > 0`, 'chat list');
    await shot('chats');
  });
  await step('open a group chat and send a message', async () => {
    if (!(await js(`(() => { const r = [...document.querySelectorAll('.row')].find((r) => !!r.querySelector('.avatar svg') && !r.querySelector('b')?.textContent.startsWith('Jhamgat')); r?.click(); return !!r; })()`))) throw Error('no group chat');
    await until(`!!document.querySelector('.composer textarea')`, 'composer');
    await sleep(800);
    await shot('thread');
    await type('.composer textarea', 'Hello from Jhamgat Desktop e2e ' + new Date().toISOString().slice(11, 19));
    await click('.composer .send');
    await sleep(1500);
    await shot('thread-sent');
  });
  // ---- the desktop features, one by one ------------------------------------------------------------------------
  const gid = await js(`(async () => {
    const name = document.querySelector('.identity b')?.textContent;
    const list = await (await fetch('/api/groups')).json();
    return list.find((g) => g.name === name)?.id;
  })()`).catch(() => undefined);
  const post = (body) => js(`fetch('/api/groups/${gid}/messages', { method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ body: ${JSON.stringify(body)}, clientId: crypto.randomUUID() }) }).then((r) => r.ok)`);
  const lastMine = `[...document.querySelectorAll('article.mine:not(.pending)')].at(-1)`;
  const menuOn = (selector) => js(`(() => { const el = ${selector}; if (!el) return false;
    const r = el.querySelector('.bubble').getBoundingClientRect();
    el.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: r.left + 10, clientY: r.top + 10 })); return true; })()`);
  const key = async (keyCode, modifiers = []) => {
    win.webContents.sendInputEvent({ type: 'keyDown', keyCode, modifiers });
    win.webContents.sendInputEvent({ type: 'keyUp', keyCode, modifiers });
    await sleep(250);
  };
  const cmd = process.platform === 'darwin' ? 'meta' : 'control';

  await step('older messages load when scrolling up', async () => {
    if (!gid) throw Error('no group id');
    for (let i = 1; i <= 120; i++) await post('History message ' + i);
    // reopen the chat so it starts from the newest 100
    await clickText('Money', 'nav button');
    await clickText('Chats', 'nav button');
    await js(`[...document.querySelectorAll('.row')].find((r) => r.textContent.includes('History message 120'))?.click(), true`);
    await until(`document.querySelectorAll('article').length >= 90`, 'thread with 100 messages');
    const before = await js(`document.querySelectorAll('article').length`);
    for (let i = 0; i < 40 && !(await js(`!!document.querySelector('.history-start span b')`)); i++) {
      await js(`document.querySelector('.history').scrollTop = 0, true`);
      await sleep(700);
    }
    const after = await js(`document.querySelectorAll('article').length`);
    log(`  messages loaded: ${before} -> ${after}`);
    if (after <= before) throw Error('no older messages loaded');
    await until(`!![...document.querySelectorAll('.history-start')].find((e) => e.textContent.includes('beginning'))`, 'beginning of chat');
    await shot('history-start');
    await js(`document.querySelector('.history').scrollTop = 1e9, true`);
  });
  await step('rich text, links, emoji and mentions', async () => {
    await type('.composer textarea', 'Plans for *Saturday*: _momo_ at https://jhamgat.com and `7pm` ~maybe~');
    await click('.composer .send');
    await until(`!!${lastMine}?.querySelector('.rich b') && !!${lastMine}?.querySelector('.rich a') && !!${lastMine}?.querySelector('code')`, 'formatted message');
    await type('.composer textarea', '🥟🔥');
    await click('.composer .send');
    await until(`!!${lastMine}?.querySelector('.jumbo')`, 'big emoji');
    // @mention autocomplete
    await type('.composer textarea', '@');
    await until(`document.querySelectorAll('.mentions button').length > 0`, 'mention suggestions');
    await shot('mention-popup');
    await js(`document.querySelector('.mentions button').dispatchEvent(new MouseEvent('mousedown', { bubbles: true })), true`);
    await until(`document.querySelector('.composer textarea').value.startsWith('@')`, 'mention inserted');
    await js(`(() => { const t = document.querySelector('.composer textarea'); return t.value; })()`).then((v) => log('  mention text:', v));
    await win.webContents.insertText('are you in?');
    await click('.composer .send');
    await until(`!!${lastMine}?.querySelector('.mention')`, 'mention highlighted');
    await shot('mention-sent');
    // emoji picker with search
    await click('.composer button[aria-label="Emoji"]');
    await until(`!!document.querySelector('.mx-drawer .emoji-picker')`, 'emoji picker');
    await sleep(200);
    await shot('emoji-picker-open');
    // The tab row is a short strip and the grid stays inside the drawer (0.3.0 showed a tall green bar and overflow).
    const box = await js(`(() => {
      const d = document.querySelector('.mx-drawer').getBoundingClientRect();
      const t = document.querySelector('.emoji-tabs').getBoundingClientRect();
      const g = document.querySelector('.emoji-grid').getBoundingClientRect();
      return { tabs: t.height, drawerBottom: d.bottom, gridBottom: g.bottom, gridTop: g.top, drawerTop: d.top };
    })()`);
    if (box.tabs > 60 || box.gridBottom > box.drawerBottom + 1 || box.gridTop < box.drawerTop) throw Error('emoji layout broken ' + JSON.stringify(box));
    await type('.emoji-picker input', 'momo');
    await sleep(200);
    await shot('emoji-picker');
    await js(`document.querySelector('.emoji-grid button').click(), true`);
    await until(`document.querySelector('.composer textarea').value.includes('🥟')`, 'emoji inserted');
    await key('Escape');
    await type('.composer textarea', '');
  });
  await step('right-click: edit, reply, react, pin, delete', async () => {
    await type('.composer textarea', 'Typo mesage');
    await click('.composer .send');
    await until(`${lastMine}?.textContent.includes('Typo mesage')`, 'sent typo');
    await menuOn(lastMine);
    await until(`!!document.querySelector('.menu')`, 'context menu');
    await shot('context-menu');
    await clickText('Edit', '.menu button');
    await until(`!!document.querySelector('.attachment') && document.querySelector('.composer textarea').value === 'Typo mesage'`, 'edit mode');
    await type('.composer textarea', 'Fixed message');
    await key('Return');
    await until(`${lastMine}?.textContent.includes('Fixed message') && ${lastMine}?.textContent.includes('Edited')`, 'edited message');
    // arrow-up edits the last message
    await type('.composer textarea', '');
    await key('Up');
    await until(`document.querySelector('.composer textarea').value === 'Fixed message'`, 'arrow-up edit');
    await key('Escape');
    // reply
    await menuOn(lastMine);
    await clickText('Reply', '.menu button');
    await type('.composer textarea', 'This is a reply');
    await click('.composer .send');
    await until(`!!${lastMine}?.querySelector('.quote')`, 'reply quote');
    await js(`${lastMine}.querySelector('.quote').click(), true`);
    await until(`!!document.querySelector('article.flash')`, 'jump to quoted message');
    // react with the quick row in the menu
    await menuOn(lastMine);
    await js(`document.querySelector('.menu-reactions button').click(), true`);
    await until(`!!${lastMine}?.querySelector('.reactions button')`, 'reaction');
    // pin
    await menuOn(lastMine);
    await clickText('Pin', '.menu button');
    await until(`!!document.querySelector('.pinbar')`, 'pinned bar');
    await shot('pinned-reacted-reply');
    // delete for everyone
    await type('.composer textarea', 'Delete me please');
    await click('.composer .send');
    await until(`${lastMine}?.textContent.includes('Delete me please')`, 'sent message to delete');
    await menuOn(lastMine);
    await clickText('Delete for everyone', '.menu button');
    await until(`!!document.querySelector('dialog .danger-button')`, 'confirm dialog');
    await shot('confirm-delete');
    await js(`document.querySelector('dialog .danger-button').click(), true`);
    await until(`${lastMine}?.textContent.includes('This message was deleted')`, 'deleted message');
    // message info
    await menuOn(`[...document.querySelectorAll('article.mine')].at(-2)`);
    await clickText('Message info', '.menu button');
    await until(`!![...document.querySelectorAll('dialog h3')].find((h) => h.textContent.includes('Read by'))`, 'message info');
    await shot('message-info');
    await js(`document.querySelector('dialog button[aria-label="Close"]').click(), true`);
  });
  await step('paste a photo, drop a photo, open the viewer', async () => {
    const makePng = (color) => `await new Promise((done) => { const c = document.createElement('canvas'); c.width = 640; c.height = 420;
      const g = c.getContext('2d'); const grad = g.createLinearGradient(0, 0, 640, 420); grad.addColorStop(0, '${color}'); grad.addColorStop(1, '#0b6e5f');
      g.fillStyle = grad; g.fillRect(0, 0, 640, 420); g.fillStyle = '#fff'; g.font = 'bold 54px sans-serif'; g.fillText('Jhamgat', 60, 230);
      c.toBlob((b) => done(new File([b], 'pic.png', { type: 'image/png' })), 'image/png'); })`;
    await js(`(async () => { const f = ${makePng('#f7c576')}; const dt = new DataTransfer(); dt.items.add(f);
      document.querySelector('.composer textarea').dispatchEvent(new ClipboardEvent('paste', { clipboardData: dt, bubbles: true, cancelable: true })); return true; })()`);
    await until(`document.querySelectorAll('.tray .thumb img').length === 1`, 'pasted photo in tray');
    await js(`(async () => { const f = ${makePng('#e6399b')}; const dt = new DataTransfer(); dt.items.add(f);
      const t = document.querySelector('.thread');
      t.dispatchEvent(new DragEvent('dragenter', { dataTransfer: dt, bubbles: true, cancelable: true }));
      return true; })()`);
    await until(`!!document.querySelector('.dropzone')`, 'drop zone');
    await shot('drop-zone');
    await js(`(async () => { const f = ${makePng('#e6399b')}; const dt = new DataTransfer(); dt.items.add(f);
      document.querySelector('.thread').dispatchEvent(new DragEvent('drop', { dataTransfer: dt, bubbles: true, cancelable: true })); return true; })()`);
    await until(`document.querySelectorAll('.tray .thumb img').length === 2`, 'dropped photo in tray');
    await type('.composer textarea', 'Two photos with a caption');
    await shot('photo-tray');
    await click('.composer .send');
    await until(`[...document.querySelectorAll('article.mine:not(.pending) .photo img')].length >= 2 && !document.querySelector('article.pending')`, 'photos sent', 20000);
    await sleep(800);
    await shot('photos-sent');
    await js(`[...document.querySelectorAll('article.mine .photo')].at(-1).click(), true`);
    await until(`!!document.querySelector('div.zoom img')`, 'photo viewer');
    await key('Left');
    await shot('photo-viewer');
    await key('Escape');
    await js(`document.querySelector('div.zoom')?.click(), true`);
  });
  await step('stickers and a voice message', async () => {
    await click('.composer button[aria-label="Stickers"]');
    await until(`document.querySelectorAll('.mx-stickers > button').length > 6`, 'sticker picker');
    await shot('sticker-picker');
    await js(`document.querySelectorAll('.mx-stickers > button')[6].click(), true`);
    await until(`!!${lastMine}?.querySelector('.sticker') && !document.querySelector('article.pending')`, 'sticker sent');
    // A real microphone needs a person to allow it; feed the recorder a generated tone instead.
    await js(`(() => {
      navigator.mediaDevices.getUserMedia = async () => {
        const ctx = new AudioContext(); const osc = ctx.createOscillator(); const dest = ctx.createMediaStreamDestination();
        osc.frequency.value = 330; osc.connect(dest); osc.start(); return dest.stream;
      };
      return true; })()`);
    await click('.composer .send.mic');
    await until(`!!document.querySelector('.composer.recording')`, 'recording');
    await sleep(2300);
    await shot('recording');
    await click('.composer.recording .send');
    await until(`!!${lastMine}?.querySelector('.voice') && !document.querySelector('article.pending')`, 'voice message sent', 20000);
    await sleep(600);
    await shot('voice-sticker');
  });
  await step('someone else writes: unread, typing and notification text', async () => {
    const api = process.env.JHAMGAT_API;
    const call = async (path, body, token) => {
      const r = await fetch(api + '/api' + path, { method: body ? 'POST' : 'GET', headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body && JSON.stringify(body) });
      const t = await r.text();
      if (!r.ok) throw Error(path + ' ' + r.status + ' ' + t.slice(0, 120));
      return t ? JSON.parse(t) : undefined;
    };
    const other = process.env.E2E_OTHER || '9800000002';
    const { devCode } = await call('/auth/otp/request', { phone: other });
    const { token } = await call('/auth/otp/verify', { phone: other, code: devCode });
    globalThis.otherToken = token;
    const groups = await call('/groups', undefined, token);
    if (!groups.some((g) => g.id === gid)) throw Error('second demo user is not in this group');
    await call('/groups/' + gid + '/typing', { typing: true }, token);
    await until(`!!document.querySelector('.typing-bubble')`, 'typing indicator', 8000);
    await shot('typing');
    for (const body of ['Are we still on for Saturday? 🙌', 'I can bring the momo']) await call('/groups/' + gid + '/messages', { body, clientId: String(Math.random()) }, token);
    await until(`[...document.querySelectorAll('article:not(.mine)')].at(-1)?.textContent.includes('I can bring the momo')`, 'incoming message', 10000);
    await shot('incoming');
  });
  await step('find in conversation', async () => {
    await key('F', [cmd]);
    await until(`!!document.querySelector('.find input')`, 'find box');
    await type('.find input', 'momo');
    await until(`document.querySelectorAll('mark').length > 0`, 'highlighted matches');
    await shot('find');
    await key('Escape');
  });
  await step('details: members, media, mute', async () => {
    await click('.top button[aria-label="Conversation details"]');
    await until(`!!document.querySelector('.details .mute')`, 'details panel');
    await shot('details');
    await clickText('8 hours', '.details .mute button');
    await until(`!!document.querySelector('.details .mute > button')`, 'muted');
    await clickText('Turn notifications on', '.details button');
    await until(`!document.querySelector('.details .mute > button')`, 'unmuted');
    await click('.details button[aria-label="Close details"]');
  });
  await step('command palette and shortcuts', async () => {
    await key('K', [cmd]);
    await until(`!!document.querySelector('.palette')`, 'palette');
    await type('.palette input', 'shortcuts');
    await shot('palette');
    await key('Return');
    await until(`!![...document.querySelectorAll('dialog h2')].find((h) => h.textContent === 'Keyboard shortcuts')`, 'shortcuts sheet');
    await shot('shortcuts');
    await js(`document.querySelector('dialog button[aria-label="Close"]').click(), true`);
    await key('K', [cmd]);
    await type('.palette input', 'jhamg');
    await key('Return');
    await until(`document.querySelector('.identity b')?.textContent.startsWith('Jhamgat')`, 'palette opened a chat');
  });
  await step('chat list: pin and mute', async () => {
    const rowMenu = (name) => js(`(() => { const r = [...document.querySelectorAll('.row')].find((r) => r.querySelector('b')?.textContent === ${JSON.stringify(name)});
      if (!r) return false; const b = r.getBoundingClientRect(); r.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: b.left + 40, clientY: b.top + 20 })); return true; })()`);
    const name = await js(`[...document.querySelectorAll('.row b')].map((b) => b.textContent).find((n) => !n.startsWith('Jhamgat'))`);
    await rowMenu(name);
    await until(`!!document.querySelector('.menu')`, 'chat menu');
    await shot('chat-menu');
    await clickText('Pin to top', '.menu button');
    await until(`document.querySelector('.row')?.querySelector('b')?.textContent === ${JSON.stringify(name)} && !!document.querySelector('.row .pinned')`, 'pinned to top');
    await rowMenu(name);
    await clickText('Mute for 8 hours', '.menu button');
    await until(`!![...document.querySelectorAll('.row')].find((r) => r.querySelector('b')?.textContent === ${JSON.stringify(name)})?.querySelector('.summary svg.lucide-volume-off')`, 'muted icon');
    await shot('muted-toast');
    await rowMenu(name);
    await clickText('Unmute', '.menu button');
    await rowMenu(name);
    await clickText('Unpin', '.menu button');
  });
  await step('pop a chat out into its own window', async () => {
    const before = BrowserWindow.getAllWindows().length;
    await js(`document.querySelector('.top button[aria-label="Open in new window"]').click(), true`);
    for (let i = 0; i < 50 && BrowserWindow.getAllWindows().length === before; i++) await sleep(100);
    const pop = BrowserWindow.getAllWindows().find((w) => w !== win);
    if (!pop) throw Error('no pop-out window');
    const pjs = (c) => pop.webContents.executeJavaScript(c, true);
    for (let i = 0; i < 60 && !(await pjs(`!!document.querySelector('.solo-shell .composer textarea, .solo-shell .readonly')`).catch(() => false)); i++) await sleep(200);
    await sleep(800);
    const img = await pop.webContents.capturePage();
    fs.writeFileSync(path.join(OUT, `${String(++n).padStart(2, '0')}-popout.png`), img.toPNG());
    log('  shot popout, url', pop.webContents.getURL());
    pop.close();
  });

  // ---- a second person for calls: a hidden window doing real WebRTC, signalling from here (Node) --------------
  const API = process.env.JHAMGAT_API;
  const rest = async (path, body, token, method) => {
    const r = await fetch(API + '/api' + path, { method: method || (body ? 'POST' : 'GET'), headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}) }, body: body && JSON.stringify(body) });
    const t = await r.text();
    if (!r.ok) throw Error(path + ' ' + r.status + ' ' + t.slice(0, 160));
    return t ? JSON.parse(t) : undefined;
  };
  const OTHER = process.env.E2E_OTHER || '9800000002';
  let botToken, botId, bot;
  const botJs = (code) => bot.webContents.executeJavaScript(code, true);
  async function startBot() {
    if (bot) return;
    botToken = globalThis.otherToken;
    if (!botToken) {
      const { devCode } = await rest('/auth/otp/request', { phone: OTHER });
      botToken = (await rest('/auth/otp/verify', { phone: OTHER, code: devCode })).token;
    }
    botId = (await rest('/me', undefined, botToken)).id;
    bot = new BrowserWindow({ show: false, webPreferences: { partition: 'e2e-bot', sandbox: true, contextIsolation: true } });
    await bot.loadURL('data:text/html,<title>bot</title>');
    // A moving picture and a tone, so there is real media to send.
    await botJs(`(() => {
      const c = document.createElement('canvas'); c.width = 320; c.height = 240; const g = c.getContext('2d'); let t = 0;
      setInterval(() => { g.fillStyle = 'hsl(' + (t++ * 7 % 360) + ' 70% 50%)'; g.fillRect(0, 0, 320, 240); g.fillStyle = '#fff'; g.font = '40px sans-serif'; g.fillText('BOT ' + t, 40, 130); }, 66);
      const ctx = new AudioContext(); const o = ctx.createOscillator(); const d = ctx.createMediaStreamDestination(); o.frequency.value = 440; o.connect(d); o.start();
      window.media = { audio: d.stream.getAudioTracks()[0], video: c.captureStream(15).getVideoTracks()[0] };
      window.pcs = {};
      window.done = (pc) => new Promise((ok) => { if (pc.iceGatheringState === 'complete') return ok(); const t = setTimeout(ok, 3000); pc.onicegatheringstatechange = () => pc.iceGatheringState === 'complete' && (clearTimeout(t), ok()); });
      window.offer = async (key, slots) => { const pc = new RTCPeerConnection(); pcs[key] = pc;
        for (const s of slots) pc.addTransceiver(s === 'audio' ? media.audio : s === 'camera' ? media.video : 'video', { direction: 'sendrecv' });
        await pc.setLocalDescription(await pc.createOffer()); await done(pc); return pc.localDescription.sdp; };
      window.got = {}; window.dcs = {};
      window.answer = async (key, sdp) => { const pc = new RTCPeerConnection(); pcs[key] = pc;
        if (/m=application/.test(sdp)) { const dc = pc.createDataChannel('jhamgat', { negotiated: true, id: 0 }); dcs[key] = dc; got[key] = [];
          dc.onmessage = (e) => got[key].push(JSON.parse(e.data)); }
        await pc.setRemoteDescription({ type: 'offer', sdp });
        const ts = pc.getTransceivers(); ts.forEach((t, i) => { t.direction = 'sendrecv'; t.sender.replaceTrack(i === 0 ? media.audio : i === 1 ? media.video : null); });
        await pc.setLocalDescription(await pc.createAnswer()); await done(pc); return pc.localDescription.sdp; };
      window.dsend = (key, m) => { dcs[key]?.readyState === 'open' && dcs[key].send(JSON.stringify(m)); return dcs[key]?.readyState; };
      window.accept = (key, sdp) => pcs[key].setRemoteDescription({ type: 'answer', sdp });
      window.inbound = async (key) => { const out = {}; const pc = pcs[key]; if (!pc) return { state: 'none' };
        const ts = pc.getTransceivers(); const st = await pc.getStats();
        st.forEach((r) => { if (r.type === 'inbound-rtp') { const i = ts.findIndex((t) => t.mid === r.mid); out['slot' + i] = r.kind === 'video' ? (r.framesDecoded || 0) : (r.packetsReceived || 0); } });
        out.state = pc.connectionState; return out; };
      return true; })()`);
  }
  // In the app, stand in for the camera/mic and for the screen picker (the OS would ask a person for these).
  const fakeMedia = () => js(`(() => {
    const canvas = (label, hue) => { const c = document.createElement('canvas'); c.width = 640; c.height = 360; const g = c.getContext('2d'); let t = 0;
      setInterval(() => { g.fillStyle = 'hsl(' + (hue + t++ % 40) + ' 60% 40%)'; g.fillRect(0, 0, 640, 360); g.fillStyle = '#fff'; g.font = '48px sans-serif'; g.fillText(label + ' ' + t, 40, 190); }, 66);
      return c.captureStream(15); };
    navigator.mediaDevices.getUserMedia = async (c) => {
      if (c.video) return canvas('CAMERA', 150);
      const ctx = new AudioContext(); const o = ctx.createOscillator(); const d = ctx.createMediaStreamDestination(); o.frequency.value = 300; o.connect(d); o.start(); return d.stream; };
    navigator.mediaDevices.getDisplayMedia = async () => canvas('SCREEN', 210);
    return true; })()`);

  const openGroup = async () => {
    await clickText('Chats', 'nav button');
    await js(`(() => { const r = [...document.querySelectorAll('.row')].find((r) => !!r.querySelector('.avatar svg') && !r.querySelector('b')?.textContent.startsWith('Jhamgat')); r?.click(); return true; })()`);
    await until(`!!document.querySelector('.composer textarea')`, 'group chat open');
  };
  await step('GIF drawer: animated emoji, masonry grid, favourites, send', async () => {
    await openGroup();
    await click('.composer button[aria-label="GIFs"]');
    await until(`document.querySelectorAll('.mx-tile img').length > 8`, 'GIF tiles');
    await sleep(800);
    const sizes = await js(`[...document.querySelectorAll('.mx-tile')].slice(0, 6).map((t) => Math.round(t.getBoundingClientRect().height))`);
    if (sizes.some((h) => h < 30 || h > 200)) throw Error('GIF tiles are the wrong size ' + sizes);
    await shot('gif-drawer');
    await js(`document.querySelectorAll('.mx-fav')[1].click(), true`);
    await type('.mx-search input', 'party');
    await until(`document.querySelectorAll('.mx-tile').length > 0`, 'GIF search');
    await shot('gif-search');
    await js(`document.querySelector('.mx-tile .mx-send').click(), true`);
    await until(`!!${lastMine}?.querySelector('img.gif') && !document.querySelector('article.pending')`, 'GIF sent');
    await click('.composer button[aria-label="GIFs"]');
    await until(`[...document.querySelectorAll('.mx-chips button')].some((b) => b.textContent.includes('Favourites')) && [...document.querySelectorAll('.mx-chips button')].some((b) => b.textContent.includes('Recent'))`, 'favourites and recent');
    await clickText('⭐', '.mx-chips button');
    await until(`document.querySelectorAll('.mx-tile').length === 1`, 'one favourite');
    await shot('gif-favourites');
    await key('Escape');
    await until(`!document.querySelector('.mx-drawer')`, 'drawer closed');
  });

  await step('bills: add and split a bill, pay a share, see it in the chat', async () => {
    await openGroup();
    await click('header.top button[aria-label="Bills"]');
    await until(`!!document.querySelector('.bills .bill-totals')`, 'bills sheet');
    await shot('bills-list');
    await click('.bills .bill-add');
    await js(`(() => { const set = (el, v) => { Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(el, v); el.dispatchEvent(new Event('input', { bubbles: true })); };
      const f = document.querySelectorAll('.bill-form input.field'); set(f[0], 'Momo night'); set(f[1], '1200'); return true; })()`);
    await until(`!document.querySelector('.bill-form .primary.wide').disabled`, 'bill ready');
    await shot('bills-add');
    await click('.bill-form .primary.wide');
    await until(`!!document.querySelector('.bill-view .bill-hero') || /anyway/.test(document.querySelector('.bill-form .primary.wide')?.textContent || '')`, 'the new bill or a duplicate warning');
    if (await js(`!document.querySelector('.bill-view')`)) {
      await shot('bills-duplicate');
      await click('.bill-form .primary.wide');
      await until(`!!document.querySelector('.bill-view .bill-hero')`, 'the new bill');
    }
    await shot('bills-view');
    // Someone else adds a bill they paid, split with us: we pay our share.
    const gid = await js(`fetch('/api/groups').then((r) => r.json()).then((gs) => gs.find((g) => g.name === document.querySelector('header.top .identity b').textContent).id)`);
    const g = await rest('/groups/' + gid, undefined, botToken).catch(() => null);
    if (g) {
      const ids = (g.members || []).filter((m) => m.status === 'ACTIVE' || !m.status).map((m) => (m.user || m).id);
      const bill = await rest('/expenses', { clientRequestId: 'e2e-' + Date.now(), groupId: gid, title: 'Taxi home', totalMinor: 90000, splitMode: 'EQUAL', shares: ids.map((userId) => ({ userId })) }, botToken);
      await click('.bills .bill-back');
      await until(`[...document.querySelectorAll('.bill-row.due b')].some((b) => b.textContent === 'Taxi home')`, 'a bill to pay', 10000);
      await js(`[...document.querySelectorAll('.bill-row.due')].find((b) => b.textContent.includes('Taxi home')).click(), true`);
      await until(`!!document.querySelector('.bill-pay .primary.wide')`, 'pay screen');
      await shot('bills-pay');
      await click('.bill-pay .primary.wide');
      await until(`!!document.querySelector('.bill-view .bill-hero')`, 'back on the bill after paying');
      const v = await rest('/expenses/' + bill.expenseId, undefined, botToken);
      if (!v.claims.some((c) => c.status === 'AWAITING_CONFIRMATION')) throw Error('the payment did not reach the payer');
    }
    await js(`document.querySelector('dialog.sheet header button').click(), true`);
    await until(`!!document.querySelector('.bill-card')`, 'bill card in the chat', 10000);
  });

  await step('polls: make one, someone votes, results update; add an option; end it', async () => {
    await js(`document.querySelector('dialog[open]')?.close(), true`);
    await click('.composer button[aria-label="New poll"]');
    await until(`!!document.querySelector('.poll-form')`, 'poll form');
    await type('.poll-form input[placeholder^="Where should"]', 'Where for Saturday?');
    await type('.poll-form input[aria-label="Option 1"]', 'Nagarkot');
    await type('.poll-form input[aria-label="Option 2"]', 'Chandragiri');
    await until(`!!document.querySelector('.poll-form input[aria-label="Option 3"]')`, 'a third option row');
    await type('.poll-form input[aria-label="Option 3"]', 'Stay in');
    await clickText('1 day', '.poll-hours button');
    await shot('poll-new');
    await click('.poll-form .primary.wide');
    await until(`[...document.querySelectorAll('.poll strong')].some((s) => s.textContent === 'Where for Saturday?')`, 'the poll in the chat');
    const card = `[...document.querySelectorAll('.poll')].filter((p) => p.querySelector('strong').textContent === 'Where for Saturday?').at(-1)`;
    // I vote, then someone else votes for another option: both show.
    await sleep(1500);
    await mouseClick(`${card}.querySelectorAll('.poll-pick')[0]`);
    await until(`${card}.querySelectorAll('.poll-option.mine').length === 1`, 'my vote');
    const pid = await js(`(async () => { const gs = await fetch('/api/groups').then((r) => r.json()); const g = gs.find((g) => g.name === document.querySelector('header.top .identity b').textContent); const ms = await fetch('/api/groups/' + g.id + '/messages').then((r) => r.json()); return ms.filter((m) => m.poll && m.poll.question === 'Where for Saturday?').at(-1).poll; })()`);
    await rest('/polls/' + pid.id + '/vote', { optionIds: [pid.options[1].id] }, botToken || globalThis.otherToken);
    await until(`${card}.querySelectorAll('.poll-count')[1]?.textContent === '1'`, 'their vote to arrive live', 20000);
    await until(`/2 people voted/.test(${card}.querySelector('.poll-foot').textContent)`, 'two voters');
    // Add an option, change my vote to it.
    await js(`[...${card}.querySelectorAll('.poll-foot button')].find((b) => b.textContent.includes('Add option')).click(), true`);
    await type('.poll-add input', 'Godawari');
    await js(`${card}.querySelector('.poll-add .primary').click(), true`);
    await until(`${card}.querySelectorAll('.poll-option').length === 4`, 'the new option');
    await mouseClick(`${card}.querySelectorAll('.poll-pick')[3]`);
    await until(`${card}.querySelectorAll('.poll-option')[3].classList.contains('mine') && !${card}.querySelectorAll('.poll-option')[0].classList.contains('mine')`, 'vote moved');
    await shot('poll-votes');
    await js(`[...${card}.querySelectorAll('.poll-foot button')].find((b) => b.textContent.includes('End poll')).click(), true`);
    await until(`${card}.classList.contains('closed')`, 'poll ended');
    await shot('poll-ended');
  });

  await step('link preview: a shared link shows its title and picture', async () => {
    await type('.composer textarea', 'Have a look https://en.wikipedia.org/wiki/Pokhara');
    await click('.composer .send');
    await until(`!!document.querySelector('.link-card strong')`, 'link preview', 25000);
    log('  preview:', await js(`document.querySelector('.link-card').textContent.slice(0, 90)`));
    await until(`(() => { const i = document.querySelector('.link-card img'); return !i || (i.complete && i.naturalWidth > 0); })()`, 'preview picture', 10000);
    await shot('link-preview');
  });

  await step('profile status: set one that clears itself, see it on hover', async () => {
    await js(`document.querySelector('dialog[open]')?.close(), true`);
    await click('nav button[aria-label="Account"]');
    await until(`!!document.querySelector('.profile')`, 'account menu');
    // "Set a status", or "Change status" when one is already set.
    if (!(await clickText('Set a status', '.profile button'))) await clickText('Change status', '.profile button');
    await until(`!!document.querySelector('.status-edit')`, 'status editor');
    await clickText('🎬 At the movies', '.status-presets button');
    await shot('status-edit');
    await clickText('Save', '.status-actions button');
    await click('nav button[aria-label="Account"]');
    await until(`!!document.querySelector('.profile .status-line')`, 'status in the account menu');
    await shot('status-menu');
    await click('.veil');
  });

  await step('screenshot: capture a screen and send it', async () => {
    await openGroup();
    await fakeMedia();
    await click('.composer button[aria-label="Send a screenshot"]');
    await until(`!!document.querySelector('.tray img')`, 'screenshot attached');
    await shot('screenshot-attached');
    await click('.composer .send');
    await until(`!!${lastMine}?.querySelector('.photo img') && !document.querySelector('article.pending')`, 'screenshot sent', 20000);
  });

  await step('archive a chat for me, then unarchive it', async () => {
    await clickText('Chats', 'nav button');
    const name = await js(`(() => { const r = [...document.querySelectorAll('.row')].find((r) => !!r.querySelector('.avatar svg') && !r.querySelector('b')?.textContent.startsWith('Jhamgat'));
      r.dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: 300, clientY: 300 })); return r.querySelector('b').textContent; })()`);
    await until(`[...document.querySelectorAll('[role=menuitem]')].some((b) => b.textContent.trim() === 'Archive')`, 'archive option');
    await clickText('Archive', '[role=menuitem]');
    await until(`!!document.querySelector('.archived-link') && ![...document.querySelectorAll('.row b')].some((b) => b.textContent === ${JSON.stringify(name)})`, 'chat moved to Archived');
    await shot('archived');
    await click('.archived-link');
    await until(`[...document.querySelectorAll('.row b')].some((b) => b.textContent === ${JSON.stringify(name)})`, 'in the Archived list');
    await js(`[...document.querySelectorAll('.row')].find((r) => r.querySelector('b')?.textContent === ${JSON.stringify(name)}).dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, clientX: 300, clientY: 300 })), true`);
    await until(`[...document.querySelectorAll('[role=menuitem]')].some((b) => b.textContent.trim() === 'Unarchive')`, 'unarchive option');
    await clickText('Unarchive', '[role=menuitem]');
    await clickText('Chats', 'nav button');
    await until(`[...document.querySelectorAll('.row b')].some((b) => b.textContent === ${JSON.stringify(name)})`, 'back in Chats');
  });

  await step('group call: join, camera, screen share, the other person connects', async () => {
    await openGroup();
    await startBot();
    await fakeMedia();
    const bj = await rest('/rooms/' + gid + '/join', { video: true }, botToken);
    await until(`!!document.querySelector('.call-banner')`, 'call in progress banner', 12000);
    await shot('call-banner');
    await click('.call-banner .pill');
    await until(`!!document.querySelector('.call-stage')`, 'call screen');
    // We joined after the bot, so we call it; it answers.
    let answered = false, since = 0;
    for (let i = 0; i < 20 && !answered; i++) {
      const v = await rest('/rooms/' + gid + '/poll?sid=' + bj.sid + '&since=' + since, undefined, botToken);
      since = v.version;
      for (const sig of v.signals || []) {
        if (sig.kind !== 'offer') continue;
        const sdp = await botJs(`answer('room', ${JSON.stringify(sig.sdp)})`);
        await rest('/rooms/' + gid + '/signal', { sid: bj.sid, to: sig.from, kind: 'answer', sdp }, botToken);
        answered = true;
      }
    }
    if (!answered) throw Error('no offer reached the other person');
    await until(`![...document.querySelectorAll('.call-tile .who')].some((w) => w.textContent.includes('connecting'))`, 'connected', 20000);
    await until(`[...document.querySelectorAll('.call-tile video')].some((v) => v.videoWidth > 0)`, 'their camera on screen', 15000);
    await click('.call-stage button[aria-label="Start video"]');
    await sleep(1500);
    await shot('call-video');
    await click('.call-stage button[aria-label="Share screen"]');
    await until(`!!document.querySelector('.call-stage.presenting')`, 'presenting layout');
    let got = {};
    for (let i = 0; i < 20; i++) {
      got = await botJs(`inbound('room')`);
      if (got.slot0 > 0 && got.slot1 > 0 && got.slot2 > 0) break;
      await sleep(500);
    }
    log('  bot received', JSON.stringify(got));
    if (!(got.slot0 > 0)) throw Error('no audio reached the other person');
    if (!(got.slot1 > 0)) throw Error('our camera did not reach the other person');
    if (!(got.slot2 > 0)) throw Error('our screen did not reach the other person');
    await shot('call-screen-share');
    // Draw on the shared screen: the stroke reaches the other person over the data channel.
    await click('.call-stage button[aria-label="Annotate"]');
    await until(`!!document.querySelector('canvas.ink.drawing') && !!document.querySelector('.ink-tools')`, 'drawing tools');
    await js(`(() => { const c = document.querySelector('canvas.ink'); const r = c.getBoundingClientRect();
      const ev = (type, x, y) => c.dispatchEvent(new PointerEvent(type, { bubbles: true, pointerId: 1, clientX: r.left + r.width * x, clientY: r.top + r.height * y }));
      ev('pointerdown', 0.2, 0.3); for (let i = 1; i <= 12; i++) ev('pointermove', 0.2 + i * 0.04, 0.3 + Math.sin(i / 2) * 0.1); ev('pointerup', 0.7, 0.4); return true; })()`);
    let inked = [];
    for (let i = 0; i < 20; i++) {
      inked = await botJs(`(got.room || []).filter((m) => m.t === 'ink')`);
      if (inked.some((m) => m.end)) break;
      await sleep(250);
    }
    if (!inked.some((m) => m.end)) throw Error('the drawing did not reach the other person');
    // The other person reacts, raises a hand and draws too.
    await botJs(`dsend('room', { t: 'react', e: '🎉' })`);
    await botJs(`dsend('room', { t: 'hand', on: true })`);
    await botJs(`dsend('room', { t: 'ink', id: 'b1', by: 'x', name: 'Bot', tool: 'arrow', color: '#0a84ff', pts: [0.6, 0.7, 0.85, 0.55], end: true })`);
    await until(`!!document.querySelector('.call-tile .float') && !!document.querySelector('.call-tile .hand')`, 'reaction and raised hand');
    await sleep(300);
    await shot('call-annotate');
    await click('.ink-tools .done');
    await click('.call-stage button[aria-label="React"]');
    await click('.react-pop button');
    for (let i = 0; i < 10 && !(await botJs(`(got.room || []).some((m) => m.t === 'react')`)); i++) await sleep(200);
    if (!(await botJs(`(got.room || []).some((m) => m.t === 'react')`))) throw Error('our reaction did not arrive');
    await click('.call-stage button[aria-label="Mute"]');
    await click('.call-stage button[aria-label="Minimise call"]');
    await until(`!!document.querySelector('.call-pill')`, 'call bar');
    await shot('call-minimised');
    await click('.call-pill .hang');
    await until(`!document.querySelector('.call-pill') && !document.querySelector('.call-stage')`, 'left the call, screen closed');
    await rest('/rooms/' + gid + '/leave', { sid: bj.sid }, botToken);
  });

  await step('one-to-one call from a phone-style caller: ring, answer, talk, hang up', async () => {
    await startBot();
    const me = await js(`fetch('/api/me').then((r) => r.json()).then((m) => m.id)`);
    const direct = await rest('/chats/direct', { userId: me }, botToken);
    // Like the phone app: an audio-only offer.
    const offer = await botJs(`offer('direct', ['audio'])`);
    const c = await rest('/calls', { groupId: direct.id, offer }, botToken);
    await until(`!!document.querySelector('.call-incoming')`, 'incoming call', 12000);
    await shot('call-incoming');
    await click('.call-incoming button[aria-label="Answer"]');
    let answer;
    for (let i = 0; i < 30 && !answer; i++) {
      const v = await rest('/calls/' + c.id, undefined, botToken);
      answer = v.answer;
      if (!answer) await sleep(500);
    }
    if (!answer) throw Error('the call was not answered');
    await botJs(`accept('direct', ${JSON.stringify(answer)})`);
    await until(`!!document.querySelector('.call-stage') && !document.querySelector('.call-stage > header small')?.textContent.includes('onnecting')`, 'call connected', 20000);
    let got = {};
    for (let i = 0; i < 16; i++) {
      got = await botJs(`inbound('direct')`);
      if (got.slot0 > 0) break;
      await sleep(500);
    }
    if (!(got.slot0 > 0)) throw Error('no audio reached the caller ' + JSON.stringify(got));
    await sleep(1500);
    // A phone call is voice only: video and screen sharing say why they're off.
    if (!(await js(`!!document.querySelector('.call-stage .ctl.unavailable')`))) throw Error('video should be unavailable with a phone caller');
    await shot('call-direct');
    await rest('/calls/' + c.id + '/end', {}, botToken);
    await until(`!!document.querySelector('.call-stage.ended')`, 'call ended', 10000);
    await shot('call-direct-ended');
    await until(`!document.querySelector('.call-stage')`, 'the ended call closes by itself', 6000);
  });

  await step('Spaces: create, channels, invite, someone joins and writes', async () => {
    await startBot();
    if (!(await clickText('Spaces', 'nav button'))) throw Error('no Spaces button');
    await until(`!!document.querySelector('.spaces-side')`, 'spaces');
    await shot('spaces-empty');
    await click('.space-add[aria-label="Create a space"]');
    await until(`!!document.querySelector('.space-form')`, 'create form');
    await type('.space-form input', 'Trek crew ' + new Date().toISOString().slice(14, 19));
    await js(`document.querySelectorAll('.space-swatches button')[3].click(), true`);
    await shot('space-create');
    await clickText('Create space', '.space-form button');
    await until(`document.querySelectorAll('.chan').length >= 2 && !!document.querySelector('.composer textarea')`, 'space with channels');
    await type('.composer textarea', 'Welcome to the trek crew 🏔️');
    await click('.composer .send');
    await until(`!!${lastMine}?.textContent.includes('trek crew')`, 'channel message');
    await click('.space-foot .pill');
    await until(`!!document.querySelector('.space-code b')`, 'invite code');
    const code = await js(`document.querySelector('.space-code b').textContent`);
    await shot('space-invite');
    await key('Escape');
    const joined = await rest('/spaces/join', { code }, botToken);
    const general = joined.channels.find((c) => c.kind === 'TEXT');
    await rest('/groups/' + general.groupId + '/messages', { body: 'Namaste everyone! 👋', clientId: String(Math.random()) }, botToken);
    await until(`[...document.querySelectorAll('article:not(.mine)')].some((a) => a.textContent.includes('Namaste everyone'))`, 'their message in the channel', 12000);
    await shot('space-channel');
    globalThis.spaceForTest = joined;
  });

  await step('Spaces: voice room with two people', async () => {
    const space = globalThis.spaceForTest;
    if (!space) throw Error('no space');
    const lounge = space.channels.find((c) => c.kind === 'VOICE');
    await clickText(lounge.name, '.chan');
    await until(`!!document.querySelector('.voice-card')`, 'voice room');
    await clickText('Join voice', '.voice-actions button');
    await until(`!!document.querySelector('.call-stage') && !document.querySelector('.call-stage > header small')?.textContent.includes('Joining')`, 'in the voice room');
    // Now the bot comes in after us, so it calls us.
    const bj = await rest('/rooms/' + lounge.groupId + '/join', {}, botToken);
    const me = bj.participants.find((p) => p.user.id !== botId).user.id;
    const offer = await botJs(`offer('voice', ['audio', 'camera', 'screen'])`);
    await rest('/rooms/' + lounge.groupId + '/signal', { sid: bj.sid, to: me, kind: 'offer', sdp: offer }, botToken);
    let ok = false, since = 0;
    for (let i = 0; i < 20 && !ok; i++) {
      const v = await rest('/rooms/' + lounge.groupId + '/poll?sid=' + bj.sid + '&since=' + since, undefined, botToken);
      since = v.version;
      for (const sig of v.signals || []) if (sig.kind === 'answer') { await botJs(`accept('voice', ${JSON.stringify(sig.sdp)})`); ok = true; }
    }
    if (!ok) throw Error('no answer from the app');
    await rest('/rooms/' + lounge.groupId + '/state', { sid: bj.sid, video: true }, botToken);
    await until(`[...document.querySelectorAll('.call-tile video')].some((v) => v.videoWidth > 0)`, 'their video in the room', 20000);
    await click('.call-stage button[aria-label="Minimise call"]');
    await until(`document.querySelectorAll('.chan-person').length >= 2`, 'both listed under the room', 15000);
    await shot('space-voice');
    await click('.call-pill .hang');
    await until(`!document.querySelector('.call-stage') && !document.querySelector('.call-pill')`, 'left the room');
    await rest('/rooms/' + lounge.groupId + '/leave', { sid: bj.sid }, botToken);
    await rest('/spaces/' + space.id + '/leave', {}, botToken);
    await clickText('Chats', 'nav button');
  });

  await step('official Jhamgat chat', async () => {
    if (await js(`(() => { const r = [...document.querySelectorAll('.row')].find((r) => r.querySelector('b')?.textContent.startsWith('Jhamgat')); r?.click(); return !!r; })()`)) {
      await sleep(1200);
      await shot('official-chat');
    }
  });
  for (const [label, wait] of [
    ['Jhamgat AI', `!!document.querySelector('main')`],
    ['Explore', `!!document.querySelector('main')`],
    ['People', `document.querySelectorAll('.contact').length > 0`],
    ['Money', `!!document.querySelector('.money')`],
    ['Community', `!!document.querySelector('main.social .tray')`],
  ]) {
    await step('section ' + label, async () => {
      if (!(await clickText(label, 'nav button'))) throw Error('no nav button ' + label);
      await until(wait, label);
      await sleep(1500);
      await shot(label.toLowerCase().replace(/\W+/g, '-'));
    });
  }
  await step('new post: WhatsApp-style audience', async () => {
    await clickText('Community', 'nav button');
    await clickText('New post', 'main.social button');
    await until(`document.querySelectorAll('.audience-modes > button').length === 3`, 'audience choices');
    await clickText('My contacts except…', '.audience-modes b');
    await until(`!!document.querySelector('.audience')`, 'people to leave out');
    await shot('post-audience');
    await js(`document.querySelector('dialog.sheet header button').click(), true`);
  });

  await step('dark theme', async () => {
    await clickText('Chats', 'nav button');
    await click('nav button[aria-label="Toggle theme"]');
    await sleep(500);
    await js(`document.querySelector('.row')?.click(), true`);
    await sleep(1200);
    await shot('dark');
    await click('nav button[aria-label="Toggle theme"]');
  });
  await step('reload keeps you signed in', async () => {
    win.loadURL('jhamgat://app/');
    await until(`location.pathname === '/chats' && document.querySelectorAll('.row').length > 0`, 'chat list after reload');
  });
  if (process.env.E2E_KEEP) {
    log(problems.length ? `\n${problems.length} problem(s)` : '\nall good (kept signed in)');
    return app.exit(problems.length ? 1 : 0);
  }
  await step('log out', async () => {
    await click('nav button[aria-label="Account"]');
    await sleep(300);
    loggedOut = true;
    await clickText('Log out', '.profile button').catch(() => {}); // the page reloads as it logs out
    await until(`!!document.getElementById('tab-qr')`, 'sign-in screen');
    await shot('logged-out');
  });

  log(problems.length ? `\n${problems.length} problem(s)` : '\nall good');
  fs.writeFileSync(path.join(OUT, 'problems.json'), JSON.stringify(problems, null, 2));
  app.exit(problems.length ? 1 : 0);
});
