// This file is inlined after the Flutter loader and build configuration.
(async () => {
  const splash = document.getElementById('jw-splash');
  const message = splash.querySelector('div');
  const retry = document.createElement('button');
  retry.textContent = 'Try again';
  retry.style.cssText = 'background:#fcf7ef;color:#08685d;padding:12px 24px;border:none;border-radius:24px;font:inherit;cursor:pointer';
  const compatibility = new URL(location.href).searchParams.has('compat');
  retry.onclick = () => location.replace(compatibility ? '/app' : '/app?compat=1');
  function offerRetry() {
    message.textContent = 'Jhamgat is taking longer than usual.';
    splash.append(retry);
  }
  const timer = setTimeout(offerRetry, 12000);
  window.addEventListener('flutter-first-frame', () => {
    clearTimeout(timer);
    // The installed desktop window has no browser navigation bar.
    const back = document.createElement('a');
    back.href = '/chats';
    back.textContent = '← Chats';
    back.style.cssText = 'position:fixed;left:12px;bottom:12px;z-index:10;border-radius:24px;background:#08685d;color:white;padding:8px 14px;font:600 13px system-ui;text-decoration:none;box-shadow:0 2px 8px #0002';
    document.body.append(back);
  }, {once: true});
  if ('serviceWorker' in navigator) {
    try {
      const sw = navigator.serviceWorker;
      const registration = sw.register('/startup-worker.js', {scope: '/app'});
      if (!sw.controller) {
        await Promise.race([
          registration.then(() => sw.controller || new Promise(resolve => sw.addEventListener('controllerchange', resolve, {once: true}))),
          new Promise(resolve => setTimeout(resolve, 1200))
        ]);
      } else registration.catch(() => {});
    } catch { /* The normal browser loader still works without a service worker. */ }
  }
  // Wait for the worker before preloading so slow fonts also get a backup.
  for (const href of __JW_HINTS__) {
    const link = document.createElement('link');
    link.rel = 'preload';
    link.as = 'fetch';
    link.crossOrigin = 'anonymous';
    link.href = href;
    document.head.append(link);
  }
  try {
    // The release also contains the JS/CanvasKit build for compatibility mode.
    await _flutter.loader.load({config: compatibility ? {renderer: 'canvaskit'} : {}});
  } catch { offerRetry(); }
})();
