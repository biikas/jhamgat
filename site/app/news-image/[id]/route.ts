import { newsImage } from '../../../lib/content';

// Photos are sent as WebP, at most 1200 px wide: a fraction of the upload's size and still sharp on phones.
const resized = new Map<number, Buffer>();

async function toWebp(bytes: Buffer): Promise<Buffer | null> {
  try {
    const sharp = (await import('sharp')).default;
    return await sharp(bytes).rotate().resize({ width: 1200, withoutEnlargement: true }).webp({ quality: 80 }).toBuffer();
  } catch (e) {
    console.error('[site] news image resize:', (e as Error).message);
    return null;
  }
}

/** Photos of official Jhamgat posts only (checked in the database); everything else is 404. Path: /news-image/{id}.webp */
export async function GET(_req: Request, ctx: { params: Promise<{ id: string }> }) {
  const id = Number((await ctx.params).id.replace(/\.webp$/, ''));
  if (!Number.isInteger(id) || id <= 0) return new Response('Not found', { status: 404 });
  const img = await newsImage(id).catch(() => null);
  if (!img) return new Response('Not found', { status: 404 });
  let webp = resized.get(id);
  if (!webp) {
    const out = await toWebp(img.bytes);
    if (out) resized.set(id, (webp = out));
  }
  // Cached at Cloudflare for a day; a hidden post's photo disappears from the site at the latest after that.
  const headers = { 'Cache-Control': 'public, max-age=86400, s-maxage=86400' };
  return webp
    ? new Response(new Uint8Array(webp), { headers: { ...headers, 'Content-Type': 'image/webp' } })
    : new Response(new Uint8Array(img.bytes), { headers: { ...headers, 'Content-Type': img.type } });
}
