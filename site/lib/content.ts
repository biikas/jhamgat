import fs from 'node:fs';
import path from 'node:path';
import { db } from './db';

/** A website section as saved in the admin panel (Website). Shapes match SiteContent.java. */
export type Block = Record<string, any>;
export type Content = Record<string, Block>;

export type NewsPost = { id: number; body: string | null; image: boolean; createdAt: string; supports: number; comments: number };

/** Small time-limited cache: admin edits show within 15 s and visits don't each hit the database. */
const TTL = 15_000;
const cache = new Map<string, { at: number; value: unknown }>();
async function cached<T>(key: string, load: () => Promise<T>): Promise<T> {
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < TTL) return hit.value as T;
  const value = await load();
  cache.set(key, { at: Date.now(), value });
  return value;
}

/** Every block, keyed by name. Empty when the database can't be reached (the page then hides those sections). */
export function getContent(): Promise<Content> {
  return cached('content', loadContent);
}

async function loadContent(): Promise<Content> {
  const pool = db();
  if (!pool) return {};
  try {
    const [rows] = await pool.query('SELECT block_key, content FROM site_block');
    const out: Content = {};
    for (const r of rows as any[]) {
      try {
        out[r.block_key] = JSON.parse(r.content);
      } catch {
        // A broken block is skipped, never the whole page.
      }
    }
    return out;
  } catch (e) {
    console.error('[site] content:', (e as Error).message);
    return {};
  }
}

/** The latest public posts of the official Jhamgat account (never anyone else's). */
export function getNews(limit: number): Promise<NewsPost[]> {
  return cached('news:' + limit, () => loadNews(limit));
}

async function loadNews(limit: number): Promise<NewsPost[]> {
  const pool = db();
  if (!pool) return [];
  try {
    const [rows] = await pool.query(
      // site_news: only the official account's public, visible posts (db/views.sql).
      `SELECT id, body, image_file_id, created_at, support_count, comment_count FROM site_news ORDER BY id DESC LIMIT ?`,
      [Math.max(1, Math.min(12, limit))],
    );
    return (rows as any[]).map((r) => ({
      id: Number(r.id),
      body: r.body,
      image: r.image_file_id != null,
      createdAt: new Date(r.created_at).toISOString(),
      supports: Number(r.support_count),
      comments: Number(r.comment_count),
    }));
  } catch (e) {
    console.error('[site] news:', (e as Error).message);
    return [];
  }
}

/** Photo of an official post, from the API's upload folder. Null unless the post is official, public and visible. */
export async function newsImage(postId: number): Promise<{ bytes: Buffer; type: string } | null> {
  const pool = db();
  const dir = process.env.UPLOAD_DIR;
  if (!pool || !dir) return null;
  const [rows] = await pool.query(
    'SELECT storage_key, content_type FROM site_news_image WHERE post_id = ?',
    [postId],
  );
  const r = (rows as any[])[0];
  if (!r || !/^[A-Za-z0-9_-]+$/.test(r.storage_key)) return null;
  const file = path.join(dir, r.storage_key);
  if (!fs.existsSync(file)) return null;
  return { bytes: fs.readFileSync(file), type: String(r.content_type) };
}

/** Avatar keys in gallery order (people, animals, things), from the app's avatar index. */
export function avatarKeys(): string[] {
  const txt = fs.readFileSync(path.join(process.cwd(), 'lib', 'avatars.txt'), 'utf8');
  return txt.split('\n').map((l) => l.trim().split('/')[1]).filter(Boolean);
}
