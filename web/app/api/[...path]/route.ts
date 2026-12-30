import { NextRequest, NextResponse } from 'next/server';
import { API, SESSION_COOKIE, clearSession, forbidden, proxyHeaders, sameOrigin } from '@/lib/backend';

export const dynamic = 'force-dynamic';
export const maxDuration = 60;

/** Paths a browser must never reach through here (sign-in codes, linking, developer tools). */
const DENY = [/^auth\/otp/, /^link\//, /^dev\//, /^admin/, /^support\/recovery/];
const MAX_UPLOAD = 10 * 1024 * 1024;

async function forward(req: NextRequest, ctx: { params: Promise<{ path: string[] }> }) {
  const { path } = await ctx.params;
  const p = path.map(encodeURIComponent).join('/');
  if (path.some((s) => s === '..' || s === '.' || s.includes('/')) || DENY.some((d) => d.test(p))) return forbidden();
  if (!sameOrigin(req)) return forbidden();
  const token = req.cookies.get(SESSION_COOKIE)?.value;
  if (!token) return NextResponse.json({ code: 'UNAUTHENTICATED', message: 'Scan the code with your phone to continue.' }, { status: 401 });

  const h = proxyHeaders(req, token);
  const ct = req.headers.get('content-type');
  if (ct) h.set('Content-Type', ct);
  h.set('Accept', req.headers.get('accept') || 'application/json');
  let body: ArrayBuffer | undefined;
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    const len = Number(req.headers.get('content-length') || 0);
    if (len > MAX_UPLOAD) return NextResponse.json({ code: 'TOO_BIG', message: 'That file is too big.' }, { status: 413 });
    body = await req.arrayBuffer();
    if (body.byteLength > MAX_UPLOAD) return NextResponse.json({ code: 'TOO_BIG', message: 'That file is too big.' }, { status: 413 });
  }
  const url = `${API}/api/${p}${req.nextUrl.search}`;
  let r: Response;
  try {
    r = await fetch(url, { method: req.method, headers: h, body, cache: 'no-store', redirect: 'manual' });
  } catch {
    return NextResponse.json({ code: 'OFFLINE', message: 'Jhamgat is not reachable right now.' }, { status: 502 });
  }
  const out = new Headers();
  for (const k of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag', 'last-modified']) {
    const v = r.headers.get(k);
    if (v) out.set(k, v);
  }
  // Photos may be cached by this browser only; everything else is never stored.
  out.set('Cache-Control', path[0] === 'files' && r.ok && !r.headers.get('cache-control')?.includes('no-store') ? 'private, max-age=3600' : 'no-store');
  const res = new NextResponse(r.body, { status: r.status, headers: out });
  if (r.status === 401) clearSession(res);
  return res;
}

export const GET = forward;
export const POST = forward;
export const PUT = forward;
export const PATCH = forward;
export const DELETE = forward;
