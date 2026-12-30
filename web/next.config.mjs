/**
 * web.jhamgat.com: Jhamgat Web. The browser never sees the session token: it lives in an HttpOnly cookie and this
 * server adds it when it forwards /api calls to the Jhamgat API on the same machine.
 */
import fs from 'node:fs';

/** The current app build: deploy.sh puts each Flutter build in public/app/<version>/ and writes the version here. */
const appVersion = (() => { try { return fs.readFileSync('public/app/VERSION', 'utf8').trim(); } catch { return ''; } })();

const csp = [
  "default-src 'self'",
  // Next.js hydrates with small inline scripts; no eval, nothing from other sites.
  // The app is Flutter compiled for the web: it runs WebAssembly (CanvasKit), never eval.
  "script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'",
  "worker-src 'self' blob:",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https://media.tenor.com https://static.klipy.com https://static1.klipy.com https://static2.klipy.com https://static.klipy.co https://media.giphy.com https://media0.giphy.com https://media1.giphy.com https://media2.giphy.com https://media3.giphy.com https://media4.giphy.com https://i.giphy.com",
  "font-src 'self' https://fonts.gstatic.com",
  "connect-src 'self' https://fonts.gstatic.com https://fonts.googleapis.com https://api.klipy.com https://api.giphy.com",
  "media-src 'self' blob:",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
  // Nobody can show Jhamgat Web inside their own page (stops "scan this code" tricks and clickjacking).
  "frame-ancestors 'none'",
].join('; ');

export default {
  output: 'standalone',
  poweredByHeader: false,
  images: { unoptimized: true },
  // The phone app compiled for the web lives in public/app; the API's legal pages show at the same paths as on jhamgat.com.
  async rewrites() {
    const api = process.env.JHAMGAT_API_ORIGIN || 'http://127.0.0.1:7788';
    const launch = appVersion && fs.existsSync('public/launch.html')
      ? '/launch.html' : appVersion ? `/app/${appVersion}/index.html` : '/app/index.html';
    return [
      { source: '/startup/app/:version(\\d{10,})/:file+/asset', destination: '/app/:version/:file+' },
      { source: '/animation/:code([0-9a-f_]{2,48})', destination: '/jhamgat-media/gifs/noto/a/:code.webp' },
      { source: '/app', destination: launch },
      { source: '/app/', destination: launch },
      ...['privacy', 'terms', 'delete-account', 'legal/:path*'].map((p) => ({ source: `/${p}`, destination: `${api}/${p}` })),
    ];
  },
  async headers() {
    return [{
      source: '/:path*',
      headers: [
        { key: 'Content-Security-Policy', value: csp },
        { key: 'X-Frame-Options', value: 'DENY' },
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'no-referrer' },
        { key: 'Strict-Transport-Security', value: 'max-age=31536000; includeSubDomains' },
        // Calls: microphone, camera and screen sharing for Jhamgat's own pages only.
        { key: 'Permissions-Policy', value: 'camera=(self), microphone=(self), display-capture=(self), geolocation=(), payment=(), usb=()' },
        { key: 'Cross-Origin-Opener-Policy', value: 'same-origin' },
        { key: 'X-Robots-Tag', value: 'noindex, nofollow' },
      ],
    }, {
      // The app page itself is never cached, so a new release shows up on the next visit...
      source: '/app',
      headers: [
        { key: 'Cache-Control', value: 'no-store' },
        // Cross-origin isolation lets Flutter's fast WebAssembly renderer use threads.
        { key: 'Cross-Origin-Embedder-Policy', value: 'credentialless' },
      ],
    }, {
      source: '/startup/app/:version(\\d{10,})/:file+/asset',
      headers: [
        { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        { key: 'Cross-Origin-Resource-Policy', value: 'same-origin' },
      ],
    }, {
      // ...while each release's files live under their own version path and never change: cache them for a year
      // (browsers and Cloudflare's edge), so repeat visits load almost nothing.
      source: '/app/:version(\\d{10,})/:path*',
      headers: [
        { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        { key: 'Cross-Origin-Embedder-Policy', value: 'credentialless' },
        { key: 'Cross-Origin-Resource-Policy', value: 'same-origin' },
      ],
    }];
  },
};
