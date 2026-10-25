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
  async headers() {
    return [{
      source: '/:path*',
      headers: [
        { key: 'X-Content-Type-Options', value: 'nosniff' },
        { key: 'Referrer-Policy', value: 'strict-origin-when-cross-origin' },
        { key: 'X-Frame-Options', value: 'SAMEORIGIN' },
      ],
    }];
  },
};
