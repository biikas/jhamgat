import { NextRequest, NextResponse } from 'next/server';
import { API, POLL_COOKIE, configured, forbidden, proxyHeaders, sameOrigin } from '@/lib/backend';

export const dynamic = 'force-dynamic';

/** A fresh QR code. The poll secret goes into an HttpOnly cookie: page scripts never see it. */
export async function POST(req: NextRequest) {
  if (!sameOrigin(req)) return forbidden();
  if (!configured()) return NextResponse.json({ code: 'OFF', message: 'Jhamgat Web is being set up. Try again soon.' }, { status: 503 });
  const r = await fetch(`${API}/api/link/start`, { method: 'POST', headers: proxyHeaders(req), cache: 'no-store' });
  const body = await r.json().catch(() => ({}));
  if (!r.ok) return NextResponse.json(body, { status: r.status, headers: { 'Cache-Control': 'no-store' } });
  const res = NextResponse.json({ linkId: body.linkId, qr: body.qr, ttlSeconds: body.ttlSeconds }, { headers: { 'Cache-Control': 'no-store' } });
  res.cookies.set(POLL_COOKIE, `${body.linkId}.${body.pollSecret}`, {
    httpOnly: true, secure: POLL_COOKIE.startsWith('__Host-'), sameSite: 'strict', path: '/', maxAge: 120,
  });
  return res;
}
