import { newsImage } from '../../../lib/content';

/** Photos of official Jhamgat posts only (checked in the database); everything else is 404. */
export async function GET(_req: Request, ctx: { params: Promise<{ id: string }> }) {
  const id = Number((await ctx.params).id);
  if (!Number.isInteger(id) || id <= 0) return new Response('Not found', { status: 404 });
  const img = await newsImage(id).catch(() => null);
  if (!img) return new Response('Not found', { status: 404 });
  return new Response(new Uint8Array(img.bytes), { headers: { 'Content-Type': img.type, 'Cache-Control': 'public, max-age=3600' } });
}
