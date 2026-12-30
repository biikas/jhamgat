import { PersonInfo, Panel } from './panels';
import { MediaDrawer, gifSrc, rememberGif } from './media';
import { Fragment, ReactNode, useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import {
  ChartBar,
  AlertCircle,
  ArrowDown,
  ArrowLeft,
  ArrowUp,
  Bell,
  BellOff,
  BellPlus,
  Check,
  CheckCheck,
  ChevronLeft,
  ChevronRight,
  Clock3,
  Copy,
  Download,
  ExternalLink,
  EyeOff,
  Info,
  Mic,
  MoreHorizontal,
  Paperclip,
  ScreenShare,
  Receipt,
  Pause,
  Phone,
  Pencil,
  PictureInPicture2,
  Pin,
  PinOff,
  Play,
  Plus,
  Reply,
  RotateCw,
  Search,
  Send,
  Smile,
  Sticker as StickerIcon,
  Trash2,
  UsersRound,
  Video,
  Wallet,
  X,
} from 'lucide-react';
import { incoming } from './sound';
import { joinRoom, startDirect, useCalls } from './call';
import { Bills, BillScreen, captureScreenshot } from './bills';
import { LinkCard, NewPoll, PollCard } from './poll';
import { Status, StatusLine } from './status';
import { api, amount, Chat, Message, Events, Person, clock, day, file } from './api';
import { Rich, emojiOnly, firstLink, desktop } from './format';
import { EmojiPicker, quickReactions } from './emoji';
import { Menu, MenuItem, toast } from './menu';
import { STICKERS, sticker as findSticker, Sticker } from './stickers';

const mac = navigator.platform.includes('Mac');
export const mod = mac ? '⌘' : 'Ctrl+';

export function Avatar({ person, chat, size = 40 }: { person?: Person; chat?: Chat; size?: number }) {
  const user = person || chat?.peer;
  if (user?.official && !user.avatarFileId) {
    const logo = document.querySelector<HTMLLinkElement>('link[rel=icon]')?.href;
    return (
      <span className="avatar official" style={{ width: size, height: size }}>
        <img alt="" src={logo} />
      </span>
    );
  }
  const label = user?.name || user?.displayName || chat?.name || 'Me';
  const name = label.trim().split(/\s+/);
  const initials = ((name[0][0] || '?') + (name.length > 1 ? name.at(-1)![0] : '')).toUpperCase();
  const hue = [165, 208, 265, 18, 336, 188, 235][
    Array.from(label).reduce((sum, ch) => sum + ch.charCodeAt(0), 0) % 7
  ];
  return (
    <span
      className="avatar"
      style={{
        width: size,
        height: size,
        background: 'hsl(' + hue + ' 56% 90%)',
        color: 'hsl(' + hue + ' 47% 33%)',
        fontSize: size * 0.34,
      }}
    >
      {chat && !chat.peer ? <UsersRound size={size * 0.49} /> : initials}
      {user?.avatarFileId ? (
        <img
          key={user.avatarFileId}
          loading="lazy"
          alt=""
          src={file(user.avatarFileId)}
          onError={(e) => e.currentTarget.removeAttribute('src')}
        />
      ) : null}
      {chat?.peerPresence?.online && <i />}
    </span>
  );
}

const seconds = (s: number) => Math.floor(s / 60) + ':' + String(Math.floor(s % 60)).padStart(2, '0');

function StickerCard({ s, small }: { s: Sticker; small?: boolean }) {
  return (
    <span
      className={'sticker' + (small ? ' small' : '')}
      role="img"
      aria-label={'Sticker: ' + s.en}
      style={{ background: `linear-gradient(135deg, ${s.c[0]}, ${s.c[1]})`, boxShadow: `0 6px 16px ${s.c[1]}55` }}
    >
      <span>{s.art}</span>
      <b>{s.np}</b>
      {!small && <small>{s.en}</small>}
    </span>
  );
}

function Voice({ src, length }: { src: string; length?: number }) {
  const ref = useRef<HTMLAudioElement>(null);
  const [playing, setPlaying] = useState(false),
    [at, setAt] = useState(0),
    [total, setTotal] = useState(length || 0);
  const bars = useMemo(() => Array.from({ length: 28 }, (_, i) => 30 + Math.abs(Math.sin(i * 1.7 + src.length)) * 70), [src]);
  const progress = total ? at / total : 0;
  return (
    <div className="voice">
      <button
        className="play"
        aria-label={playing ? 'Pause voice message' : 'Play voice message'}
        onClick={() => {
          const a = ref.current!;
          if (a.paused) a.play().catch(() => toast('Couldn’t play this voice message.'));
          else a.pause();
        }}
      >
        {playing ? <Pause /> : <Play />}
      </button>
      <button
        className="wave"
        aria-label="Seek"
        onClick={(e) => {
          const r = e.currentTarget.getBoundingClientRect();
          const a = ref.current!;
          if (total) a.currentTime = ((e.clientX - r.left) / r.width) * total;
        }}
      >
        {bars.map((h, i) => (
          <i key={i} style={{ height: h + '%' }} className={i / bars.length < progress ? 'on' : ''} />
        ))}
      </button>
      <small>{seconds(playing || at ? at : total)}</small>
      <audio
        ref={ref}
        preload="metadata"
        src={src}
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
        onEnded={() => {
          setPlaying(false);
          setAt(0);
        }}
        onTimeUpdate={(e) => setAt(e.currentTarget.currentTime)}
        onLoadedMetadata={(e) => {
          const d = e.currentTarget.duration;
          if (Number.isFinite(d) && d > 0) setTotal(d);
        }}
      />
    </div>
  );
}

function Media({ m, zoom }: { m: Message; zoom: (src: string) => void }) {
  if (m.gif) {
    const src = gifSrc(m.gif);
    if (src) return <img className="gif" src={src} alt="GIF" loading="lazy" />;
  }
  const s = findSticker(m.sticker);
  if (s) return <StickerCard s={s} />;
  if (!m.imageFileId) return null;
  const src = file(m.imageFileId);
  if (m.kind === 'VOICE') return <Voice src={src} length={m.mediaSeconds} />;
  if (m.kind === 'VIDEO') return <video controls preload="metadata" src={src} />;
  return (
    <button className="photo" onClick={() => zoom(src)}>
      <img src={src} alt="Shared photo" loading="lazy" />
    </button>
  );
}

type Member = { user: Person; isMe: boolean; role?: string };

function Details({
  chat,
  close,
  media,
  members,
  pinned,
  jump,
  open,
  zoom,
  refresh,
}: {
  chat: Chat;
  close: () => void;
  media: Message[];
  members: Member[];
  pinned: Message[];
  jump: (id: number) => void;
  open: (id: number) => void;
  zoom: (src: string) => void;
  refresh: () => void;
}) {
  const [member, showMember] = useState<Person>();
  const [muting, setMuting] = useState(false);
  async function mute(value: boolean, hours?: number) {
    setMuting(true);
    try {
      await api('/groups/' + chat.id + '/mute', { value, hours });
      refresh();
      toast(value ? (hours ? `Muted for ${hours >= 24 ? hours / 24 + ' days' : hours + ' hours'}` : 'Muted') : 'Notifications on');
    } catch (e) {
      toast((e as Error).message);
    } finally {
      setMuting(false);
    }
  }
  return (
    <aside className="details">
      <header>
        <h2>{chat.peer ? 'Contact' : 'Group'} info</h2>
        <button aria-label="Close details" onClick={close}>
          <X />
        </button>
      </header>
      {chat.peer ? (
        <PersonInfo person={chat.peer} open={open} />
      ) : (
        <>
          <Avatar chat={chat} size={80} />
          <h2>{chat.name}</h2>
          <p>{chat.memberCount} members</p>
        </>
      )}
      <div className="mute">
        {chat.muted ? (
          <button disabled={muting} onClick={() => mute(false)}>
            <Bell /> Turn notifications on
          </button>
        ) : (
          <>
            <b>
              <BellOff /> Mute
            </b>
            <span>
              {[
                ['8 hours', 8],
                ['1 week', 168],
                ['Always', undefined],
              ].map(([label, h]) => (
                <button key={label} disabled={muting} onClick={() => mute(true, h as number | undefined)}>
                  {label}
                </button>
              ))}
            </span>
          </>
        )}
      </div>
      {!chat.peer?.official && (
        <div className="balance">
          <b>
            <Wallet />
            Shared balance
          </b>
          {chat.owed || chat.owe ? (
            <>
              {!!chat.owed && <span>You get {amount(chat.owed, chat.currency)}</span>}
              {!!chat.owe && <span>You owe {amount(chat.owe, chat.currency)}</span>}
            </>
          ) : (
            <span>All settled</span>
          )}
        </div>
      )}
      {!!pinned.length && (
        <>
          <h3>Pinned</h3>
          {pinned.map((m) => (
            <button key={m.id} className="pinned-row" onClick={() => jump(m.id)}>
              <Pin />
              <span>{m.body || (m.kind === 'IMAGE' ? 'Photo' : m.kind === 'VIDEO' ? 'Video' : 'Message')}</span>
            </button>
          ))}
        </>
      )}
      {!!media.length && (
        <>
          <h3>Photos and videos</h3>
          <div className="photos">
            {media
              .slice(-9)
              .reverse()
              .map((m) =>
                m.kind === 'VIDEO' ? (
                  <button key={m.id} className="video-thumb" onClick={() => jump(m.id)} aria-label="Go to video">
                    <video src={file(m.imageFileId!)} preload="metadata" muted />
                    <Play />
                  </button>
                ) : (
                  <button key={m.id} onClick={() => zoom(file(m.imageFileId!))}>
                    <img src={file(m.imageFileId!)} alt="Shared photo" loading="lazy" />
                  </button>
                ),
              )}
          </div>
        </>
      )}
      {!!members.length && (
        <>
          <h3>{members.length} members</h3>
          {members.map((row) => (
            <button className="person" key={row.user.id} onClick={() => showMember(row.user)}>
              <Avatar person={row.user} size={32} />
              <span>{row.isMe ? 'You' : row.user.name}</span>
              {(row.role === 'OWNER' || row.role === 'ADMIN') && <small className="push">Admin</small>}
            </button>
          ))}
        </>
      )}
      {member && (
        <Panel title="Profile" close={() => showMember(undefined)}>
          <PersonInfo
            key={member.id}
            person={member}
            own={members.some((row) => row.isMe && row.user.id === member.id)}
            open={(id) => {
              showMember(undefined);
              open(id);
            }}
          />
        </Panel>
      )}
    </aside>
  );
}

function Lightbox({ list, index, go, close }: { list: string[]; index: number; go: (i: number) => void; close: () => void }) {
  const src = list[index];
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (e.key === 'ArrowLeft' && index > 0) go(index - 1);
      if (e.key === 'ArrowRight' && index < list.length - 1) go(index + 1);
    };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [index, list.length, go]);
  return (
    <div className="zoom" role="dialog" aria-label="Photo" onClick={close}>
      <div className="zoom-bar" onClick={(e) => e.stopPropagation()}>
        <span>{list.length > 1 ? `${index + 1} of ${list.length}` : 'Photo'}</span>
        <a href={src} download={'jhamgat-photo-' + src.split('/').pop() + '.jpg'} aria-label="Save photo" title="Save photo">
          <Download />
        </a>
        <button aria-label="Close photo" onClick={close}>
          <X />
        </button>
      </div>
      {index > 0 && (
        <button
          className="zoom-nav prev"
          aria-label="Previous photo"
          onClick={(e) => {
            e.stopPropagation();
            go(index - 1);
          }}
        >
          <ChevronLeft />
        </button>
      )}
      <img src={src} alt="Shared photo" onClick={(e) => e.stopPropagation()} />
      {index < list.length - 1 && (
        <button
          className="zoom-nav next"
          aria-label="Next photo"
          onClick={(e) => {
            e.stopPropagation();
            go(index + 1);
          }}
        >
          <ChevronRight />
        </button>
      )}
    </div>
  );
}

function Highlight({ text, term }: { text: string; term: string }) {
  if (!term) return <>{text}</>;
  const parts = text.split(new RegExp('(' + term.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + ')', 'ig'));
  return (
    <>
      {parts.map((p, i) => (i % 2 ? <mark key={i}>{p}</mark> : <Fragment key={i}>{p}</Fragment>))}
    </>
  );
}

type Kind = 'IMAGE' | 'VIDEO' | 'VOICE';
type Attachment = { file: File; kind: Kind; preview: string; seconds?: number };
type Pending = {
  key: string;
  text: string;
  gif?: string;
  sticker?: string;
  attachment?: Attachment;
  reply?: Message;
  mentionIds: number[];
  fileId?: number;
  failed?: string;
  at: string;
};

const IMAGES = ['image/jpeg', 'image/png', 'image/webp'];
const VIDEOS = ['video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp'];
const MB = 1024 * 1024;

function videoLength(f: File): Promise<number | undefined> {
  return new Promise((done) => {
    const v = document.createElement('video');
    const url = URL.createObjectURL(f);
    const finish = (n?: number) => {
      URL.revokeObjectURL(url);
      done(n);
    };
    v.preload = 'metadata';
    v.onloadedmetadata = () => finish(Number.isFinite(v.duration) ? Math.round(v.duration) : undefined);
    v.onerror = () => finish();
    setTimeout(() => finish(), 4000);
    v.src = url;
  });
}

function merge(a: Message[], b: Message[]) {
  const byId = new Map<number, Message>();
  for (const m of a) byId.set(m.id, m);
  for (const m of b) byId.set(m.id, m);
  return [...byId.values()].sort((x, y) => x.id - y.id);
}

const draftKey = (id: number) => 'jw-draft-' + id;
const sameMinuteGroup = (a?: Message, b?: Message) =>
  !!a &&
  !!b &&
  a.kind !== 'SYSTEM' &&
  b.kind !== 'SYSTEM' &&
  (a.mine ? b.mine : a.sender?.id === b.sender?.id && !b.mine) &&
  Date.parse(b.createdAt) - Date.parse(a.createdAt) < 5 * 60000 &&
  day(a.createdAt) === day(b.createdAt);

function preview(m: Message) {
  if (m.body && !m.gif && m.kind !== 'VOICE') return m.body;
  return m.kind === 'VOICE'
    ? 'Voice message'
    : m.kind === 'VIDEO'
      ? 'Video'
      : m.gif
        ? 'GIF'
        : m.sticker
          ? 'Sticker'
          : m.imageFileId
            ? 'Photo'
            : 'Message';
}

export function Thread({
  chat,
  refresh,
  back,
  open,
  plan,
  solo,
  channel,
}: {
  channel?: { topic?: string; space: string };
  open: (id: number) => void;
  plan: (t: string) => void;
  chat: Chat;
  refresh: () => void;
  back: () => void;
  solo?: boolean;
}) {
  const base = '/groups/' + chat.id;
  const [messages, setMessages] = useState<Message[]>(),
    [events, setEvents] = useState<Events>(),
    [pending, setPending] = useState<Pending[]>([]);
  const [text, setText] = useState(() => localStorage.getItem(draftKey(chat.id)) || ''),
    [reply, setReply] = useState<Message>(),
    [editing, setEditing] = useState<Message>(),
    [attachments, setAttachments] = useState<Attachment[]>([]),
    [gif, selectGif] = useState('');
  const [panel, setPanel] = useState<'gifs' | 'emoji' | 'stickers'>(),
    [reacting, setReacting] = useState<number>(),
    [menu, setMenu] = useState<{ x: number; y: number; m: Message }>(),
    [confirm, setConfirm] = useState<Message>(),
    [seenBy, setSeenBy] = useState<{ m: Message; seen?: { user: Person; readUpTo?: string }[]; notSeen?: { user: Person }[] }>();
  const [bills, setBills] = useState<BillScreen>();
  const [newPoll, setNewPoll] = useState(false);
  const [peerStatus, setPeerStatus] = useState<Status>();
  useEffect(() => {
    setPeerStatus(undefined);
    if (!chat.peer || chat.peer.official) return;
    const abort = new AbortController();
    api<{ status?: Status }>('/people/' + chat.peer.id, undefined, abort.signal)
      .then((p) => setPeerStatus(p.status))
      .catch(() => {});
    return () => abort.abort();
  }, [chat.peer?.id]);
  const [info, setInfo] = useState(false),
    [zoom, setZoom] = useState(''),
    [search, setSearch] = useState<string>(),
    [flash, setFlash] = useState<number>();
  const [error, setError] = useState(''),
    [away, setAway] = useState(false),
    [older, setOlder] = useState(false),
    [loadingOlder, setLoadingOlder] = useState(false),
    [dragging, setDragging] = useState(false),
    [saving, setSaving] = useState(false);
  const [members, setMembers] = useState<Member[]>([]),
    [mention, setMention] = useState<{ q: string; start: number; index: number }>();
  const [recording, setRecording] = useState<number>(),
    [, tick] = useState(0);
  const area = useRef<HTMLDivElement>(null),
    input = useRef<HTMLTextAreaElement>(null),
    upload = useRef<HTMLInputElement>(null),
    findInput = useRef<HTMLInputElement>(null);
  const revision = useRef(0),
    read = useRef(0),
    typing = useRef(0),
    loadedId = useRef(0),
    firstUnread = useRef<number | undefined>(undefined),
    placed = useRef(false),
    anchor = useRef<{ h: number; t: number } | undefined>(undefined),
    queue = useRef(Promise.resolve()),
    mentioned = useRef(new Map<number, string>()),
    recorder = useRef<{ r: MediaRecorder; chunks: Blob[]; start: number; stream: MediaStream; cancel: boolean } | undefined>(undefined),
    messagesRef = useRef<Message[] | undefined>(undefined);
  messagesRef.current = messages;
  const latest = messages?.at(-1)?.id;
  const official = !!chat.peer?.official;
  const calls = useCalls();

  useEffect(() => {
    const last = messages?.at(-1);
    if (last && !solo) incoming(chat, last);
  }, [messages, chat, solo]);

  useEffect(() => {
    if (chat.peer) return;
    api<{ members: Member[] }>('/groups/' + chat.id)
      .then((r) => setMembers(r.members))
      .catch(() => {});
  }, [chat.id, chat.peer]);

  const load = useCallback(
    async (signal?: AbortSignal) => {
      const seq = ++revision.current;
      const result = await api<Message[]>(base + '/messages', undefined, signal);
      if (seq !== revision.current) return;
      loadedId.current = result.at(-1)?.id || 0;
      if (!messagesRef.current) {
        firstUnread.current = result.find((m) => m.unread && !m.mine)?.id;
        setOlder(result.length > 0);
        setMessages(result);
        return;
      }
      const first = result[0]?.id ?? Infinity;
      setMessages((prev) => [...(prev || []).filter((m) => m.id < first), ...result]);
    },
    [base],
  );

  useEffect(() => {
    const controller = new AbortController(),
      signal = controller.signal;
    let version: number | undefined;
    const initial = load(signal).catch(() => {
      if (!signal.aborted) setError('Couldn’t load messages.');
    });
    async function listen() {
      while (!signal.aborted) {
        try {
          const ev: Events = await api(
            base + '/events' + (version == null ? '' : '?since=' + version),
            undefined,
            signal,
          );
          if (signal.aborted) return;
          setEvents(ev);
          await initial;
          if (
            (version != null && ev.version !== version) ||
            (version == null && ev.latestMessageId > loadedId.current)
          )
            await load(signal);
          version = ev.version;
        } catch {
          if (!signal.aborted) await new Promise((r) => setTimeout(r, 4000));
        }
      }
    }
    listen();
    return () => controller.abort();
  }, [base, load]);

  function bottom() {
    const el = area.current;
    if (el) {
      el.scrollTop = el.scrollHeight;
      setAway(false);
    }
  }
  // Where the chat opens: at the first unread message if there is one, otherwise at the newest.
  useLayoutEffect(() => {
    const el = area.current;
    if (!messages || !el) return;
    if (anchor.current) {
      el.scrollTop = el.scrollHeight - anchor.current.h + anchor.current.t;
      anchor.current = undefined;
      return;
    }
    if (!placed.current) {
      placed.current = true;
      const target = firstUnread.current && document.getElementById('msg-' + firstUnread.current);
      if (target) {
        el.scrollTop = target.offsetTop - 90;
        setAway(el.scrollHeight - el.clientHeight - el.scrollTop > 90);
      } else bottom();
      return;
    }
  }, [messages]);
  useLayoutEffect(() => {
    if (placed.current && !away && search === undefined) bottom();
  }, [latest, search, pending.length]);

  async function loadOlder() {
    const list = messagesRef.current;
    if (loadingOlder || !older || !list?.length) return false;
    setLoadingOlder(true);
    try {
      const page = await api<Message[]>(base + '/messages?beforeId=' + list[0].id);
      const el = area.current;
      if (el) anchor.current = { h: el.scrollHeight, t: el.scrollTop };
      // Nothing older than what's shown (or a server that ignores beforeId): this is the start.
      const fresh = page.filter((m) => m.id < list[0].id);
      if (!fresh.length) {
        anchor.current = undefined;
        setOlder(false);
        return false;
      }
      setMessages((prev) => merge(fresh, prev || []));
      return true;
    } catch {
      toast('Couldn’t load earlier messages.');
      return false;
    } finally {
      setLoadingOlder(false);
    }
  }

  async function jump(id: number) {
    setInfo(false);
    setSearch(undefined);
    for (let i = 0; i < 8 && !document.getElementById('msg-' + id); i++) {
      if (!(await loadOlder())) break;
      await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    }
    const el = document.getElementById('msg-' + id);
    if (!el) return toast('That message isn’t available any more.');
    el.scrollIntoView({ block: 'center', behavior: 'smooth' });
    setFlash(id);
    setTimeout(() => setFlash((f) => (f === id ? undefined : f)), 1800);
  }

  useEffect(() => {
    const newest = messages?.filter((m) => !m.mine && m.unread).at(-1);
    function seen() {
      if (
        !newest ||
        away ||
        search !== undefined ||
        document.hidden ||
        !document.hasFocus() ||
        read.current >= newest.id
      )
        return;
      read.current = newest.id;
      api(base + '/read', { messageId: newest.id })
        .then(refresh)
        .catch(() => {
          read.current = 0;
        });
    }
    seen();
    window.addEventListener('focus', seen);
    return () => window.removeEventListener('focus', seen);
  }, [messages, away, search, base, refresh]);

  // Stop a recording if the chat closes.
  useEffect(
    () => () => {
      const r = recorder.current;
      if (r) {
        r.cancel = true;
        r.r.stop();
      }
    },
    [],
  );
  useEffect(() => {
    if (recording == null) return;
    const t = setInterval(() => {
      tick((n) => n + 1);
      if (Date.now() - recording > 5 * 60000) stopRecording(false);
    }, 250);
    return () => clearInterval(t);
  }, [recording]);

  function focusInput() {
    requestAnimationFrame(() => input.current?.focus());
  }
  // Opening a chat puts the cursor in the message box, so you can type straight away.
  useEffect(() => {
    const t = setTimeout(() => {
      const busy = document.querySelector('.scrim, [role=dialog]:not(.call-stage)');
      if (!busy && !window.getSelection()?.toString()) input.current?.focus({ preventScroll: true });
    }, 60);
    return () => clearTimeout(t);
  }, [chat.id]);
  function edit(t: string, caret?: number) {
    setText(t);
    if (!editing) {
      if (t) localStorage.setItem(draftKey(chat.id), t);
      else localStorage.removeItem(draftKey(chat.id));
    }
    const before = t.slice(0, caret ?? t.length);
    const m = !chat.peer && /(^|\s)@([\p{L}\p{N}_]{0,20})$/u.exec(before);
    setMention(m ? { q: m[2].toLowerCase(), start: before.length - m[2].length - 1, index: 0 } : undefined);
    if (t && !editing && Date.now() - typing.current > 3500) {
      typing.current = Date.now();
      api(base + '/typing', { typing: true }).catch(() => {});
    }
  }
  const candidates = mention
    ? members
        .filter((r) => !r.isMe && r.user.name.toLowerCase().split(/\s+/).some((w) => w.startsWith(mention.q)))
        .slice(0, 6)
    : [];
  function chooseMention(p: Person) {
    if (!mention) return;
    const first = p.name.split(/\s+/)[0];
    const caret = input.current?.selectionStart ?? text.length;
    const next = text.slice(0, mention.start) + '@' + first + ' ' + text.slice(caret);
    mentioned.current.set(p.id, first);
    setMention(undefined);
    edit(next, mention.start + first.length + 2);
    requestAnimationFrame(() => {
      const el = input.current;
      if (el) {
        el.focus();
        el.selectionStart = el.selectionEnd = mention.start + first.length + 2;
      }
    });
  }

  /** Capture one frame of a screen or window (the person picks it) and add it as a photo, ready to send. */
  async function captureScreen() {
    const f = await captureScreenshot();
    if (!f) return;
    await attach([f]);
    focusInput();
  }

  async function attach(files: File[]) {
    const next: Attachment[] = [];
    for (const f of files.slice(0, 10)) {
      if (IMAGES.includes(f.type)) {
        if (f.size > 8 * MB) {
          setError(`“${f.name}” is over 8 MB. Photos can be up to 8 MB.`);
          continue;
        }
        next.push({ file: f, kind: 'IMAGE', preview: URL.createObjectURL(f) });
      } else if (VIDEOS.includes(f.type)) {
        if (f.size > 48 * MB) {
          setError(`“${f.name}” is over 48 MB. Choose a shorter video.`);
          continue;
        }
        next.push({ file: f, kind: 'VIDEO', preview: URL.createObjectURL(f), seconds: await videoLength(f) });
      } else setError('You can send photos (JPG, PNG, WebP) and videos (MP4, MOV, WebM).');
    }
    if (next.length) {
      selectGif('');
      setEditing(undefined);
      setAttachments((a) => [...a, ...next].slice(0, 10));
      focusInput();
    }
  }

  // Messages being sent live here (the source of truth) and are mirrored into state for drawing.
  const outbox = useRef(new Map<string, Pending>());
  function setOut(key: string, change?: Partial<Pending>) {
    const p = outbox.current.get(key);
    if (p && change) outbox.current.set(key, { ...p, ...change });
    if (!change) outbox.current.delete(key);
    setPending([...outbox.current.values()]);
  }
  async function deliver(key: string) {
    const p = outbox.current.get(key);
    if (!p) return;
    setOut(key, { failed: undefined });
    try {
      let fileId = p.fileId;
      const a = p.attachment;
      if (a && !fileId) {
        const form = new FormData();
        form.append('file', a.file);
        form.append('purpose', a.kind === 'VIDEO' ? 'CHAT_VIDEO' : a.kind === 'VOICE' ? 'CHAT_VOICE' : 'CHAT_IMAGE');
        fileId = (await api<{ id: number }>('/files', form)).id;
        setOut(key, { fileId });
      }
      const msg = await api<Message>(base + '/messages', {
        body: p.gif ? 'GIF' : p.sticker ? 'Sticker' : p.text,
        gif: p.gif,
        sticker: p.sticker,
        clientId: key,
        replyToId: p.reply?.id,
        imageFileId: a?.kind === 'IMAGE' ? fileId : undefined,
        videoFileId: a?.kind === 'VIDEO' ? fileId : undefined,
        voiceFileId: a?.kind === 'VOICE' ? fileId : undefined,
        mediaSeconds: a?.seconds,
        mentionIds: p.mentionIds.length ? p.mentionIds : undefined,
      });
      revision.current++;
      setMessages((prev) => merge(prev || [], [msg]));
      setOut(key);
      refresh();
    } catch (e) {
      setOut(key, { failed: (e as Error).message });
    }
  }
  function retry(key: string) {
    queue.current = queue.current.then(() => deliver(key));
  }
  function enqueue(item: Omit<Pending, 'key' | 'at' | 'mentionIds'> & { mentionIds?: number[] }) {
    const p: Pending = { mentionIds: [], ...item, key: crypto.randomUUID(), at: new Date().toISOString() };
    outbox.current.set(p.key, p);
    setPending([...outbox.current.values()]);
    setAway(false);
    retry(p.key);
  }

  async function send() {
    if (!messages) return;
    const body = text.trim();
    if (editing) {
      if (!body || body === editing.body) return cancelEdit();
      setSaving(true);
      try {
        const updated = await api<Message>('/messages/' + editing.id, { body }, undefined, 'PATCH');
        setMessages((prev) => prev?.map((m) => (m.id === updated.id ? updated : m)));
        cancelEdit();
      } catch (e) {
        setError((e as Error).message);
      } finally {
        setSaving(false);
      }
      return;
    }
    if (!body && !attachments.length && !gif) return;
    const ids = [...mentioned.current].filter(([, name]) => body.includes('@' + name)).map(([id]) => id);
    if (gif) enqueue({ text: '', gif, reply });
    else if (attachments.length)
      attachments.forEach((a, i) =>
        enqueue({ text: i === 0 ? body : '', attachment: a, reply: i === 0 ? reply : undefined, mentionIds: i === 0 ? ids : [] }),
      );
    else enqueue({ text: body, reply, mentionIds: ids });
    setText('');
    localStorage.removeItem(draftKey(chat.id));
    mentioned.current.clear();
    selectGif('');
    setAttachments([]);
    setReply(undefined);
    setSearch(undefined);
    setPanel(undefined);
    setMention(undefined);
    focusInput();
  }

  function startEdit(m: Message) {
    setEditing(m);
    setReply(undefined);
    setAttachments([]);
    selectGif('');
    setText(m.body || '');
    requestAnimationFrame(() => {
      const el = input.current;
      if (el) {
        el.focus();
        el.selectionStart = el.selectionEnd = el.value.length;
      }
    });
  }
  function cancelEdit() {
    setEditing(undefined);
    setText(localStorage.getItem(draftKey(chat.id)) || '');
    focusInput();
  }

  async function react(id: number, emoji: string) {
    setReacting(undefined);
    try {
      const updated = await api<Message>('/messages/' + id + '/reactions', { emoji });
      setMessages((prev) => prev?.map((m) => (m.id === id ? updated : m)));
    } catch {
      toast('Couldn’t save reaction.');
    }
  }
  async function pin(m: Message) {
    try {
      const updated = await api<Message>('/messages/' + m.id + '/pin', {});
      setMessages((prev) => prev?.map((x) => (x.id === m.id ? updated : x)));
      toast(updated.pinned ? 'Pinned' : 'Unpinned');
    } catch (e) {
      toast((e as Error).message);
    }
  }
  async function hide(m: Message) {
    try {
      await api('/messages/' + m.id + '/hide', {});
      setMessages((prev) => prev?.filter((x) => x.id !== m.id));
      toast('Deleted for you');
    } catch (e) {
      toast((e as Error).message);
    }
  }
  async function remove(m: Message) {
    setConfirm(undefined);
    try {
      const updated = await api<Message>('/messages/' + m.id, undefined, undefined, 'DELETE');
      setMessages((prev) => prev?.map((x) => (x.id === m.id ? updated : x)));
      toast('Message deleted');
    } catch (e) {
      toast((e as Error).message);
    }
  }
  async function showSeen(m: Message) {
    setSeenBy({ m });
    try {
      const r = await api<{ seen: { user: Person; readUpTo?: string }[]; notSeen: { user: Person }[] }>(
        '/messages/' + m.id + '/seen',
      );
      setSeenBy({ m, ...r });
    } catch (e) {
      setSeenBy(undefined);
      toast((e as Error).message);
    }
  }
  function copy(t: string, what = 'Copied') {
    navigator.clipboard.writeText(t).then(
      () => toast(what),
      () => toast('Couldn’t copy.'),
    );
  }

  async function record() {
    if (!navigator.mediaDevices?.getUserMedia || !window.MediaRecorder)
      return setError('Voice messages aren’t supported here.');
    try {
      const stream = await navigator.mediaDevices.getUserMedia({ audio: true });
      const type = ['audio/webm;codecs=opus', 'audio/ogg;codecs=opus', 'audio/mp4'].find((t) =>
        MediaRecorder.isTypeSupported(t),
      );
      const r = new MediaRecorder(stream, type ? { mimeType: type } : undefined);
      const state = { r, chunks: [] as Blob[], start: Date.now(), stream, cancel: false };
      r.ondataavailable = (e) => {
        if (e.data.size) state.chunks.push(e.data);
      };
      r.onstop = () => {
        stream.getTracks().forEach((t) => t.stop());
        setRecording(undefined);
        const secs = Math.round((Date.now() - state.start) / 1000);
        if (state.cancel || secs < 1 || !state.chunks.length) return;
        const mime = (r.mimeType || type || 'audio/webm').split(';')[0];
        const ext = mime === 'audio/mp4' ? 'm4a' : mime.split('/')[1];
        const f = new File(state.chunks, 'voice.' + ext, { type: mime });
        enqueue({ text: '', attachment: { file: f, kind: 'VOICE', preview: URL.createObjectURL(f), seconds: secs }, reply });
        setReply(undefined);
      };
      r.start(250);
      recorder.current = state;
      setRecording(Date.now());
    } catch {
      setError(
        desktop
          ? 'Jhamgat can’t use the microphone. Allow it in your computer’s privacy settings, then try again.'
          : 'Allow microphone access to record voice messages.',
      );
    }
  }
  function stopRecording(cancel: boolean) {
    const s = recorder.current;
    if (!s) return;
    s.cancel = cancel;
    recorder.current = undefined;
    s.r.stop();
  }

  const lastOwnText = () =>
    [...(messages || [])]
      .reverse()
      .find((m) => m.mine && m.kind === 'TEXT' && !m.gif && !m.sticker && !m.deleted && m.body);

  const layer = !!(menu || confirm || seenBy || zoom);
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if ((e.metaKey || e.ctrlKey) && !e.shiftKey && e.key.toLowerCase() === 'f') {
        e.preventDefault();
        setSearch((s) => s ?? '');
        requestAnimationFrame(() => findInput.current?.select());
        return;
      }
      if (e.key !== 'Escape' || layer) return;
      if (recording != null) stopRecording(true);
      else if (panel) setPanel(undefined);
      else if (reacting != null) setReacting(undefined);
      else if (mention) setMention(undefined);
      else if (search != null) setSearch(undefined);
      else if (editing) cancelEdit();
      else if (reply) setReply(undefined);
      else if (info) setInfo(false);
    };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  });

  function itemsFor(m: Message): MenuItem[] {
    const hidden = m.deleted || m.blockedSender;
    const link = firstLink(m.body);
    const selection = window.getSelection()?.toString();
    const editable = m.mine && m.kind === 'TEXT' && !m.gif && !m.sticker && !m.poll && !hidden && !official;
    const items: MenuItem[] = [];
    if (!official && !hidden) items.push({ label: 'Reply', icon: <Reply />, onClick: () => (setReply(m), focusInput()) });
    if (selection) items.push({ label: 'Copy selection', icon: <Copy />, onClick: () => copy(selection) });
    else if (m.body && !m.gif && !m.sticker && !hidden && m.kind !== 'VOICE')
      items.push({ label: 'Copy text', icon: <Copy />, onClick: () => copy(m.body!) });
    if (link) items.push({ label: 'Open link', icon: <ExternalLink />, onClick: () => window.open(link, '_blank', 'noopener') });
    if (m.imageFileId && m.kind === 'IMAGE' && !hidden)
      items.push({
        label: 'Save photo',
        icon: <Download />,
        onClick: () => {
          const a = document.createElement('a');
          a.href = file(m.imageFileId!);
          a.download = 'jhamgat-photo-' + m.imageFileId + '.jpg';
          a.click();
        },
      });
    if (editable) items.push({ label: 'Edit', icon: <Pencil />, onClick: () => startEdit(m), hint: m.id === lastOwnText()?.id ? '↑' : undefined });
    if (!official && !hidden)
      items.push({ label: m.pinned ? 'Unpin' : 'Pin', icon: m.pinned ? <PinOff /> : <Pin />, onClick: () => pin(m) });
    if (m.body && !m.gif && !hidden && m.kind === 'TEXT')
      items.push({ label: 'Turn into reminder', icon: <BellPlus />, onClick: () => plan(m.body!) });
    if (m.mine && !chat.peer && !hidden) items.push({ label: 'Message info', icon: <Info />, onClick: () => showSeen(m) });
    items.push('divider');
    items.push({ label: 'Delete for me', icon: <EyeOff />, onClick: () => hide(m), danger: true });
    if (m.mine && !m.deleted) items.push({ label: 'Delete for everyone', icon: <Trash2 />, onClick: () => setConfirm(m), danger: true });
    return items;
  }

  const term = search?.trim().toLowerCase() || '';
  const visible = messages?.filter((m) => !term || m.body?.toLowerCase().includes(term));
  const shownPending = pending.filter((p) => !messages?.some((m) => m.clientId === p.key));
  const photos = (messages || []).filter((m) => m.kind === 'IMAGE' && m.imageFileId && !m.deleted && !m.blockedSender);
  const photoList = photos.map((m) => file(m.imageFileId!));
  const pinnedList = (messages || []).filter((m) => m.pinned && !m.deleted);
  const presence = chat.peer ? events?.presence?.[chat.peer.id] || chat.peerPresence : null;
  const liveRoom = calls.rooms.find((r) => r.groupId === chat.id && r.participants.length > 0);
  const typingNames = events?.typing?.map((t) => t.name.split(' ')[0]).join(', ');
  const caption: ReactNode = typingNames ? (
    <>
      <span className="dots">
        <i />
        <i />
        <i />
      </span>
      {chat.peer ? 'typing' : typingNames + ' typing'}
    </>
  ) : official ? (
    'Official announcements'
  ) : channel ? (
    channel.topic || channel.space
  ) : chat.peer ? (
    presence?.online ? (
      'Online'
    ) : presence?.lastSeenAt ? (
      'Last seen ' + day(presence.lastSeenAt).toLowerCase() + ' at ' + clock(presence.lastSeenAt)
    ) : (
      'Direct chat'
    )
  ) : (
    members.length ? members.map((r) => (r.isMe ? 'You' : r.user.name.split(' ')[0])).join(', ') : chat.memberCount + ' members'
  );
  const canSend = !!(text.trim() || attachments.length || gif);

  function bubbleBody(m: Message, hidden: boolean) {
    if (hidden) return <i className="gone">{m.deleted ? 'This message was deleted' : 'Message hidden'}</i>;
    return (
      <>
        {m.replyTo && (
          <button className="quote" onClick={() => jump(m.replyTo!.id)}>
            <b>{m.replyTo.sender}</b>
            <span>{m.replyTo.snippet}</span>
          </button>
        )}
        <Media m={m} zoom={setZoom} />
        {m.poll ? (
          <PollCard poll={m.poll} canManage={members.some((x) => x.isMe && (x.role === 'OWNER' || x.role === 'ADMIN'))} />
        ) : m.expense ? (
          <button className="card bill-card" onClick={() => m.expense?.id && setBills({ at: 'bill', id: m.expense.id })}>
            <Wallet />
            <span>
              <strong>{m.expense.title}</strong>
              {amount(m.expense.total, chat.currency)} · Paid by {m.expense.payer?.name}
              <u>View bill</u>
            </span>
          </button>
        ) : m.plan ? (
          <div className="card">
            <Clock3 />
            <span>
              <strong>{m.plan.title}</strong>
              {new Date(m.plan.startAt).toLocaleString([], {
                weekday: 'short',
                day: 'numeric',
                month: 'short',
                hour: 'numeric',
                minute: '2-digit',
              })}
              <br />
              {m.plan.location ? m.plan.location + ' · ' : ''}
              {m.plan.goingCount} going
            </span>
          </div>
        ) : m.gif || m.sticker || m.kind === 'VOICE' || !m.body ? null : term ? (
          <span className="rich">
            <Highlight text={m.body} term={term} />
          </span>
        ) : emojiOnly(m.body) ? (
          <span className="jumbo">{m.body}</span>
        ) : (
          <Rich text={m.body} mentions={m.mentions?.map((x) => x.name)} />
        )}
        {!m.poll && !m.gif && !m.sticker && m.kind === 'TEXT' && firstLink(m.body) && <LinkCard url={firstLink(m.body)!} />}
      </>
    );
  }

  return (
    <main className={'conversation' + (solo ? ' solo' : '')}>
      <section
        className="thread"
        onDragEnter={(e) => {
          if (!official && e.dataTransfer.types.includes('Files')) {
            e.preventDefault();
            setDragging(true);
          }
        }}
        onDragOver={(e) => {
          if (!official && e.dataTransfer.types.includes('Files')) e.preventDefault();
        }}
        onDragLeave={(e) => {
          if (!e.currentTarget.contains(e.relatedTarget as Node)) setDragging(false);
        }}
        onDrop={(e) => {
          e.preventDefault();
          setDragging(false);
          if (!official) attach([...e.dataTransfer.files]);
        }}
      >
        <header className="top">
          {!solo && (
            <button className="back" aria-label="All chats" onClick={back}>
              <ArrowLeft />
            </button>
          )}
          <button className="identity" onClick={() => setInfo(!info)}>
            <Avatar chat={chat} size={42} />
            <span>
              <b>{chat.name}</b>
              <small className={typingNames || presence?.online ? 'positive' : ''}>{caption}</small>
              {chat.peer && !typingNames && <StatusLine status={peerStatus} className="header-status" />}
            </span>
          </button>
          {!official && !channel && !solo && chat.myStatus === 'ACTIVE' && (
            <>
              <button
                aria-label={chat.peer ? 'Voice call' : 'Start a group call'}
                title={chat.peer ? 'Voice call' : 'Group call'}
                onClick={() => (chat.peer ? startDirect(chat.id, chat.peer.name, false) : joinRoom(chat.id, chat.name, false))}
              >
                <Phone />
              </button>
              <button
                aria-label={chat.peer ? 'Video call' : 'Start a group video call'}
                title={chat.peer ? 'Video call' : 'Group video call'}
                onClick={() => (chat.peer ? startDirect(chat.id, chat.peer.name, true) : joinRoom(chat.id, chat.name, true))}
              >
                <Video />
              </button>
            </>
          )}
          {!official && !channel && chat.myStatus === 'ACTIVE' && (
            <button aria-label="Bills" title="Bills: add, split and pay" className={'bills-btn' + (chat.owe ? ' due' : '')} onClick={() => setBills({ at: 'list' })}>
              <Receipt />
              {!!chat.owe && <i>{amount(chat.owe, chat.currency)}</i>}
            </button>
          )}
          <button
            aria-label="Find in conversation"
            title={`Find in conversation (${mod}F)`}
            className={search != null ? 'active' : ''}
            onClick={() => setSearch(search == null ? '' : undefined)}
          >
            <Search />
          </button>
          {!solo && (
            <button
              aria-label="Open in new window"
              title="Open in new window"
              onClick={() =>
                window.open('/chats?chat=' + chat.id, 'jhamgat-chat-' + chat.id, 'width=460,height=720')
              }
            >
              <PictureInPicture2 />
            </button>
          )}
          <button
            aria-label="Conversation details"
            title="Details"
            className={info ? 'active' : ''}
            onClick={() => setInfo(!info)}
          >
            <Info />
          </button>
        </header>
        {liveRoom && !channel && (
          <div className="call-banner">
            <span className="live-dot" />
            <span>
              <b>Call in progress</b>
              <small>{liveRoom.participants.map((p) => p.user.name.split(' ')[0]).join(', ')}</small>
            </span>
            {(
              <button className="pill" onClick={() => joinRoom(chat.id, chat.name)}>
                <Phone /> Join
              </button>
            )}
          </div>
        )}
        {!!pinnedList.length && search == null && (
          <button className="pinbar" onClick={() => jump(pinnedList.at(-1)!.id)}>
            <Pin />
            <span>
              <b>Pinned{pinnedList.length > 1 ? ` · ${pinnedList.length}` : ''}</b>
              <span>{preview(pinnedList.at(-1)!)}</span>
            </span>
          </button>
        )}
        {search != null && (
          <label className="search find">
            <Search />
            <input
              ref={findInput}
              autoFocus
              placeholder="Find in loaded messages"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
            {term && <small>{visible?.length || 0} found</small>}
            <button onClick={() => setSearch(undefined)} aria-label="End search">
              <X />
            </button>
          </label>
        )}
        <div
          className="history"
          ref={area}
          onScroll={(e) => {
            const el = e.currentTarget;
            setAway(el.scrollHeight - el.clientHeight - el.scrollTop > 90);
            if (el.scrollTop < 200 && older && !loadingOlder && !term) loadOlder();
          }}
        >
          {messages && !term && (
            <div className="history-start">
              {loadingOlder ? (
                <span className="spinner" />
              ) : older ? (
                <button onClick={loadOlder}>Load earlier messages</button>
              ) : (
                <span>
                  <Avatar chat={chat} size={56} />
                  <b>{chat.name}</b>
                  {official
                    ? 'Updates and announcements from the Jhamgat team.'
                    : chat.peer
                      ? 'This is the beginning of your chat.'
                      : 'This is the beginning of the group.'}
                </span>
              )}
            </div>
          )}
          {!messages && !error && (
            <div className="skeleton" aria-label="Loading messages">
              {[62, 40, 70, 35, 55].map((w, i) => (
                <i key={i} className={i % 2 ? 'mine' : ''} style={{ width: w + '%' }} />
              ))}
            </div>
          )}
          {messages && !visible?.length && term && <p>No messages match “{search}”.</p>}
          {visible?.map((m, i) => {
            const prev = visible[i - 1],
              next = visible[i + 1],
              date = day(m.createdAt),
              split = !prev || day(prev.createdAt) !== date;
            const joined = !split && sameMinuteGroup(prev, m),
              tail = !sameMinuteGroup(m, next);
            const group = !chat.peer && !m.mine,
              showName = group && !joined;
            const hidden = !!(m.deleted || m.blockedSender);
            const big = !hidden && !m.replyTo && (emojiOnly(m.body) || !!findSticker(m.sticker)) && !m.gif;
            return (
              <Fragment key={m.id}>
                {split && <div className="date">{date}</div>}
                {m.id === firstUnread.current && !term && (
                  <div className="unread-line">
                    <span>New messages</span>
                  </div>
                )}
                {m.kind === 'SYSTEM' ? (
                  <div className="system">{m.body}</div>
                ) : (
                  <article
                    id={'msg-' + m.id}
                    className={
                      (m.mine ? 'mine ' : '') +
                      (joined ? 'joined ' : 'start ') +
                      (tail ? 'tail ' : '') +
                      (big ? 'big ' : '') +
                      (m.mentionsMe ? 'mentioned ' : '') +
                      (flash === m.id ? 'flash ' : '')
                    }
                    onContextMenu={(e) => {
                      e.preventDefault();
                      setMenu({ x: e.clientX, y: e.clientY, m });
                    }}
                    onDoubleClick={(e) => {
                      if (!hidden && !official && !(e.target as HTMLElement).closest('button,a,video,audio') && !window.getSelection()?.toString())
                        react(m.id, quickReactions()[0]);
                    }}
                  >
                    {group && <div className="author">{tail && <Avatar person={m.sender} size={30} />}</div>}
                    <div className="bubble">
                      {showName && <strong>{m.sender?.name}</strong>}
                      {bubbleBody(m, hidden)}
                      <time title={new Date(m.createdAt).toLocaleString()}>
                        {m.pinned && <Pin className="pin" />}
                        {m.edited && !hidden && 'Edited · '}
                        {clock(m.createdAt)}{' '}
                        {m.mine &&
                          !hidden &&
                          (m.deliveredCount || m.seenCount ? (
                            <CheckCheck
                              className={m.recipientCount && m.seenCount === m.recipientCount ? 'seen' : ''}
                            />
                          ) : (
                            <Check />
                          ))}
                      </time>
                      {!!m.reactions?.length && (
                        <div className="reactions">
                          {m.reactions.map((r) => (
                            <button
                              key={r.emoji}
                              className={r.mine ? 'active' : ''}
                              title={r.mine ? 'You reacted. Click to remove.' : 'React'}
                              disabled={official}
                              onClick={() => react(m.id, r.emoji)}
                            >
                              {r.emoji} {r.count > 1 && r.count}
                            </button>
                          ))}
                        </div>
                      )}
                    </div>
                    {!hidden && (
                      <div className="actions">
                        {!official && (
                          <>
                            <button
                              aria-label="React"
                              title="React"
                              onClick={(e) => {
                                e.stopPropagation();
                                setReacting(reacting === m.id ? undefined : m.id);
                              }}
                            >
                              <Smile />
                            </button>
                            <button
                              aria-label="Reply"
                              title="Reply"
                              onClick={() => {
                                setReply(m);
                                focusInput();
                              }}
                            >
                              <Reply />
                            </button>
                          </>
                        )}
                        <button
                          aria-label="More"
                          title="More"
                          onClick={(e) => {
                            const r = e.currentTarget.getBoundingClientRect();
                            setMenu({ x: r.left, y: r.bottom + 4, m });
                          }}
                        >
                          <MoreHorizontal />
                        </button>
                        {reacting === m.id && (
                          <div className="quick" onClick={(e) => e.stopPropagation()}>
                            {quickReactions().map((e) => (
                              <button key={e} onClick={() => react(m.id, e)}>
                                {e}
                              </button>
                            ))}
                            <button
                              aria-label="More emoji"
                              onClick={() => {
                                setPanel('emoji');
                              }}
                            >
                              <Plus />
                            </button>
                          </div>
                        )}
                      </div>
                    )}
                  </article>
                )}
              </Fragment>
            );
          })}
          {!term &&
            shownPending.map((p) => (
              <article key={p.key} className="mine start tail pending">
                <div className="bubble">
                  {p.reply && (
                    <span className="quote">
                      <b>You replied to {p.reply.mine ? 'yourself' : p.reply.sender?.name.split(' ')[0]}</b>
                      <span>{preview(p.reply)}</span>
                    </span>
                  )}
                  {p.attachment?.kind === 'IMAGE' && <img className="local" src={p.attachment.preview} alt="Sending photo" />}
                  {p.attachment?.kind === 'VIDEO' && <video className="local" src={p.attachment.preview} muted />}
                  {p.attachment?.kind === 'VOICE' && <Voice src={p.attachment.preview} length={p.attachment.seconds} />}
                  {p.gif && (
                    <img
                      className="gif"
                      alt="GIF"
                      src={p.gif.startsWith('noto/') ? '/animation/' + p.gif.slice(5) : p.gif}
                    />
                  )}
                  {p.sticker && findSticker(p.sticker) && <StickerCard s={findSticker(p.sticker)!} />}
                  {p.text && <Rich text={p.text} />}
                  <time>
                    {p.failed ? (
                      <span className="failed">
                        <AlertCircle /> Not sent
                      </span>
                    ) : (
                      <>
                        {p.attachment && !p.fileId ? 'Uploading… ' : ''}
                        <Clock3 />
                      </>
                    )}
                  </time>
                  {p.failed && (
                    <div className="retry">
                      <small>{p.failed}</small>
                      <button onClick={() => retry(p.key)}>
                        <RotateCw /> Retry
                      </button>
                      <button onClick={() => setOut(p.key)}>
                        <Trash2 /> Remove
                      </button>
                    </div>
                  )}
                </div>
              </article>
            ))}
          {events?.typing?.length ? (
            <div className="typing-bubble" aria-label="Someone is typing">
              <i />
              <i />
              <i />
            </div>
          ) : null}
        </div>
        {away && !term && (
          <button className="down" onClick={bottom} aria-label="Latest messages">
            <ArrowDown />
            {!!chat.unreadCount && <em>{chat.unreadCount}</em>}
          </button>
        )}
        {error && (
          <button
            className="notice"
            onClick={() => {
              setError('');
              if (!messages) load().catch(() => setError('Couldn’t load messages.'));
            }}
          >
            <AlertCircle /> {error} <u>{messages ? 'Dismiss' : 'Retry'}</u>
          </button>
        )}
        {panel === 'emoji' && reacting != null && (
          <EmojiPicker
            title="React"
            close={() => {
              setPanel(undefined);
              setReacting(undefined);
            }}
            choose={(e) => {
              react(reacting, e);
              setPanel(undefined);
              setReacting(undefined);
            }}
          />
        )}
        {panel && reacting == null && (
          <MediaDrawer
            tab={panel}
            setTab={setPanel}
            close={() => setPanel(undefined)}
            sendGif={(g) => {
              rememberGif(g);
              enqueue({ text: '', gif: g.gif, reply });
              setReply(undefined);
              setPanel(undefined);
              focusInput();
            }}
            emoji={
              <EmojiPicker
                embedded
                close={() => setPanel(undefined)}
                choose={(e) => {
                  const el = input.current;
                  const at = el?.selectionStart ?? text.length,
                    end = el?.selectionEnd ?? text.length;
                  edit(text.slice(0, at) + e + text.slice(end));
                  requestAnimationFrame(() => {
                    if (el) el.selectionStart = el.selectionEnd = at + e.length;
                  });
                }}
              />
            }
            stickers={STICKERS.map((s) => (
              <button
                key={s.key}
                title={s.en}
                onClick={() => {
                  enqueue({ text: '', sticker: s.key, reply });
                  setReply(undefined);
                  setPanel(undefined);
                  focusInput();
                }}
              >
                <StickerCard s={s} small />
              </button>
            ))}
          />
        )}
        {mention && !!candidates.length && (
          <div className="mentions" role="listbox" aria-label="Mention someone">
            {candidates.map((r, i) => (
              <button
                key={r.user.id}
                role="option"
                aria-selected={i === mention.index % candidates.length}
                className={i === mention.index % candidates.length ? 'on' : ''}
                onMouseDown={(e) => {
                  e.preventDefault();
                  chooseMention(r.user);
                }}
              >
                <Avatar person={r.user} size={26} />
                {r.user.name}
              </button>
            ))}
          </div>
        )}
        {official ? (
          <p className="readonly">Only Jhamgat can post announcements here.</p>
        ) : (
          <footer>
            {editing && (
              <div className="attachment">
                <Pencil />
                <span>
                  <b>Editing message</b>
                  {editing.body}
                </span>
                <button aria-label="Cancel editing" onClick={cancelEdit}>
                  <X />
                </button>
              </div>
            )}
            {reply && (
              <div className="attachment">
                <Reply />
                <span>
                  <b>Replying to {reply.mine ? 'yourself' : reply.sender?.name || chat.name}</b>
                  {preview(reply)}
                </span>
                <button aria-label="Cancel reply" onClick={() => setReply(undefined)}>
                  <X />
                </button>
              </div>
            )}
            {gif && (
              <div className="attachment">
                <img
                  alt="Selected GIF"
                  width={76}
                  src={gif.startsWith('noto/') ? '/animation/' + gif.slice(5) : gif}
                />
                <span>GIF</span>
                <button aria-label="Remove GIF" onClick={() => selectGif('')}>
                  <X />
                </button>
              </div>
            )}
            {!!attachments.length && (
              <div className="tray">
                {attachments.map((a, i) => (
                  <span key={a.preview} className="thumb">
                    {a.kind === 'VIDEO' ? <video src={a.preview} muted /> : <img src={a.preview} alt={a.file.name} />}
                    {a.kind === 'VIDEO' && <small>{a.seconds != null ? seconds(a.seconds) : 'Video'}</small>}
                    <button
                      aria-label={'Remove ' + a.file.name}
                      onClick={() => setAttachments((list) => list.filter((_, j) => j !== i))}
                    >
                      <X />
                    </button>
                  </span>
                ))}
                {attachments.length < 10 && (
                  <button className="thumb add" aria-label="Add more" onClick={() => upload.current?.click()}>
                    <Plus />
                  </button>
                )}
              </div>
            )}
            {recording != null ? (
              <div className="composer recording">
                <button aria-label="Cancel recording" title="Cancel" onClick={() => stopRecording(true)}>
                  <Trash2 />
                </button>
                <span className="rec-dot" />
                <b>{seconds((Date.now() - recording) / 1000)}</b>
                <span className="rec-wave">
                  {Array.from({ length: 24 }, (_, i) => (
                    <i key={i} style={{ animationDelay: i * 60 + 'ms' }} />
                  ))}
                </span>
                <button className="send" aria-label="Send voice message" onClick={() => stopRecording(false)}>
                  <Send />
                </button>
              </div>
            ) : (
              <div className="composer">
                <input
                  hidden
                  ref={upload}
                  type="file"
                  multiple
                  accept={[...IMAGES, ...VIDEOS].join(',')}
                  onChange={(e) => {
                    const f = [...(e.target.files || [])];
                    e.target.value = '';
                    attach(f);
                  }}
                />
                <button
                  aria-label="Attach photos or videos"
                  title="Photos and videos"
                  disabled={!!gif || !!editing}
                  onClick={() => upload.current?.click()}
                >
                  <Paperclip />
                </button>
                <button
                  aria-label="Send a screenshot"
                  title="Screenshot: capture a screen or window and send it"
                  disabled={!!gif || !!editing}
                  onClick={captureScreen}
                >
                  <ScreenShare />
                </button>
                {!channel && (
                  <button aria-label="Add a bill" title="Add a bill and split it" disabled={!!editing} onClick={() => setBills({ at: 'add' })}>
                    <Receipt />
                  </button>
                )}
                <button aria-label="New poll" title="Poll: ask the chat and vote" disabled={!!editing} onClick={() => setNewPoll(true)}>
                  <ChartBar />
                </button>
                <textarea
                  ref={input}
                  rows={1}
                  disabled={!!gif || saving}
                  placeholder={
                    gif
                      ? 'Press Enter to send the GIF'
                      : editing
                        ? 'Edit message'
                        : attachments.length
                          ? 'Add a caption'
                          : 'Message ' + (chat.peer ? chat.name.split(' ')[0] : chat.name)
                  }
                  maxLength={2000}
                  value={text}
                  onChange={(e) => edit(e.target.value, e.target.selectionStart)}
                  onPaste={(e) => {
                    const files = [...e.clipboardData.files];
                    if (files.length) {
                      e.preventDefault();
                      attach(files);
                    }
                  }}
                  onKeyDown={(e) => {
                    if (mention && candidates.length) {
                      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
                        e.preventDefault();
                        const n = candidates.length;
                        setMention({ ...mention, index: (mention.index + (e.key === 'ArrowDown' ? 1 : n - 1)) % n });
                        return;
                      }
                      if (e.key === 'Enter' || e.key === 'Tab') {
                        e.preventDefault();
                        chooseMention(candidates[mention.index % candidates.length].user);
                        return;
                      }
                    }
                    if (e.key === 'ArrowUp' && !text && !editing) {
                      const m = lastOwnText();
                      if (m) {
                        e.preventDefault();
                        startEdit(m);
                      }
                    }
                    if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) {
                      e.preventDefault();
                      send();
                    }
                  }}
                />
                <button
                  aria-label="Emoji"
                  title="Emoji"
                  data-drawer-key
                  className={panel === 'emoji' && reacting == null ? 'active' : ''}
                  disabled={!!gif}
                  onClick={() => {
                    setReacting(undefined);
                    setPanel(panel === 'emoji' ? undefined : 'emoji');
                  }}
                >
                  <Smile />
                </button>
                {!editing && (
                  <>
                    <button
                      aria-label="Stickers"
                      title="Stickers"
                      data-drawer-key
                      className={panel === 'stickers' ? 'active' : ''}
                      disabled={!!attachments.length || !!gif}
                      onClick={() => setPanel(panel === 'stickers' ? undefined : 'stickers')}
                    >
                      <StickerIcon />
                    </button>
                    <button
                      data-drawer-key
                      className={'gif-key' + (panel === 'gifs' ? ' active' : '')}
                      aria-label="GIFs"
                      title="GIFs"
                      disabled={!!attachments.length}
                      onClick={() => setPanel(panel === 'gifs' ? undefined : 'gifs')}
                    >
                      GIF
                    </button>
                  </>
                )}
                {canSend || editing ? (
                  <button
                    className="send"
                    aria-label={editing ? 'Save edit' : 'Send'}
                    title={editing ? 'Save (Enter)' : 'Send (Enter)'}
                    disabled={!messages || saving || (!!editing && !text.trim())}
                    onClick={send}
                  >
                    {editing ? <Check /> : <ArrowUp />}
                  </button>
                ) : (
                  <button className="send mic" aria-label="Record voice message" title="Record voice message" onClick={record}>
                    <Mic />
                  </button>
                )}
              </div>
            )}
          </footer>
        )}
        {dragging && (
          <div className="dropzone">
            <span>
              <Paperclip />
              Drop photos or videos to send to {chat.name}
            </span>
          </div>
        )}
      </section>
      {newPoll && <NewPoll groupId={chat.id} close={() => setNewPoll(false)} />}
      {bills && (
        <Bills
          groupId={chat.id}
          name={chat.name}
          currency={chat.currency}
          members={members}
          start={bills}
          close={() => {
            setBills(undefined);
            refresh?.();
          }}
        />
      )}
      {info && (
        <Details
          open={open}
          chat={chat}
          close={() => setInfo(false)}
          media={(messages || []).filter(
            (m) => (m.kind === 'IMAGE' || m.kind === 'VIDEO') && m.imageFileId && !m.deleted && !m.blockedSender,
          )}
          members={members}
          pinned={pinnedList}
          jump={jump}
          zoom={setZoom}
          refresh={refresh}
        />
      )}
      {zoom && (
        <Lightbox
          list={photoList.includes(zoom) ? photoList : [zoom]}
          index={Math.max(0, photoList.indexOf(zoom))}
          go={(i) => setZoom(photoList[i])}
          close={() => setZoom('')}
        />
      )}
      {menu && (
        <Menu
          x={menu.x}
          y={menu.y}
          close={() => setMenu(undefined)}
          header={
            !official && !menu.m.deleted && !menu.m.blockedSender ? (
              <div className="menu-reactions">
                {quickReactions().map((e) => (
                  <button
                    key={e}
                    onClick={() => {
                      react(menu.m.id, e);
                      setMenu(undefined);
                    }}
                  >
                    {e}
                  </button>
                ))}
                <button
                  aria-label="More emoji"
                  onClick={() => {
                    setReacting(menu.m.id);
                    setPanel('emoji');
                    setMenu(undefined);
                  }}
                >
                  <Plus />
                </button>
              </div>
            ) : undefined
          }
          items={itemsFor(menu.m)}
        />
      )}
      {confirm && (
        <Panel title="Delete for everyone?" close={() => setConfirm(undefined)}>
          <p>
            “{preview(confirm).slice(0, 80)}” will be removed for everyone in this chat. This can’t be undone.
          </p>
          <div className="buttons">
            <button onClick={() => setConfirm(undefined)}>Cancel</button>
            <button className="danger-button" autoFocus onClick={() => remove(confirm)}>
              Delete
            </button>
          </div>
        </Panel>
      )}
      {seenBy && (
        <Panel title="Message info" close={() => setSeenBy(undefined)}>
          <blockquote className="info-quote">{preview(seenBy.m)}</blockquote>
          {!seenBy.seen ? (
            <p>Loading…</p>
          ) : (
            <>
              <h3>
                <CheckCheck className="seen" /> Read by {seenBy.seen.length}
              </h3>
              {seenBy.seen.map((r) => (
                <div className="person" key={r.user.id}>
                  <Avatar person={r.user} size={30} />
                  <span>{r.user.name}</span>
                  {r.readUpTo && <small className="push">{day(r.readUpTo)} {clock(r.readUpTo)}</small>}
                </div>
              ))}
              {!!seenBy.notSeen?.length && (
                <>
                  <h3>
                    <Check /> Not read yet · {seenBy.notSeen.length}
                  </h3>
                  {seenBy.notSeen.map((r) => (
                    <div className="person" key={r.user.id}>
                      <Avatar person={r.user} size={30} />
                      <span>{r.user.name}</span>
                    </div>
                  ))}
                </>
              )}
            </>
          )}
        </Panel>
      )}
    </main>
  );
}
