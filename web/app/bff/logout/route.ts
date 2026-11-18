import { NextRequest, NextResponse } from 'next/server';
import { API, SESSION_COOKIE, clearSession, forbidden, proxyHeaders, sameOrigin } from '@/lib/backend';

export const dynamic = 'force-dynamic';

/** "Log out" in the browser: ends this browser's session on the server, not just the cookie. */
export async function POST(req: NextRequest) {
  if (!sameOrigin(req)) return forbidden();
  const token = req.cookies.get(SESSION_COOKIE)?.value;
  if (token) await fetch(`${API}/api/auth/logout`, { method: 'POST', headers: proxyHeaders(req, token), cache: 'no-store' }).catch(() => null);
  const res = NextResponse.json({ ok: true }, { headers: { 'Cache-Control': 'no-store', 'Clear-Site-Data': '"cache", "storage"' } });
  clearSession(res);
  return res;
}
