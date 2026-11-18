/**
 * web.jhamgat.com: Jhamgat Web. The browser never sees the session token: it lives in an HttpOnly cookie and this
 * server adds it when it forwards /api calls to the Jhamgat API on the same machine.
 */
const csp = [
  "default-src 'self'",
  // Next.js hydrates with small inline scripts; no eval, nothing from other sites.
  // The app is Flutter compiled for the web: it runs WebAssembly (CanvasKit), never eval.
  "script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'",
  "worker-src 'self' blob:",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https://media.tenor.com",
  "font-src 'self' https://fonts.gstatic.com",
  "connect-src 'self' https://fonts.gstatic.com https://fonts.googleapis.com",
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
    return [
      { source: '/app', destination: '/app/index.html' },
      { source: '/app/', destination: '/app/index.html' },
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
        { key: 'Permissions-Policy', value: 'camera=(), microphone=(), geolocation=(), payment=(), usb=()' },
        { key: 'Cross-Origin-Opener-Policy', value: 'same-origin' },
        { key: 'X-Robots-Tag', value: 'noindex, nofollow' },
      ],
    }, {
      // A new app build must reach browsers straight away.
      source: '/app/:file(index.html|flutter_bootstrap.js|flutter_service_worker.js|main.dart.js|version.json|manifest.json)?',
      headers: [{ key: 'Cache-Control', value: 'no-cache' }],
    }];
  },
};
