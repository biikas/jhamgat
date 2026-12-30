import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { NextRequest } from 'next/server';
import { SESSION_COOKIE } from '@/lib/backend';

export const dynamic = 'force-dynamic';
const html = readFileSync(join(process.cwd(), 'app/chats/shell.html'), 'utf8');

export function GET(req: NextRequest) {
  const headers = { 'Cache-Control': 'private, no-store' };
  if (!req.cookies.get(SESSION_COOKIE)?.value)
    return new Response(null, { status: 307, headers: { ...headers, Location: '/' } });
  return new Response(html, { headers: { ...headers, 'Content-Type': 'text/html; charset=utf-8' } });
}
