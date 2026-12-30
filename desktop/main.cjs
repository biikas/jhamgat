const updater = require('./updater.cjs');
const { app, BrowserWindow, Menu, desktopCapturer, protocol, session, shell, screen, systemPreferences } = require('electron');
const fs = require('node:fs');
const path = require('node:path');
const { SCHEME, ORIGIN } = require('./origin.cjs');
const { restrictSession, restrictWindow } = require('./policy.cjs');
const server = require('./server.cjs');

// jhamgat://app behaves like a normal secure website: fetch, streaming media (video seeking) and storage work.
protocol.registerSchemesAsPrivileged([{
  scheme: SCHEME,
  privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true, corsEnabled: false, codeCache: true },
}]);

app.enableSandbox();
// Test runs keep their own profile so they never touch (or sign out) the real one.
if (process.env.JHAMGAT_PROFILE) app.setPath('userData', path.resolve(process.env.JHAMGAT_PROFILE));
const PARTITION = 'persist:jhamgat';
const devTools = !app.isPackaged || process.env.JHAMGAT_DEVTOOLS === '1';
let win;

// ---- window size and place, remembered between launches --------------------------------------------------------
const stateFile = () => path.join(app.getPath('userData'), 'window.json');
function savedBounds() {
  try {
    const b = JSON.parse(fs.readFileSync(stateFile(), 'utf8'));
    const visible = screen.getAllDisplays().some(({ workArea: a }) =>
      b.x < a.x + a.width - 80 && b.x + b.width > a.x + 80 && b.y < a.y + a.height - 80 && b.y + b.height > a.y);
    return visible ? b : { width: b.width, height: b.height, maximized: b.maximized };
  } catch {
    return {};
  }
}
function saveBounds() {
  if (!win || win.isDestroyed()) return;
  try {
    fs.writeFileSync(stateFile(), JSON.stringify({ ...win.getNormalBounds(), maximized: win.isMaximized() }));
  } catch {}
}

const webPreferences = () => ({
  partition: PARTITION,
  sandbox: true, contextIsolation: true, nodeIntegration: false,
  webviewTag: false, devTools, spellcheck: true,
  // Keep checking for messages while the window is hidden, so notifications arrive on time.
  backgroundThrottling: false,
});

/** Right-click in a text box or on selected text: spelling suggestions, cut, copy, paste.
 *  (Messages have their own menu inside the page, which suppresses this one.) */
function textMenu(contents) {
  contents.on('context-menu', (_e, p) => {
    if (!p.isEditable && !p.selectionText.trim()) return;
    const items = [];
    for (const word of p.dictionarySuggestions.slice(0, 5)) {
      items.push({ label: word, click: () => contents.replaceMisspelling(word) });
    }
    if (p.misspelledWord) {
      if (!p.dictionarySuggestions.length) items.push({ label: 'No suggestions', enabled: false });
      items.push({ label: 'Add to dictionary', click: () => contents.session.addWordToSpellCheckerDictionary(p.misspelledWord) });
      items.push({ type: 'separator' });
    }
    if (p.isEditable) items.push({ role: 'cut', enabled: p.editFlags.canCut });
    items.push({ role: 'copy', enabled: p.editFlags.canCopy });
    if (p.isEditable) items.push({ role: 'paste', enabled: p.editFlags.canPaste }, { type: 'separator' }, { role: 'selectAll' });
    Menu.buildFromTemplate(items).popup();
  });
}

/** A chat popped out of the main window: small, on its own, same rules as the main window. */
const popupOptions = () => ({
  width: 460, height: 720, minWidth: 360, minHeight: 480,
  title: 'Jhamgat', backgroundColor: '#f3f5f9', autoHideMenuBar: true,
  ...frame(),
  webPreferences: webPreferences(),
});
/**
 * Windows: no File/Edit/View strip and no grey system title bar. The page draws a slim Jhamgat bar and Windows puts
 * its minimise/maximise/close buttons on it (titleBarOverlay), so the app looks like one piece, like Viber.
 */
const TITLE_BAR = { light: '#103f3b', dark: '#0c2829' };
function frame() {
  if (process.platform !== 'win32') return {};
  return { titleBarStyle: 'hidden', titleBarOverlay: { color: TITLE_BAR.light, symbolColor: '#ffffff', height: 34 } };
}
// ---- drawing on the screen being shared ------------------------------------------------------------------------
// A transparent layer over the shared display paints the strokes (so they are in the video), and a small toolbar,
// kept out of the capture, switches between drawing and using the computer.
let ink = null, inkTools = null;
const js = (w, code) => w && !w.isDestroyed() && w.webContents.executeJavaScript(code).catch(() => {});
const toPage = (event, detail) => js(win, `window.dispatchEvent(new CustomEvent(${JSON.stringify(event)}, { detail: ${JSON.stringify(detail ?? null)} }))`);
function closeInk() {
  for (const w of [ink, inkTools]) if (w && !w.isDestroyed()) w.destroy();
  ink = inkTools = null;
}
async function inkCommand(op, body) {
  if (op === 'open') {
    closeInk();
    const { screen } = require('electron');
    const displays = screen.getAllDisplays();
    const w = Number(body.width) || 0, h = Number(body.height) || 0;
    const near = (a, b) => Math.abs(a - b) <= 4;
    const d = displays.find((x) => near(x.size.width * x.scaleFactor, w) && near(x.size.height * x.scaleFactor, h))
      || displays.find((x) => near(x.size.width, w) && near(x.size.height, h))
      || screen.getPrimaryDisplay();
    const b = d.bounds;
    const base = { frame: false, transparent: true, hasShadow: false, resizable: false, movable: false, minimizable: false,
      maximizable: false, fullscreenable: false, skipTaskbar: true, show: false, backgroundColor: '#00000000', webPreferences: webPreferences() };
    ink = new BrowserWindow({ ...base, x: b.x, y: b.y, width: b.width, height: b.height, focusable: false, enableLargerThanScreen: true });
    ink.setAlwaysOnTop(true, 'screen-saver');
    ink.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
    ink.setIgnoreMouseEvents(true);
    inkTools = new BrowserWindow({ ...base, x: b.x + Math.round(b.width / 2 - 300), y: b.y + 60, width: 600, height: 52, movable: true });
    inkTools.setAlwaysOnTop(true, 'screen-saver', 1);
    inkTools.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
    inkTools.setContentProtection(true); // the toolbar is not in the shared video
    guard(ink.webContents);
    guard(inkTools.webContents);
    await Promise.all([ink.loadURL(ORIGIN + '/ink'), inkTools.loadURL(ORIGIN + '/ink-tools')]);
    if (!ink || ink.isDestroyed()) return false;
    ink.setBounds(b);
    const got = ink.getBounds();
    js(ink, `window.ink(${JSON.stringify({ t: 'setup', setup: { name: String(body.name || '').slice(0, 30), ox: got.x - b.x, oy: got.y - b.y, dw: b.width, dh: b.height } })})`);
    ink.showInactive();
    inkTools.show();
    return true;
  }
  if (!ink || ink.isDestroyed()) return op === 'close';
  switch (op) {
    case 'push': js(ink, `window.ink(${JSON.stringify(body)})`); return true;
    case 'out': toPage('ink-local', body); return true;
    case 'tool': {
      const drawing = !!body.drawing;
      ink.setIgnoreMouseEvents(!drawing);
      if (drawing) ink.setAlwaysOnTop(true, 'screen-saver');
      js(ink, `window.ink(${JSON.stringify({ t: 'tool', state: { tool: body.tool, color: body.color, drawing } })})`);
      return true;
    }
    case 'undo': js(ink, `window.dispatchEvent(new Event('ink-undo'))`); return true;
    case 'clear': {
      const m = { t: 'clear' };
      js(ink, `window.ink(${JSON.stringify(m)})`);
      toPage('ink-local', m);
      return true;
    }
    case 'close': closeInk(); toPage('ink-closed'); return true;
  }
  return false;
}
function setTitleBar(dark) {
  if (process.platform !== 'win32') return;
  for (const w of BrowserWindow.getAllWindows()) {
    try { w.setTitleBarOverlay({ color: dark ? TITLE_BAR.dark : TITLE_BAR.light, symbolColor: '#ffffff', height: 34 }); } catch {}
  }
}
function guard(contents) {
  restrictWindow(contents, (url) => shell.openExternal(url), popupOptions);
  textMenu(contents);
  contents.on('did-create-window', (child) => {
    child.setMenuBarVisibility(false);
    guard(child.webContents);
    child.on('page-title-updated', (e) => e.preventDefault());
  });
}

/** Run something in the page (menu items such as "Keyboard shortcuts"). */
function page(event) {
  const target = BrowserWindow.getFocusedWindow() || win;
  if (!target || target.isDestroyed()) return;
  target.webContents.executeJavaScript(`window.dispatchEvent(new CustomEvent(${JSON.stringify(event)}))`).catch(() => {});
}

function openWindow() {
  if (win) {
    if (win.isMinimized()) win.restore();
    win.show();
    win.focus();
    return;
  }
  const b = savedBounds();
  win = new BrowserWindow({
    title: 'Jhamgat',
    width: b.width || 1280, height: b.height || 840, x: b.x, y: b.y,
    minWidth: 900, minHeight: 600,
    backgroundColor: '#f3f5f9',
    show: false,
    ...frame(),
    webPreferences: webPreferences(),
  });
  if (b.maximized) win.maximize();
  win.once('ready-to-show', () => win.show());
  guard(win.webContents);
  // The page crashed or hung: start it again rather than leave a blank window.
  win.webContents.on('render-process-gone', (_e, d) => {
    if (d.reason !== 'clean-exit' && win && !win.isDestroyed()) setTimeout(() => win.loadURL(ORIGIN + '/'), 500);
  });
  win.on('unresponsive', () => { if (win && !win.isDestroyed()) win.webContents.forcefullyCrashRenderer(); });
  for (const e of ['resize', 'move']) win.on(e, debounce(saveBounds, 500));
  // The page puts the unread count in its title ("(3) Jhamgat"): show it on the Dock icon, flash the taskbar.
  let unread = 0;
  win.on('page-title-updated', (event, title) => {
    event.preventDefault();
    win.setTitle('Jhamgat');
    const n = Number((/^\((\d+)\)/.exec(title) || [])[1] || 0);
    if (process.platform === 'darwin') app.dock?.setBadge(n ? String(n) : '');
    else app.setBadgeCount(n);
    if (n > unread && !win.isFocused()) win.flashFrame(true);
    unread = n;
  });
  win.on('focus', () => win.flashFrame(false));
  win.on('close', saveBounds);
  win.on('closed', () => { win = undefined; });
  win.loadURL(ORIGIN + '/');
}

function debounce(fn, ms) {
  let t;
  return () => { clearTimeout(t); t = setTimeout(fn, ms); };
}

function reload() {
  if (win && !win.isDestroyed()) win.loadURL(ORIGIN + '/');
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => { if (app.isReady()) openWindow(); });
  // macOS keeps the app running with no window (click the Dock icon to reopen); Windows quits.
  app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
  app.on('activate', () => { if (app.isReady()) openWindow(); });
  app.whenReady().then(async () => {
    app.setAppUserModelId('com.jhamgat.desktop'); // Windows: notifications and taskbar grouping
    const ses = session.fromPartition(PARTITION);
    ses.setUserAgent(server.userAgent());
    // Voice messages and calls: macOS asks the person once for the microphone and camera; Windows uses its own
    // privacy settings.
    restrictSession(ses, async (types = ['audio']) => {
      if (process.platform !== 'darwin') return true;
      for (const t of types) {
        const what = t === 'video' ? 'camera' : 'microphone';
        if (systemPreferences.getMediaAccessStatus(what) !== 'granted' && !(await systemPreferences.askForMediaAccess(what))) return false;
      }
      return true;
    });
    // Screen sharing in calls: the page shows Jhamgat's own picker of screens and windows, and answers through
    // /bff/screen/choose. Only the app's pages can ask; nothing is shared until the person picks something.
    ses.setDisplayMediaRequestHandler(async (request, callback) => {
      const from = request.securityOrigin || request.frame?.url || '';
      const target = request.frame && BrowserWindow.getAllWindows().find((w) => w.webContents.mainFrame === request.frame)
        || BrowserWindow.getFocusedWindow() || win;
      if (!from.startsWith(ORIGIN) || !target) return callback({});
      let sources = [];
      try {
        sources = await desktopCapturer.getSources({ types: ['screen', 'window'], thumbnailSize: { width: 320, height: 200 }, fetchWindowIcons: true });
      } catch {}
      sources = sources.filter((x) => !x.name.startsWith('Jhamgat') || x.id.startsWith('screen:')).slice(0, 40);
      const list = sources.map((x) => ({
        id: x.id, name: x.name, screen: x.id.startsWith('screen:'),
        thumb: x.thumbnail.isEmpty() ? '' : x.thumbnail.toDataURL(),
        icon: x.appIcon && !x.appIcon.isEmpty() ? x.appIcon.toDataURL() : '',
      }));
      const denied = process.platform === 'darwin' && systemPreferences.getMediaAccessStatus('screen') !== 'granted';
      const timer = setTimeout(() => server.askScreen([], () => {}), 120000);
      server.askScreen(list.map((x) => x.id), (id) => {
        clearTimeout(timer);
        const pick = id && sources.find((x) => x.id === id);
        callback(pick ? { video: pick } : {});
      });
      target.webContents.executeJavaScript(
        `window.dispatchEvent(new CustomEvent('pick-screen', { detail: ${JSON.stringify({ sources: list, denied })} }))`).catch(() => {});
    }, { useSystemPicker: true }); // macOS 15+: Apple's own picker, which needs no Screen Recording permission
    server.onTitleBar(setTitleBar);
    server.onInk(inkCommand);
    server.onUpdate((op) => (op === 'install' ? updater.install() : updater.state()));
    updater.start(server.apiBase, (st) => toPage('app-update', st));
    ses.protocol.handle(SCHEME, server.handle);
    await server.loadToken();
    const loginItem = {
      label: 'Open at login', type: 'checkbox',
      checked: app.getLoginItemSettings().openAtLogin,
      click: (item) => app.setLoginItemSettings({ openAtLogin: item.checked }),
    };
    const settings = { label: 'Settings…', accelerator: 'CmdOrCtrl+,', click: () => page('open-settings') };
    Menu.setApplicationMenu(Menu.buildFromTemplate([
      ...(process.platform === 'darwin'
        ? [{ label: app.name, submenu: [
          { role: 'about' }, { type: 'separator' }, settings, loginItem, { type: 'separator' },
          { role: 'services' }, { type: 'separator' }, { role: 'hide' }, { role: 'hideOthers' }, { role: 'unhide' },
          { type: 'separator' }, { role: 'quit' },
        ] }]
        : [{ label: 'File', submenu: [settings, loginItem, { type: 'separator' }, { role: 'quit' }] }]),
      { role: 'editMenu' },
      { label: 'View', submenu: [
        { label: 'Reload Jhamgat', accelerator: 'CmdOrCtrl+R', click: reload },
        ...(devTools ? [{ role: 'toggleDevTools' }] : []),
        { type: 'separator' },
        { role: 'resetZoom' }, { role: 'zoomIn' }, { role: 'zoomOut' },
        { type: 'separator' },
        { role: 'togglefullscreen' },
      ] },
      { role: 'windowMenu' },
      { role: 'help', submenu: [
        { label: 'Keyboard Shortcuts', accelerator: 'CmdOrCtrl+/', click: () => page('show-shortcuts') },
        { label: 'Jhamgat Website', click: () => shell.openExternal('https://jhamgat.com') },
      ] },
    ]));
    app.setAboutPanelOptions({ applicationName: 'Jhamgat', applicationVersion: app.getVersion(), copyright: 'Jhamgat Desktop' });
    openWindow();
  });
}
