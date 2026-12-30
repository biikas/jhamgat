import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { NextRequest } from 'next/server';
import { SESSION_COOKIE } from '@/lib/backend';

export const dynamic = 'force-dynamic';

// One self-contained response. QR creation can begin before any external assets load.
const styles = readFileSync(join(process.cwd(), 'app/globals.css'), 'utf8').split('/* App */')[0];
const icon = readFileSync(join(process.cwd(), 'public/jhamgat-icon.png')).toString('base64');
const login = readFileSync(join(process.cwd(), 'app/login.html'), 'utf8')
  .replaceAll('/jhamgat-icon.png', 'data:image/png;base64,' + icon)
  .replace('__LOGIN_CSS__', () => styles);

export function GET(req: NextRequest) {
  const headers = { 'Cache-Control': 'private, no-store' };
  if (req.cookies.get(SESSION_COOKIE)?.value) {
    return new Response(null, { status: 307, headers: { ...headers, Location: '/chats' } });
  }
  return new Response(login, { headers: { ...headers, 'Content-Type': 'text/html; charset=utf-8' } });
}
