import { NextRequest, NextResponse } from 'next/server';

/** The Jhamgat API on the same machine, and the secret that proves a request comes from this server. */
export const API = process.env.JHAMGAT_API_ORIGIN || 'http://127.0.0.1:7788';
const SECRET = process.env.WEB_PROXY_SECRET || '';
/** The address people use (https://web.jhamgat.com). Requests that change anything must come from it. */
const ORIGIN = process.env.WEB_ORIGIN || 'https://web.jhamgat.com';
const SECURE = ORIGIN.startsWith('https://');

// __Host- cookies: HTTPS only, this exact host only, whole site, can't be set by a subdomain.
export const SESSION_COOKIE = SECURE ? '__Host-jw_s' : 'jw_s';
export const POLL_COOKIE = SECURE ? '__Host-jw_p' : 'jw_p';

export function clientIp(req: NextRequest): string {
  // Only Cloudflare's tunnel reaches this server (it listens on 127.0.0.1), so its header is the real browser IP.
  return (req.headers.get('cf-connecting-ip') || req.headers.get('x-forwarded-for')?.split(',')[0] || '').trim().slice(0, 64);
}

export function proxyHeaders(req: NextRequest, token?: string): Headers {
  const h = new Headers();
  h.set('X-Jhamgat-Web', SECRET);
  h.set('X-Jhamgat-Client-Ip', clientIp(req));
  h.set('X-Jhamgat-Client-Ua', (req.headers.get('user-agent') || '').slice(0, 255));
  h.set('Accept', 'application/json');
  if (token) h.set('Authorization', `Bearer ${token}`);
  return h;
}

/** Cross-site request protection: anything that isn't a GET must come from our own page. */
export function sameOrigin(req: NextRequest): boolean {
  if (req.method === 'GET' || req.method === 'HEAD') return true;
  const site = req.headers.get('sec-fetch-site');
  const origin = req.headers.get('origin');
  if (origin) return origin === ORIGIN;
  return site === 'same-origin';
}

export function forbidden(message = 'Not allowed.') {
  return NextResponse.json({ code: 'FORBIDDEN', message }, { status: 403, headers: { 'Cache-Control': 'no-store' } });
}

export function setSession(res: NextResponse, token: string, expiresAt: string) {
  const exp = new Date(expiresAt);
  res.cookies.set(SESSION_COOKIE, token, { httpOnly: true, secure: SECURE, sameSite: 'strict', path: '/', expires: exp });
}

export function clearSession(res: NextResponse) {
  res.cookies.set(SESSION_COOKIE, '', { httpOnly: true, secure: SECURE, sameSite: 'strict', path: '/', maxAge: 0 });
}

export function configured() {
  return SECRET.length >= 32;
}
