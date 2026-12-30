import { createReadStream, promises as fs } from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { Readable } from 'node:stream';

/**
 * Jhamgat Desktop downloads: /download/mac (Apple silicon), /download/mac-intel, /download/windows, and
 * /download/latest.json. The installers live on the server in DOWNLOAD_DIR (default ~/jhamgat-site/downloads) with a
 * latest.json naming the current files, so a new release is "copy the files, update latest.json"; the links stay the same.
 */
export const dynamic = 'force-dynamic';

const DIR = process.env.DOWNLOAD_DIR || path.join(os.homedir(), 'jhamgat-site', 'downloads');
type Latest = { version: string; date?: string; notes?: string; files: Partial<Record<'mac' | 'mac-intel' | 'windows', string>> };

async function latest(): Promise<Latest | null> {
  try {
    return JSON.parse(await fs.readFile(path.join(DIR, 'latest.json'), 'utf8'));
  } catch {
    return null;
  }
}

export async function GET(req: Request, { params }: { params: Promise<{ file: string }> }) {
  const { file } = await params;
  const info = await latest();
  if (file === 'latest.json') {
    if (!info) return Response.json({ message: 'No desktop release yet.' }, { status: 404 });
    return Response.json({ version: info.version, date: info.date, notes: info.notes, platforms: Object.keys(info.files || {}) }, { headers: { 'Cache-Control': 'no-store' } });
  }
  if (file !== 'mac' && file !== 'mac-intel' && file !== 'windows') return new Response('Not found', { status: 404 });
  const name = info?.files?.[file];
  // Only plain file names from latest.json, never a path.
  if (!name || !/^[A-Za-z0-9._-]+\.(dmg|exe|zip)$/.test(name)) return new Response('This download isn’t available yet.', { status: 404 });
  const full = path.join(DIR, name);
  let size: number;
  try {
    size = (await fs.stat(full)).size;
  } catch {
    return new Response('This download isn’t available yet.', { status: 404 });
  }
  const type = name.endsWith('.dmg') ? 'application/x-apple-diskimage' : name.endsWith('.exe') ? 'application/vnd.microsoft.portable-executable' : 'application/zip';
  // Resumable downloads: honour a single "bytes=start-end" range.
  const range = /^bytes=(\d*)-(\d*)$/.exec(req.headers.get('range') || '');
  if (range && (range[1] || range[2])) {
    let start = range[1] ? Number(range[1]) : size - Number(range[2]);
    let end = range[1] && range[2] ? Number(range[2]) : size - 1;
    start = Math.max(0, start);
    end = Math.min(end, size - 1);
    if (start > end) return new Response(null, { status: 416, headers: { 'Content-Range': `bytes */${size}` } });
    const part = Readable.toWeb(createReadStream(full, { start, end })) as unknown as ReadableStream;
    return new Response(part, {
      status: 206,
      headers: {
        'Content-Type': type,
        'Content-Length': String(end - start + 1),
        'Content-Range': `bytes ${start}-${end}/${size}`,
        'Accept-Ranges': 'bytes',
        'Content-Disposition': `attachment; filename="${name}"`,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
      },
    });
  }
  const body = Readable.toWeb(createReadStream(full)) as unknown as ReadableStream;
  return new Response(body, {
    headers: {
      'Accept-Ranges': 'bytes',
      'Content-Type': type,
      'Content-Length': String(size),
      'Content-Disposition': `attachment; filename="${name}"`,
      'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}
