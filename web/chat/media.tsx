import { ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Search, Star, X } from 'lucide-react';
import { api } from './api';

/**
 * The composer's media drawer, like Viber's and Snapchat's: Emoji, GIFs and Stickers in one place.
 * GIFs: Jhamgat's animated emoji (always there) plus online GIFs when the server names a provider (Klipy or GIPHY).
 * Online search runs from this app straight to the provider (Klipy requires requests from the person's own app);
 * the server only hands out the public client key. Results keep the provider's order.
 */

export type GifItem = { id: string; gif: string; preview: string; w: number; h: number; title: string };
type Provider = { provider: '' | 'klipy' | 'giphy'; key?: string; base?: string };
type Category = { name: string; items: [string, string][] };

// The same rules the server checks: what a chat message may carry as a GIF.
const NOTO = /^noto\/[0-9a-f_]{2,48}$/;
const TENOR = /^https:\/\/media\.tenor\.com\/[A-Za-z0-9_\-]{4,80}\/[A-Za-z0-9_\-.]{1,120}\.gif$/;
const KLIPY = /^https:\/\/static[0-9]?\.klipy\.(com|co)\/[A-Za-z0-9_\-./]{4,300}\.(gif|webp)$/;
const GIPHY = /^https:\/\/(media[0-9]?|i)\.giphy\.com\/[A-Za-z0-9_\-./]{4,300}\.(gif|webp)(\?[A-Za-z0-9_\-=&.]{0,200})?$/;
const online = (u: string) => !u.includes('..') && (TENOR.test(u) || KLIPY.test(u) || GIPHY.test(u));

/** Where a message's GIF loads from, or '' when it's not one we show. */
export function gifSrc(gif?: string) {
  if (!gif) return '';
  if (NOTO.test(gif)) return '/animation/' + gif.slice(5);
  return gif.length <= 512 && online(gif) ? gif : '';
}

const notoChar = (code: string) => String.fromCodePoint(...code.split('_').map((c) => parseInt(c, 16)));

let providerPromise: Promise<Provider> | undefined;
const provider = () =>
  (providerPromise ??= api<Provider>('/gifs/config').catch(() => {
    providerPromise = undefined;
    return { provider: '' } as Provider;
  }));

let catalogPromise: Promise<{ categories: Category[]; credit: string }> | undefined;
const catalog = () =>
  (catalogPromise ??= fetch('/jhamgat-media/gifs/catalog.json')
    .then((r) => (r.ok ? r.json() : Promise.reject()))
    .catch(() => {
      catalogPromise = undefined;
      return { categories: [], credit: '' };
    }));

/** A random id for this install (never the account): Klipy uses it to personalise trending. */
function customer() {
  let id = localStorage.getItem('jw-gif-customer');
  if (!id) localStorage.setItem('jw-gif-customer', (id = crypto.randomUUID()));
  return id;
}

function stored(key: string): GifItem[] {
  try {
    const v = JSON.parse(localStorage.getItem(key) || '[]');
    return Array.isArray(v) ? v.filter((x) => x && typeof x.gif === 'string' && gifSrc(x.gif)) : [];
  } catch {
    return [];
  }
}
const keep = (key: string, list: GifItem[], max: number) => localStorage.setItem(key, JSON.stringify(list.slice(0, max)));
export function rememberGif(item: GifItem) {
  keep('jw-gif-recent', [item, ...stored('jw-gif-recent').filter((x) => x.gif !== item.gif)], 48);
}

function fromKlipy(x: any): GifItem | null {
  const f = x?.file;
  if (!f || (x?.type && x.type !== 'gif')) return null;
  const media = (size: string, fmt: string) => f?.[size]?.[fmt];
  const prev = media('sm', 'webp') || media('sm', 'gif') || media('xs', 'webp') || media('md', 'webp') || media('md', 'gif');
  const full = media('md', 'gif') || media('hd', 'gif') || media('sm', 'gif') || media('md', 'webp');
  if (!prev?.url || !full?.url || !online(full.url) || !online(prev.url)) return null;
  return {
    id: 'k' + (x.id ?? x.slug ?? full.url),
    gif: full.url,
    preview: prev.url,
    w: Number(prev.width || full.width) || 1,
    h: Number(prev.height || full.height) || 1,
    title: String(x.title || x.slug || 'GIF').slice(0, 80),
  };
}

function fromGiphy(x: any): GifItem | null {
  const im = x?.images;
  const prev = im?.fixed_width_downsampled || im?.fixed_width;
  const full = im?.downsized_medium || im?.downsized || im?.original;
  const p = prev?.webp || prev?.url,
    g = full?.url;
  if (!p || !g || !online(p) || !online(g)) return null;
  return { id: 'g' + x.id, gif: g, preview: p, w: Number(prev.width) || 1, h: Number(prev.height) || 1, title: String(x.title || 'GIF').slice(0, 80) };
}

async function searchOnline(p: Provider, q: string, page: number, signal: AbortSignal): Promise<{ items: GifItem[]; more: boolean }> {
  if (!p.provider || !p.key) return { items: [], more: false };
  if (p.provider === 'klipy') {
    const kind = q ? 'search' : 'trending';
    const u = new URL(`${p.base}/api/v1/${encodeURIComponent(p.key)}/gifs/${kind}`);
    u.searchParams.set('page', String(page + 1));
    u.searchParams.set('per_page', '24');
    u.searchParams.set('customer_id', customer());
    u.searchParams.set('locale', 'np');
    u.searchParams.set('content_filter', 'medium');
    if (q) u.searchParams.set('q', q);
    const r = await fetch(u, { signal, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer' });
    if (!r.ok) throw Error('gifs');
    const body = await r.json();
    const list = body?.data?.data ?? body?.data ?? [];
    return { items: (Array.isArray(list) ? list : []).map(fromKlipy).filter(Boolean) as GifItem[], more: !!body?.data?.has_next };
  }
  const u = new URL(`${p.base}/v1/gifs/${q ? 'search' : 'trending'}`);
  u.searchParams.set('api_key', p.key);
  u.searchParams.set('limit', '24');
  u.searchParams.set('offset', String(page * 24));
  u.searchParams.set('rating', 'pg-13');
  u.searchParams.set('bundle', 'messaging_non_clips');
  if (q) u.searchParams.set('q', q);
  const r = await fetch(u, { signal, cache: 'no-store', credentials: 'omit', referrerPolicy: 'no-referrer' });
  if (!r.ok) throw Error('gifs');
  const body = await r.json();
  const list = Array.isArray(body?.data) ? body.data : [];
  const total = Number(body?.pagination?.total_count) || 0;
  return { items: list.map(fromGiphy).filter(Boolean) as GifItem[], more: (page + 1) * 24 < total };
}

// Mood chips, like Snapchat's: one tap searches.
const MOODS: [string, string][] = [
  ['😂', 'haha'], ['❤️', 'love'], ['😮', 'wow'], ['😢', 'sad'], ['😡', 'angry'], ['👍', 'yes'], ['👎', 'no'],
  ['🙏', 'thank you'], ['🎉', 'party'], ['💃', 'dance'], ['🤗', 'hug'], ['👋', 'bye'], ['🥟', 'hungry'],
  ['😴', 'tired'], ['🤦', 'facepalm'], ['🔥', 'fire'], ['🇳🇵', 'nepal'],
];
const CAT_ICONS: Record<string, string> = {
  Smileys: '😀', Love: '❤️', Hands: '👋', Gestures: '👋', Animals: '🐶', Food: '🍜', Party: '🎉', Celebration: '🎉',
  Nature: '🌸', Travel: '✈️', Objects: '💡', Symbols: '✨', Sports: '⚽', Weather: '🌦️', People: '🧑',
};

type Chip = { key: string; label: string; icon: string; q?: string; cat?: string };

function GifTab({ send }: { send: (g: GifItem) => void }) {
  const [p, setP] = useState<Provider>(),
    [cats, setCats] = useState<Category[]>(),
    [credit, setCredit] = useState('');
  const [q, setQ] = useState(''),
    [chip, setChip] = useState('start');
  const [items, setItems] = useState<GifItem[]>([]),
    [page, setPage] = useState(0),
    [more, setMore] = useState(false),
    [loading, setLoading] = useState(false),
    [failed, setFailed] = useState(false);
  const [favs, setFavs] = useState(() => stored('jw-gif-favs'));
  const [hover, setHover] = useState('');
  const grid = useRef<HTMLDivElement>(null);
  const recent = useMemo(() => stored('jw-gif-recent'), []);

  useEffect(() => {
    provider().then(setP);
    catalog().then((c) => {
      setCats(c.categories);
      setCredit(c.credit);
    });
  }, []);

  const chips: Chip[] = useMemo(() => {
    const list: Chip[] = [];
    if (favs.length) list.push({ key: 'favs', label: 'Favourites', icon: '⭐' });
    if (recent.length) list.push({ key: 'recent', label: 'Recent', icon: '🕘' });
    if (p?.provider) {
      list.push({ key: 'trending', label: 'Trending', icon: '🔥' });
      for (const [icon, word] of MOODS) list.push({ key: 'q:' + word, label: word[0].toUpperCase() + word.slice(1), icon, q: word });
    }
    for (const c of cats || []) list.push({ key: 'cat:' + c.name, label: c.name, icon: CAT_ICONS[c.name] || '✨', cat: c.name });
    return list;
  }, [favs.length, recent.length, p, cats]);

  // The chip shown first: favourites/recents when there are some, else trending, else the first emoji group.
  const active = chip === 'start' ? (chips.find((c) => c.key === 'recent' || c.key === 'trending') || chips.find((c) => c.cat))?.key || '' : chip;
  const current = chips.find((c) => c.key === active);
  const term = q.trim() || current?.q || '';
  const onlineView = !!p?.provider && (!!q.trim() || active === 'trending' || !!current?.q);

  useEffect(() => {
    if (!onlineView || !p) return;
    const abort = new AbortController();
    setLoading(true);
    setFailed(false);
    const timer = setTimeout(
      async () => {
        try {
          const r = await searchOnline(p, term, page, abort.signal);
          if (abort.signal.aborted) return;
          setItems((old) => {
            const seen = new Set(page ? old.map((x) => x.gif) : []);
            return [...(page ? old : []), ...r.items.filter((x) => !seen.has(x.gif))];
          });
          setMore(r.more && r.items.length > 0);
        } catch {
          if (!abort.signal.aborted) setFailed(true);
        } finally {
          if (!abort.signal.aborted) setLoading(false);
        }
      },
      q.trim() && page === 0 ? 400 : 0,
    );
    return () => {
      clearTimeout(timer);
      abort.abort();
    };
  }, [onlineView, p, term, page]);

  useEffect(() => {
    setPage(0);
    setItems([]);
    grid.current?.scrollTo({ top: 0 });
  }, [term, active]);

  // Jhamgat's own animated emoji: a category, or matched by name while searching.
  const local: GifItem[] = useMemo(() => {
    const all = cats || [];
    const needle = q.trim().toLowerCase();
    const pick = needle
      ? all.flatMap((c) => c.items).filter(([, name]) => name.toLowerCase().includes(needle))
      : current?.cat
        ? all.find((c) => c.name === current.cat)?.items || []
        : [];
    return pick.slice(0, needle ? 24 : 400).map(([code, title]) => ({
      id: 'n' + code,
      gif: 'noto/' + code,
      preview: '/jhamgat-media/gifs/noto/t/' + code + '.webp',
      w: 1,
      h: 1,
      title,
    }));
  }, [cats, q, current?.cat]);

  const shown: GifItem[] = q.trim()
    ? [...local, ...items]
    : active === 'favs'
      ? favs
      : active === 'recent'
        ? recent
        : current?.cat
          ? local
          : items;

  const toggleFav = (g: GifItem) => {
    const has = favs.some((x) => x.gif === g.gif);
    const next = has ? favs.filter((x) => x.gif !== g.gif) : [g, ...favs];
    keep('jw-gif-favs', next, 120);
    setFavs(next.slice(0, 120));
  };

  // Three masonry columns, filled shortest-first so the grid stays even (like Snapchat's).
  const columns = useMemo(() => {
    const cols: { items: GifItem[]; height: number }[] = [0, 1, 2].map(() => ({ items: [], height: 0 }));
    for (const g of shown) {
      const c = cols.reduce((a, b) => (b.height < a.height ? b : a));
      c.items.push(g);
      c.height += g.h / g.w;
    }
    return cols.map((c) => c.items);
  }, [shown]);

  const label = p?.provider === 'klipy' ? 'Search KLIPY' : p?.provider === 'giphy' ? 'Search GIPHY' : 'Search animated emoji';
  return (
    <div className="mx-gifs">
      <label className="mx-search">
        <Search />
        <input
          autoFocus
          value={q}
          maxLength={50}
          placeholder={label}
          aria-label={label}
          onChange={(e) => setQ(e.target.value)}
          onKeyDown={(e) => {
            if (e.key === 'Enter' && shown[0]) send(shown[0]);
          }}
        />
        {q && (
          <button aria-label="Clear search" onClick={() => setQ('')}>
            <X />
          </button>
        )}
      </label>
      {!q.trim() && (
        <div className="mx-chips" role="tablist" aria-label="GIF groups">
          {chips.map((c) => (
            <button
              key={c.key}
              role="tab"
              aria-selected={c.key === active}
              className={c.key === active ? 'on' : ''}
              onClick={() => setChip(c.key)}
            >
              <span aria-hidden>{c.icon}</span>
              {c.label}
            </button>
          ))}
        </div>
      )}
      <div
        className="mx-grid"
        ref={grid}
        onScroll={(e) => {
          const el = e.currentTarget;
          if (onlineView && more && !loading && el.scrollTop + el.clientHeight > el.scrollHeight - 300) setPage((n) => n + 1);
        }}
      >
        {shown.length > 0 && (
          <div className="mx-cols">
            {columns.map((col, i) => (
              <div key={i}>
                {col.map((g) => {
                  const noto = g.gif.startsWith('noto/');
                  const fav = favs.some((x) => x.gif === g.gif);
                  return (
                    <div
                      key={g.id}
                      className={'mx-tile' + (noto ? ' noto' : '')}
                      style={{ aspectRatio: noto ? '1' : `${g.w} / ${g.h}` }}
                      onPointerEnter={() => setHover(g.gif)}
                      onPointerLeave={() => setHover('')}
                    >
                      <button
                        className="mx-send"
                        title={g.title}
                        aria-label={'Send ' + g.title}
                        onClick={() => send(g)}
                        onContextMenu={(e) => {
                          e.preventDefault();
                          toggleFav(g);
                        }}
                      >
                        {noto && hover !== g.gif ? (
                          <img src={g.preview} alt={notoChar(g.gif.slice(5))} loading="lazy" draggable={false} />
                        ) : (
                          <img src={noto ? '/animation/' + g.gif.slice(5) : g.preview} alt={g.title} loading="lazy" draggable={false} />
                        )}
                      </button>
                      <button
                        className={'mx-fav' + (fav ? ' on' : '')}
                        aria-label={fav ? 'Remove from favourites' : 'Add to favourites'}
                        title={fav ? 'Remove from favourites' : 'Add to favourites'}
                        onClick={() => toggleFav(g)}
                      >
                        <Star />
                      </button>
                    </div>
                  );
                })}
              </div>
            ))}
          </div>
        )}
        {loading && (
          <div className="mx-cols ghost" aria-hidden>
            {[0, 1, 2].map((i) => (
              <div key={i}>
                {[1.2, 0.8, 1, 0.7].map((r, j) => (
                  <i key={j} style={{ aspectRatio: `1 / ${r}` }} />
                ))}
              </div>
            ))}
          </div>
        )}
        {!loading && !shown.length && (
          <p className="mx-empty">
            {failed
              ? 'Couldn’t reach GIFs. Check your connection.'
              : cats === undefined
                ? 'Loading…'
                : active === 'favs'
                  ? 'Right-click a GIF or tap ☆ to keep it here.'
                  : q.trim()
                    ? 'No GIFs for “' + q.trim() + '”.'
                    : 'Nothing here yet.'}
          </p>
        )}
      </div>
      <footer className="mx-credit">
        {p?.provider === 'klipy' ? <b>Powered by KLIPY</b> : p?.provider === 'giphy' ? <b>Powered by GIPHY</b> : null}
        <span>{credit}</span>
      </footer>
    </div>
  );
}

export type DrawerTab = 'emoji' | 'gifs' | 'stickers';

export function MediaDrawer({
  tab,
  setTab,
  close,
  sendGif,
  emoji,
  stickers,
}: {
  tab: DrawerTab;
  setTab: (t: DrawerTab) => void;
  close: () => void;
  sendGif: (g: GifItem) => void;
  emoji: ReactNode;
  stickers: ReactNode;
}) {
  const box = useRef<HTMLElement>(null);
  useEffect(() => {
    // A click elsewhere closes it (the composer's own emoji/GIF/sticker keys toggle it themselves).
    const away = (e: MouseEvent) => {
      const t = e.target as HTMLElement;
      if (box.current && !box.current.contains(t) && !t.closest?.('[data-drawer-key]')) close();
    };
    const timer = setTimeout(() => document.addEventListener('mousedown', away), 0);
    return () => {
      clearTimeout(timer);
      document.removeEventListener('mousedown', away);
    };
  }, [close]);
  return (
    <section
      ref={box}
      className="mx-drawer"
      role="dialog"
      aria-label="Emoji, GIFs and stickers"
      onClick={(e) => e.stopPropagation()}
      onKeyDown={(e) => {
        if (e.key === 'Escape') {
          e.stopPropagation();
          close();
        }
      }}
    >
      <header className="mx-tabs" role="tablist">
        {(
          [
            ['emoji', 'Emoji'],
            ['gifs', 'GIFs'],
            ['stickers', 'Stickers'],
          ] as [DrawerTab, string][]
        ).map(([k, label]) => (
          <button key={k} role="tab" aria-selected={tab === k} className={tab === k ? 'on' : ''} onClick={() => setTab(k)}>
            {label}
          </button>
        ))}
        <button className="mx-close" aria-label="Close" onClick={close}>
          <X />
        </button>
      </header>
      <div className="mx-body">
        {tab === 'emoji' ? emoji : tab === 'gifs' ? <GifTab send={sendGif} /> : <div className="mx-stickers">{stickers}</div>}
      </div>
    </section>
  );
}
