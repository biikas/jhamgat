import { NextRequest, NextResponse } from 'next/server';
import { API, POLL_COOKIE, forbidden, proxyHeaders, sameOrigin, setSession } from '@/lib/backend';

export const dynamic = 'force-dynamic';

/** Has the phone approved this browser yet? On approval the session goes straight into an HttpOnly cookie. */
export async function POST(req: NextRequest) {
  if (!sameOrigin(req)) return forbidden();
  const raw = req.cookies.get(POLL_COOKIE)?.value || '';
  const dot = raw.indexOf('.');
  if (dot <= 0) return NextResponse.json({ status: 'EXPIRED' }, { headers: { 'Cache-Control': 'no-store' } });
  const h = proxyHeaders(req);
  h.set('Content-Type', 'application/json');
  const r = await fetch(`${API}/api/link/poll`, {
    method: 'POST', headers: h, cache: 'no-store',
    body: JSON.stringify({ linkId: raw.slice(0, dot), pollSecret: raw.slice(dot + 1) }),
  });
  const body = await r.json().catch(() => ({ status: 'EXPIRED' }));
  const res = NextResponse.json({ status: body.status === 'LINKED' ? 'LINKED' : body.status || 'EXPIRED' }, { headers: { 'Cache-Control': 'no-store' } });
  if (body.status === 'LINKED' && body.token) setSession(res, body.token, body.expiresAt);
  if (body.status !== 'WAITING') res.cookies.set(POLL_COOKIE, '', { path: '/', maxAge: 0, secure: POLL_COOKIE.startsWith('__Host-') });
  return res;
}
