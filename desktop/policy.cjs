// What the window may do. Pages come only from jhamgat://app (served by server.cjs from the files inside the app);
// web links people click open in their normal browser; nothing else can be navigated to, framed or popped up.
const { ORIGIN } = require('./origin.cjs');

function allowed(url) {
  try {
    const target = new URL(url);
    return target.protocol === 'jhamgat:' && target.host === 'app' && !target.username && !target.password;
  } catch {
    return false;
  }
}

/** A web link worth handing to the system browser: http(s) only, no credentials in it. */
function external(url) {
  try {
    const target = new URL(url);
    return (target.protocol === 'https:' || target.protocol === 'http:') && !target.username && !target.password;
  } catch {
    return false;
  }
}

/** A chat popped out into its own window: jhamgat://app/chats?chat=<id> and nothing else. */
function popout(url) {
  try {
    const target = new URL(url);
    return allowed(url) && target.pathname === '/chats' && /^[1-9]\d{0,12}$/.test(target.searchParams.get('chat') || '')
      && [...target.searchParams.keys()].length === 1;
  } catch {
    return false;
  }
}

/** Notifications, copying and full screen are fine. The microphone (voice messages, calls) and the camera (video
 *  calls) are allowed for the app's own pages once the OS agrees; location, MIDI, USB and the rest are not asked for.
 *  `askMedia(types)` lets the OS ask the person first (macOS). Screen sharing goes through its own picker (main.cjs). */
const PERMITTED = new Set(['notifications', 'clipboard-sanitized-write', 'fullscreen']);
const MEDIA = new Set(['audio', 'video']);
const deviceMedia = (details) => {
  const types = details?.mediaTypes || [];
  return types.length > 0 && types.every((t) => MEDIA.has(t));
};

function restrictSession(session, askMedia = async () => true) {
  session.setPermissionRequestHandler((contents, permission, respond, details) => {
    const from = details?.requestingUrl || contents?.getURL?.() || '';
    if (permission === 'media') {
      if (!allowed(from) || !deviceMedia(details)) return respond(false);
      Promise.resolve(askMedia(details.mediaTypes)).then((ok) => respond(!!ok), () => respond(false));
      return;
    }
    respond(PERMITTED.has(permission) && allowed(from));
  });
  session.setPermissionCheckHandler((_contents, permission, origin, details) =>
    allowed(origin || '') && (PERMITTED.has(permission) || (permission === 'media' && MEDIA.has(details?.mediaType))));
}

function restrictWindow(contents, openExternal, popupOptions) {
  contents.setWindowOpenHandler(({ url }) => {
    if (popupOptions && popout(url)) return { action: 'allow', overrideBrowserWindowOptions: popupOptions() };
    if (openExternal && external(url)) openExternal(url);
    return { action: 'deny' };
  });
  for (const name of ['will-navigate', 'will-frame-navigate', 'will-redirect']) {
    contents.on(name, (event) => {
      if (allowed(event.url)) return;
      event.preventDefault();
      if (name === 'will-navigate' && openExternal && external(event.url)) openExternal(event.url);
    });
  }
  contents.on('will-attach-webview', (event) => event.preventDefault());
}

module.exports = { ORIGIN, allowed, external, popout, restrictSession, restrictWindow };
