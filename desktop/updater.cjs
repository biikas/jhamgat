// Updates for Jhamgat Desktop. The app asks the Jhamgat server which versions are current (set in Admin → System):
// below the minimum it must update (the page blocks everything else), below the latest it offers the update and the
// person can choose Later. "Update now" downloads the installer from jhamgat.com and puts the new version in place:
// Windows runs the installer silently and starts Jhamgat again; on a Mac the new app replaces this one and restarts.
const { app, shell } = require('electron');
const { execFile, spawn } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { promisify } = require('node:util');
const run = promisify(execFile);

const cmp = (a, b) => {
  const x = String(a).split('.').map(Number), y = String(b).split('.').map(Number);
  for (let i = 0; i < 3; i++) if ((x[i] || 0) !== (y[i] || 0)) return (x[i] || 0) - (y[i] || 0);
  return 0;
};
const ok = (v) => /^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(String(v || ''));

let state = { current: app.getVersion(), available: false, required: false, latest: '', message: '', phase: 'idle', progress: 0, error: '' };
let info = null;
let tell = () => {};
let busy = false;

function set(p) {
  state = { ...state, ...p };
  tell(state);
}

async function check(apiBase) {
  try {
    const r = await fetch(apiBase() + '/api/app/desktop', { signal: AbortSignal.timeout(15000), headers: { 'User-Agent': 'JhamgatDesktop/' + app.getVersion() } });
    if (!r.ok) return;
    const v = await r.json();
    if (!ok(v.latestVersion) || !ok(v.minVersion)) return;
    info = v;
    const current = app.getVersion();
    const latest = cmp(v.latestVersion, v.minVersion) >= 0 ? v.latestVersion : v.minVersion;
    const required = cmp(current, v.minVersion) < 0;
    const available = required || cmp(current, latest) < 0;
    if (state.phase === 'idle' || state.phase === 'error') set({ available, required, latest, message: v.message || '' });
  } catch {}
}

function downloadUrl() {
  const d = (info && info.downloads) || {};
  const url = process.platform === 'win32' ? d.windows : process.arch === 'arm64' ? d.mac : d.macIntel;
  if (typeof url !== 'string' || !/^https:\/\/(www\.)?jhamgat\.com\//.test(url)) throw Error('No download for this computer yet.');
  return url;
}

async function download(url, file) {
  const r = await fetch(url, { redirect: 'follow', headers: { 'User-Agent': 'JhamgatDesktop/' + app.getVersion() } });
  if (!r.ok || !r.body) throw Error('The download failed (' + r.status + '). Try again in a moment.');
  const total = Number(r.headers.get('content-length')) || 0;
  const out = fs.createWriteStream(file);
  let got = 0, last = 0;
  for await (const chunk of r.body) {
    got += chunk.length;
    if (!out.write(chunk)) await new Promise((ok) => out.once('drain', ok));
    if (total && Date.now() - last > 200) {
      last = Date.now();
      set({ progress: Math.round((got / total) * 100) });
    }
  }
  await new Promise((ok, fail) => out.end((e) => (e ? fail(e) : ok())));
  if (total && got !== total) throw Error('The download was cut off. Try again.');
  if (got < 10 * 1024 * 1024) throw Error('That download doesn’t look like Jhamgat. Try again later.');
}

async function installMac(dmg) {
  const bundle = path.resolve(app.getPath('exe'), '..', '..', '..');
  if (!bundle.endsWith('.app')) throw Error('Jhamgat is not running from an app bundle.');
  const mount = fs.mkdtempSync(path.join(os.tmpdir(), 'jhamgat-mount-'));
  await run('hdiutil', ['attach', dmg, '-nobrowse', '-noautoopen', '-quiet', '-mountpoint', mount]);
  try {
    const src = path.join(mount, fs.readdirSync(mount).find((n) => n.endsWith('.app')) || 'Jhamgat.app');
    if (!fs.existsSync(src)) throw Error('The update is missing the app.');
    const fresh = bundle + '.new', old = bundle + '.old';
    fs.rmSync(fresh, { recursive: true, force: true });
    fs.rmSync(old, { recursive: true, force: true });
    await run('ditto', [src, fresh]);
    fs.renameSync(bundle, old);
    fs.renameSync(fresh, bundle);
    fs.rmSync(old, { recursive: true, force: true });
  } finally {
    run('hdiutil', ['detach', mount, '-quiet', '-force']).catch(() => {});
  }
  app.relaunch();
  app.exit(0);
}

function installWindows(exe) {
  // Silent install over the current one, then start Jhamgat again.
  spawn(exe, ['/S', '--updated', '--force-run'], { detached: true, stdio: 'ignore' }).unref();
  setTimeout(() => app.quit(), 400);
}

async function install() {
  if (busy || !state.available) return;
  busy = true;
  try {
    const url = downloadUrl();
    const ext = process.platform === 'win32' ? '.exe' : '.dmg';
    const file = path.join(app.getPath('temp'), 'Jhamgat-' + state.latest + ext);
    set({ phase: 'downloading', progress: 0, error: '' });
    await download(url, file);
    set({ phase: 'installing', progress: 100 });
    if (process.platform === 'win32') installWindows(file);
    else if (process.platform === 'darwin') {
      try {
        await installMac(file);
      } catch (e) {
        // No permission to replace the app (e.g. installed by another user): open the installer instead.
        await shell.openPath(file);
        set({ phase: 'manual', error: 'Drag Jhamgat into Applications to finish updating, then open it again.' });
      }
    }
  } catch (e) {
    set({ phase: 'error', error: (e && e.message) || 'The update failed.' });
  } finally {
    busy = false;
  }
}

function start(apiBase, notify) {
  tell = notify;
  check(apiBase);
  setInterval(() => check(apiBase), 3 * 60 * 60 * 1000).unref?.();
}

module.exports = { start, check, install, state: () => state };
