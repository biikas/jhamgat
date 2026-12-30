// Only public versioned Flutter startup resources. Leave navigations, API calls,
// user content and cookies entirely to the browser. No service worker cache.
self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil(self.clients.claim()));

const boot = /^\/app\/\d{10,}\/(?:main\.dart\.(?:m?js|wasm)|canvaskit\/(?:chromium\/)?(?:skwasm(?:_heavy)?|canvaskit)\.(?:js|wasm)|assets\/(?:FontManifest\.json|AssetManifest\.bin\.json|(?:fonts|assets\/brand)\/[\w./-]+\.(?:ttf|otf)))$/;

self.addEventListener('fetch', event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== 'GET' || request.mode === 'navigate' || url.origin !== self.location.origin ||
      url.search || !boot.test(url.pathname)) return;
  event.respondWith(loadAsset(url));
});

async function loadAsset(url) {
  // If the CDN stalls before headers, race a different URL for the same file.
  // Let an active download finish without starting another large transfer.
  const primary = new AbortController();
  const backup = new AbortController();
  async function get(path, controller) {
    const response = await fetch(path, {
      credentials: 'omit', redirect: 'error', signal: controller.signal
    });
    if (!response.ok) throw new Error('Asset unavailable');
    return response;
  }
  let timer;
  const slow = new Promise(resolve => { timer = setTimeout(resolve, 2200); });
  const first = get(url.href, primary);
  const ready = await Promise.race([first.catch(() => null), slow]);
  clearTimeout(timer);
  if (ready) return ready;
  const second = get('/startup' + url.pathname + '/asset', backup);
  return Promise.any([
    first.then(response => { backup.abort(); return response; }),
    second.then(response => { primary.abort(); return response; })
  ]);
}
