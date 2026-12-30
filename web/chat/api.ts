export type Person = {
  id: number;
  name: string;
  displayName?: string;
  avatarFileId?: number;
  official?: boolean;
  verified?: boolean;
};
export type Presence = { online: boolean; lastSeenAt?: string };
export type Chat = {
  id: number;
  kind: string;
  name: string;
  myStatus: string;
  restricted?: boolean;
  archived?: boolean;
  /** Archived only in my own list. */
  archivedByMe?: boolean;
  peer?: Person;
  peerPresence?: Presence;
  memberCount: number;
  lastMessage?: { text: string; at: string; mine: boolean };
  lastActivityAt: string;
  muted: boolean;
  unreadCount: number;
  owe: number;
  owed: number;
  currency?: string;
};
export type Message = {
  unread?: boolean;
  id: number;
  mine: boolean;
  sender?: Person;
  createdAt: string;
  body?: string;
  kind: string;
  edited: boolean;
  blockedSender?: boolean;
  deleted?: boolean;
  imageFileId?: number;
  gif?: string;
  plan?: { title: string; startAt: string; location?: string; goingCount: number };
  expense?: { id?: number; title: string; total: number; payer?: Person };
  recipientCount: number;
  deliveredCount: number;
  seenCount: number;
  replyTo?: { id: number; sender: string; snippet: string };
  pinned?: boolean;
  mentions?: { id: number; name: string }[];
  mentionsMe?: boolean;
  mediaSeconds?: number;
  clientId?: string;
  sticker?: string;
  reactions?: { count: number; emoji: string; mine: boolean }[];
  poll?: import('./poll').Poll;
};
export type Events = {
  version: number;
  typing: Person[];
  presence: Record<string, Presence>;
  latestMessageId: number;
};
export async function api<T>(path: string, data?: unknown, signal?: AbortSignal, method?: 'DELETE' | 'PATCH' | 'PUT'): Promise<T> {
  const form = data instanceof FormData;
  const response = await fetch('/api' + path, {
    cache: 'no-store',
    method: method || (data === undefined ? 'GET' : 'POST'),
    signal: signal
      ? AbortSignal.any([signal, AbortSignal.timeout(40000)])
      : AbortSignal.timeout(path === '/files' ? 300000 : path.endsWith('/ask') ? 65000 : 30000),
    headers: form || data === undefined ? {} : { 'Content-Type': 'application/json' },
    body: form ? data : JSON.stringify(data),
  });
  if (response.status === 401) {
    document.body.replaceChildren();
    location.replace('/');
    throw Error('Please sign in again.');
  }
  if (!response.ok) {
    const e = await response.json().catch(() => null);
    throw Object.assign(Error(e?.message || 'Could not connect. Please try again.'), { code: e?.code as string | undefined });
  }
  const body = await response.text();
  return (body ? JSON.parse(body) : undefined) as T;
}
export function clock(date: string) {
  return new Date(date).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
}
export function day(date: string) {
  const d = new Date(date),
    now = new Date();
  if (d.toDateString() === now.toDateString()) return 'Today';
  now.setDate(now.getDate() - 1);
  return d.toDateString() === now.toDateString()
    ? 'Yesterday'
    : d.toLocaleDateString([], {
        day: 'numeric',
        month: 'short',
        ...(d.getFullYear() !== now.getFullYear() ? { year: 'numeric' } : {}),
      });
}
export const amount = (value: number, currency = 'NPR') =>
  (currency === 'NPR' ? 'Rs' : currency) +
  ' ' +
  (value / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 });
export const file = (id: number) => '/api/files/' + id;
