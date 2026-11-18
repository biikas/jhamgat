/** Calls go to this site only; the server adds the session. A 401 means this browser was logged out. */
export class ApiError extends Error {
  constructor(public status: number, public code: string, message: string) { super(message); }
}

let onLogout: (() => void) | null = null;
export function onSignedOut(f: () => void) { onLogout = f; }

export async function api(path: string, init?: RequestInit & { json?: unknown }): Promise<any> {
  const headers: Record<string, string> = { Accept: 'application/json' };
  let body = init?.body;
  if (init?.json !== undefined) { headers['Content-Type'] = 'application/json'; body = JSON.stringify(init.json); }
  const r = await fetch(path, { ...init, body, headers: { ...headers, ...(init?.headers as any) }, credentials: 'same-origin', cache: 'no-store' });
  const text = await r.text();
  const data = text ? (() => { try { return JSON.parse(text); } catch { return text; } })() : null;
  if (!r.ok) {
    if (r.status === 401 && onLogout) onLogout();
    throw new ApiError(r.status, data?.code || 'ERROR', data?.message || 'Something went wrong.');
  }
  return data;
}

export const fileUrl = (id: number | string) => `/api/files/${id}`;
export const gifUrl = (gif: string) => gif.startsWith('noto/') ? `/media/gifs/noto/a/${gif.slice(5)}.webp` : gif;
