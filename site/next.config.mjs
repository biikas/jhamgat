/** jhamgat.com. Runs as a standalone Node server next to the Jhamgat API on the same machine. */
const api = process.env.JHAMGAT_API_ORIGIN || 'http://127.0.0.1:7788';

export default {
  output: 'standalone',
  poweredByHeader: false,
  images: { unoptimized: true },
  // Privacy, terms and account deletion are the API's own pages; jhamgat.com shows them at the same paths.
  async rewrites() {
    return ['privacy', 'terms', 'delete-account', 'legal/:path*'].map((p) => ({ source: `/${p}`, destination: `${api}/${p}` }));
  },
  // Short links for social posts: jhamgat.com/app (and /get, /download, /android) open the Play Store listing.
  async redirects() {
    const play = 'https://play.google.com/store/apps/details?id=np.jhamgat.app';
    return ['app', 'get', 'download', 'android', 'play'].map((p) => ({ source: `/${p}`, destination: play, permanent: false }));
  },
  async headers() {
    return [{
      source: '/:path*',
      headers: [
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
        { key: 'X-Frame-Options', value: 'SAMEORIGIN' },
      ],
    }, ...['/avatars/:file*', '/brand/:file*'].map((source) => ({
      // Images rarely change: phones keep them a week and refresh them quietly after that.
      source,
      headers: [{ key: 'Cache-Control', value: 'public, max-age=604800, stale-while-revalidate=86400' }],
    }))];
  },
};
