const { chromium } = require('playwright-core');
const API = 'http://127.0.0.1:18086', WEB = 'http://localhost:3200';
async function phoneToken() {
  const j = { 'Content-Type': 'application/json' };
  for (let i = 0; i < 40; i++) {
    const r = await (await fetch(`${API}/api/auth/otp/request`, { method: 'POST', headers: j, body: JSON.stringify({ phone: '9800000001' }) })).json();
    if (r.expiresInSeconds) break;
    await new Promise((ok) => setTimeout(ok, 2000));
  }
  const r = await (await fetch(`${API}/api/auth/otp/verify`, { method: 'POST', headers: j, body: JSON.stringify({ phone: '9800000001', code: '123456' }) })).json();
  return r.token;
}
async function approve(token, qr) {
  return (await fetch(`${API}/api/link/approve`, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: JSON.stringify({ qr }) })).json();
}
/** Records the page with Chrome's own screencast: JPEG frames with timestamps (assembled by ffmpeg later). */
async function screencast(page, dir) {
  const fs = require('fs');
  fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir, { recursive: true });
  const cdp = await page.context().newCDPSession(page);
  const frames = [];
  cdp.on('Page.screencastFrame', async (f) => {
    const name = `${dir}/f${String(frames.length).padStart(5, '0')}.jpg`;
    fs.writeFileSync(name, Buffer.from(f.data, 'base64'));
    frames.push([name, f.metadata.timestamp]);
    try { await cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }); } catch {}
  });
  await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 92, maxWidth: 1600, maxHeight: 1000, everyNthFrame: 1 });
  return { frames, stop: async () => { try { await cdp.send('Page.stopScreencast'); } catch {} fs.writeFileSync(`${dir}/frames.json`, JSON.stringify(frames)); } };
}
async function launch(video) {
  const browser = await chromium.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: true, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const ctx = await browser.newContext({ viewport: { width: 1600, height: 1000 }, deviceScaleFactor: 1, 
    userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36' });
  return { browser, ctx };
}
/** Opens the QR page, links it from the "phone", lands in the app. */
async function linkIn(page, { holdQr = 0 } = {}) {
  let qr = null;
  page.on('response', async (r) => { if (r.url().endsWith('/bff/link/start')) { try { qr = (await r.json()).qr; } catch {} } });
  await page.goto(WEB + '/');
  for (let i = 0; i < 50 && !qr; i++) await page.waitForTimeout(100);
  const t = await phoneToken(); // sign the "phone" in first, so the link happens right after the hold
  await page.waitForTimeout(holdQr);
  await approve(t, qr);
  await page.waitForURL('**/app**', { timeout: 15000 });
  return t;
}
module.exports = { screencast, launch, linkIn, phoneToken, WEB, API };
