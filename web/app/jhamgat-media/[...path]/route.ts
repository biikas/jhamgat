import { NextRequest, NextResponse } from 'next/server';
import { API } from '@/lib/backend';

export const dynamic = 'force-dynamic';

/** Jhamgat's GIF library (public files on the API server), served from this site so the page stays same-origin. */
export async function GET(_req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  const { path } = await ctx.params;
  if (path[0] !== 'gifs' || path.some((s) => !/^[a-z0-9_.-]+$/i.test(s) || s === '..' || s === '.')) {
    return new NextResponse('Not found', { status: 404 });
  }
  const r = await fetch(`${API}/jhamgat-media/${path.join('/')}`, { cache: 'no-store' }).catch(() => null);
  if (!r || !r.ok) return new NextResponse('Not found', { status: 404 });
  return new NextResponse(r.body, {
    headers: { 'Content-Type': r.headers.get('content-type') || 'application/octet-stream', 'Cache-Control': 'public, max-age=604800' },
  });
}
