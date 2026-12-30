import { Updates } from './update';
import { Status, StatusEditor, StatusLine } from './status';
import { Preferences, GroupForm, Panel } from './panels';
import { Community } from './community';
import { Spaces } from './spaces';
import { CallLayer } from './call';
import { desktop } from './format';
import { Planner } from './planner';
import { Fragment, ReactNode, useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import {
  Volume2,
  ArrowDownLeft,
  ArrowUpRight,
  ChevronRight,
  Compass,
  Sparkles,
  Newspaper,
  Boxes,
  LogOut,
  MessagesSquare,
  Moon,
  Search,
  SquarePen,
  Sun,
  UsersRound,
  VolumeOff,
  Wallet,
  X,
  ShieldCheck,
  ArrowLeft,
  BadgeCheck,
  Archive,
  ArchiveRestore,
  Bell,
  BellOff,
  CheckCheck,
  Keyboard,
  Monitor,
  PictureInPicture2,
  Pin,
  PinOff,
  Settings,
  SmilePlus,
  WifiOff,
} from 'lucide-react';
import { Menu, Toasts, toast } from './menu';
import { amount, api, Chat, clock, day, Person } from './api';
import { observeList, play } from './sound';
import { Assistant, Explore } from './extras';
import { Avatar, Thread, mod } from './thread';

const logo = document.querySelector<HTMLLinkElement>('link[rel=icon]')!.href;

const isArchived = (c: Chat) => !!(c.archived || c.archivedByMe);
const active = (c: Chat) => c.myStatus === 'ACTIVE' && !c.restricted && !c.archived;
const filters = ['All', 'Unread', 'Groups', 'Direct'];

function Welcome({ compose }: { compose: () => void }) {
  return (
    <main className="welcome">
      <svg className="scene" viewBox="0 0 360 190" aria-hidden="true">
        <defs>
          <linearGradient id="sky" x2="0" y2="1">
            <stop stopColor="#8fdbc8" />
            <stop offset="1" stopColor="#e0f2e9" />
          </linearGradient>
        </defs>
        <circle cx="178" cy="113" r="103" fill="url(#sky)" opacity=".5" />
        <circle cx="222" cy="75" r="30" fill="#f7c576" />
        <path fill="#83c6b7" d="M17 161l65-52 23 14 58-69 48 52 20-12 28 29 25-8 59 46z" />
        <path fill="#fff" d="M119 106l44-52 39 43-28-16 1 14-18-19-12 18-2-8z" />
        <path fill="#3b9f8d" d="M12 163l84-33 40 8 47-26 44 23 43-9 72 37z" />
        <path fill="#167669" d="M30 165q54-29 134-13t150-6l32 19z" />
        <path
          d="M68 115C34 80 114 27 120 61S70 68 108 49Q134 34 175 39"
          fill="none"
          stroke="#117867"
          strokeWidth="2"
          strokeDasharray="4 5"
        />
        <path d="M153 33L224 9l-29 49-15-16-10 9-1-12z" fill="#087460" />
        <path d="M169 39l55-30-44 33-10 9 4-11z" fill="#9ce8cd" />
        <path d="M25 166h310" stroke="#126558" strokeWidth="3" strokeLinecap="round" />
      </svg>
      <h1>Your conversations</h1>
      <p>Select a chat or start a new conversation.</p>
      <button className="primary" onClick={compose}>
        <SquarePen />
        New chat
      </button>
      <small className="linked">
        <ShieldCheck />
        Linked to your phone
      </small>
    </main>
  );
}

/** Jhamgat Desktop on Windows: no system title bar, so this slim bar is what you drag the window by. */
const winFrame = desktop && /Windows/.test(navigator.userAgent);
function TitleBar() {
  return (
    <div className="titlebar">
      <img src={logo} alt="" />
      Jhamgat
    </div>
  );
}

function Money({ chats, open }: { chats: Chat[]; open: (id: number) => void }) {
  const currencies = Array.from(new Set(chats.map((c) => c.currency || 'NPR')));
  const [currency, setCurrency] = useState(currencies[0] || 'NPR');
  const rows = chats.filter((c) => (c.currency || 'NPR') === currency && (c.owed || c.owe));
  const total = (key: 'owe' | 'owed') => rows.reduce((t, c) => t + (c[key] || 0), 0);
  return (
    <main className="money">
      <div className="wrap">
        <header>
          <h1>Shared balances</h1>
        </header>
        <p>Outstanding amounts in active chats, including pending payments.</p>
        {currencies.length > 1 && (
          <select aria-label="Currency" value={currency} onChange={(e) => setCurrency(e.target.value)}>
            {currencies.map((c) => (
              <option key={c}>{c}</option>
            ))}
          </select>
        )}
        <div className="totals">
          {(['owed', 'owe'] as const).map((k) => (
            <section key={k}>
              {k === 'owed' ? <ArrowDownLeft /> : <ArrowUpRight />}
              {k === 'owed' ? 'Owed to you' : 'You owe'}
              <strong>{amount(total(k), currency)}</strong>
            </section>
          ))}
        </div>
        <h2>By conversation</h2>
        {!rows.length && <p>No outstanding balances.</p>}
        {rows.map((c) => (
          <button className="contact" key={c.id} onClick={() => open(c.id)}>
            <Avatar chat={c} />
            <b>{c.name}</b>
            <span className="push">
              {!!c.owed && <span className="positive">You get {amount(c.owed, currency)}</span>}
              {!!c.owe && <span>You owe {amount(c.owe, currency)}</span>}
            </span>
            <ChevronRight />
          </button>
        ))}
      </div>
    </main>
  );
}

type View = 'Chats' | 'New chat' | 'Money' | 'Explore' | 'AI' | 'Community' | 'Archived' | 'Spaces';
type Theme = 'system' | 'light' | 'dark';
const PINS = 'jw-pins';
const readPins = (): number[] => {
  try {
    return JSON.parse(localStorage.getItem(PINS) || '[]');
  } catch {
    return [];
  }
};
const soloId = Number(new URLSearchParams(location.search).get('chat')) || undefined;
const systemDark = matchMedia('(prefers-color-scheme: dark)');

function Shortcuts({ close }: { close: () => void }) {
  const rows: [string, string][] = [
    [mod + 'K', 'Jump to a chat or action'],
    [mod + 'N', 'New chat'],
    [mod + 'F', 'Find in conversation'],
    ['Alt+↑ / Alt+↓', 'Previous / next chat'],
    [mod + '1 … 9', 'Open a chat from the list'],
    [mod + 'Shift+U', 'Next unread chat'],
    ['↑', 'Edit your last message (empty message box)'],
    ['Enter / Shift+Enter', 'Send / new line'],
    ['@', 'Mention someone in a group'],
    ['Double-click', 'React with your favourite emoji'],
    ['Right-click', 'Reply, copy, edit, pin, delete'],
    [mod + ',', 'Settings'],
    ['Esc', 'Close or cancel'],
  ];
  return (
    <Panel title="Keyboard shortcuts" close={close}>
      <div className="shortcuts">
        {rows.map(([k, label]) => (
          <div key={k}>
            <span>{label}</span>
            <kbd>{k}</kbd>
          </div>
        ))}
      </div>
    </Panel>
  );
}

type Command = { id: string; label: string; hint?: string; icon: ReactNode; run: () => void; chat?: Chat };
function Palette({ chats, commands, close }: { chats: Chat[]; commands: Command[]; close: () => void }) {
  const [q, setQ] = useState(''),
    [index, setIndex] = useState(0);
  const list = useRef<HTMLDivElement>(null);
  const term = q.trim().toLowerCase();
  const score = (name: string) => {
    const n = name.toLowerCase();
    if (!term) return 1;
    if (n.startsWith(term)) return 3;
    if (n.split(/\s+/).some((w) => w.startsWith(term))) return 2;
    if (n.includes(term)) return 1;
    let i = 0;
    for (const ch of n) if (ch === term[i]) i++;
    return i === term.length ? 0.5 : 0;
  };
  const items: Command[] = [
    ...chats
      .map((c) => ({ c, s: score(c.name) }))
      .filter((x) => x.s > 0)
      .sort((a, b) => b.s - a.s || Date.parse(b.c.lastActivityAt) - Date.parse(a.c.lastActivityAt))
      .slice(0, term ? 8 : 6)
      .map(({ c }) => ({
        id: 'c' + c.id,
        label: c.name,
        chat: c,
        icon: <Avatar chat={c} size={28} />,
        hint: c.unreadCount ? c.unreadCount + ' unread' : undefined,
        run: () => window.dispatchEvent(new CustomEvent('open-chat', { detail: c.id })),
      })),
    ...commands.filter((c) => score(c.label) > 0),
  ];
  const current = Math.min(index, Math.max(0, items.length - 1));
  useEffect(() => {
    list.current?.querySelector('.on')?.scrollIntoView({ block: 'nearest' });
  }, [current]);
  return (
    <div className="palette-veil" onMouseDown={close}>
      <div className="palette" role="dialog" aria-label="Go to" onMouseDown={(e) => e.stopPropagation()}>
        <label>
          <Search />
          <input
            autoFocus
            placeholder="Search chats and actions"
            value={q}
            onChange={(e) => {
              setQ(e.target.value);
              setIndex(0);
            }}
            onKeyDown={(e) => {
              if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
                e.preventDefault();
                const n = items.length || 1;
                setIndex((current + (e.key === 'ArrowDown' ? 1 : n - 1)) % n);
              }
              if (e.key === 'Enter' && items[current]) {
                close();
                items[current].run();
              }
              if (e.key === 'Escape') {
                e.stopPropagation();
                close();
              }
            }}
          />
          <kbd>esc</kbd>
        </label>
        <div className="palette-list" ref={list}>
          {!items.length && <p>Nothing found for “{q}”.</p>}
          {items.map((item, i) => (
            <Fragment key={item.id}>
              {(i === 0 || !!items[i - 1].chat !== !!item.chat) && <small>{item.chat ? 'Chats' : 'Actions'}</small>}
              <button
                className={i === current ? 'on' : ''}
                onMouseMove={() => setIndex(i)}
                onClick={() => {
                  close();
                  item.run();
                }}
              >
                {item.icon}
                <span>{item.label}</span>
                {item.hint && <em>{item.hint}</em>}
              </button>
            </Fragment>
          ))}
        </div>
      </div>
    </div>
  );
}

function App() {
  const [all, setAll] = useState<Chat[]>([]),
    [me, setMe] = useState<Person>(),
    [statusOpen, showStatus] = useState(false),
    [loaded, setLoaded] = useState(false);
  const [view, setView] = useState<View>('Chats'),
    [id, setId] = useState<number | undefined>(soloId);
  const [error, setError] = useState(''),
    [people, setPeople] = useState<Person[]>(),
    [opening, setOpening] = useState(false);
  const [query, setQuery] = useState(''),
    [filter, setFilter] = useState('All'),
    [account, setAccount] = useState(false);
  const [theme, setTheme] = useState<Theme>(() => (localStorage.getItem('jw-theme') as Theme) || 'system');
  const [osDark, setOsDark] = useState(systemDark.matches);
  const dark = theme === 'dark' || (theme === 'system' && osDark);
  const [prefs, showPrefs] = useState(false),
    [group, showGroup] = useState(false),
    [task, plan] = useState<string>(),
    [draft, setDraft] = useState(''),
    [palette, showPalette] = useState(false),
    [help, showHelp] = useState(false),
    [chatMenu, setChatMenu] = useState<{ x: number; y: number; c: Chat }>();
  const [pins, setPins] = useState(readPins);
  const [offline, setOffline] = useState(!navigator.onLine);
  const search = useRef<HTMLInputElement>(null);
  const [sound, setSound] = useState(localStorage.getItem('jw-sound') !== 'off');
  const [blocked, setBlocked] = useState(false);
  const version = useRef(0);
  const inflight = useRef(false);
  const failures = useRef(0);
  const refresh = useCallback(async () => {
    const n = ++version.current;
    inflight.current = true;
    try {
      const list = await api<Chat[]>('/groups');
      if (version.current === n) {
        if (!soloId) observeList(list.filter(active)); // a popped-out chat leaves alerts to the main window
        setAll(list.filter((c) => c.myStatus === 'ACTIVE' && !c.restricted));
        setLoaded(true);
        setError('');
        failures.current = 0;
        setOffline(false);
      }
    } catch {
      if (version.current === n) {
        failures.current++;
        if (failures.current >= 2 || !navigator.onLine) setOffline(true);
        else setError('Couldn’t refresh chats.');
      }
    } finally {
      if (version.current === n) inflight.current = false;
    }
  }, []);
  const chats = useMemo(() => all.filter((c) => !isArchived(c)), [all]);
  const archived = useMemo(() => all.filter(isArchived), [all]);
  useEffect(() => {
    const change = (e: MediaQueryListEvent) => setOsDark(e.matches);
    systemDark.addEventListener('change', change);
    const on = () => refresh();
    const off = () => setOffline(true);
    window.addEventListener('online', on);
    window.addEventListener('offline', off);
    return () => {
      systemDark.removeEventListener('change', change);
      window.removeEventListener('online', on);
      window.removeEventListener('offline', off);
    };
  }, [refresh]);
  useEffect(() => {
    document.documentElement.style.colorScheme = dark ? 'dark' : 'light';
    document.documentElement.style.background = dark ? '#101d21' : '#f5f8f8';
    if (winFrame) fetch('/bff/titlebar', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ dark }) }).catch(() => {});
  }, [dark]);
  useEffect(() => {
    refresh();
    api<Person>('/me')
      .then(setMe)
      .catch(() => {});
    const blocked = () => setBlocked(true);
    const restored = (e: PageTransitionEvent) => {
      if (e.persisted) location.replace('/');
    };
    window.addEventListener('pageshow', restored);
    const openChat = (e: Event) => {
      const chatId = (e as CustomEvent<number>).detail;
      setView((v) => (v === 'Archived' && archivedIds.current.has(chatId) ? v : 'Chats'));
      setAccount(false);
      setId(chatId);
    };
    window.addEventListener('open-chat', openChat);
    window.addEventListener('sound-blocked', blocked);
    // From the desktop app's menu bar.
    const settings = () => showPrefs(true),
      shortcuts = () => showHelp(true);
    window.addEventListener('open-settings', settings);
    window.addEventListener('show-shortcuts', shortcuts);
    let pulse = '',
      checking = false,
      lastSync = Date.now();
    const timer = setInterval(async () => {
      if (checking || inflight.current) return;
      checking = true;
      try {
        const p = await api<{ latestAt: string; unreadMessages: number }>('/activity/pulse');
        const next = p.latestAt + '-' + p.unreadMessages;
        if (next !== pulse || Date.now() - lastSync > 45000) {
          pulse = next;
          lastSync = Date.now();
          await refresh();
        }
      } catch {
        await refresh();
      } finally {
        checking = false;
      }
    }, 6000);
    const resume = () => {
      if (!document.hidden) refresh();
    };
    document.addEventListener('visibilitychange', resume);
    return () => {
      clearInterval(timer);
      window.removeEventListener('pageshow', restored);
      window.removeEventListener('open-chat', openChat);
      window.removeEventListener('sound-blocked', blocked);
      window.removeEventListener('open-settings', settings);
      window.removeEventListener('show-shortcuts', shortcuts);
      document.removeEventListener('visibilitychange', resume);
    };
  }, [refresh]);
  const archivedIds = useRef(new Set<number>());
  archivedIds.current = new Set(archived.map((c) => c.id));

  const chat = all.find((c) => c.id === id);
  function navigate(next: View) {
    setView(next);
    setAccount(false);
    setQuery('');
    setFilter('All');
  }
  function open(next: number) {
    navigate(archivedIds.current.has(next) ? 'Archived' : 'Chats');
    setId(next);
  }
  async function compose() {
    navigate('New chat');
    setPeople(undefined);
    requestAnimationFrame(() => search.current?.focus());
    try {
      setPeople(
        (await api<{ user: Person }[]>('/contacts/known'))
          .map((r) => r.user)
          .sort((a, b) => a.name.localeCompare(b.name)),
      );
    } catch {
      setError('Couldn’t load contacts.');
      setPeople([]);
    }
  }
  async function direct(person: Person) {
    const found = all.find((c) => c.peer?.id === person.id);
    if (found) return open(found.id);
    setOpening(true);
    try {
      const result = await api<Chat>('/chats/direct', { userId: person.id });
      await refresh();
      open(result.id);
    } catch {
      setError('Couldn’t open this conversation.');
    } finally {
      setOpening(false);
    }
  }
  async function logout() {
    try {
      const response = await fetch('/bff/logout', { method: 'POST' });
      if (!response.ok) throw Error();
      location.replace('/');
    } catch {
      setError('Couldn’t log out. Please try again.');
      setAccount(false);
    }
  }
  function chooseTheme(t: Theme) {
    localStorage.setItem('jw-theme', t);
    setTheme(t);
  }
  function togglePin(c: Chat) {
    const next = pins.includes(c.id) ? pins.filter((x) => x !== c.id) : [c.id, ...pins];
    localStorage.setItem(PINS, JSON.stringify(next));
    setPins(next);
    toast(next.includes(c.id) ? 'Pinned to the top' : 'Unpinned');
  }
  async function chatAction(c: Chat, action: 'read' | 'mute' | 'unmute' | 'archive' | 'unarchive', hours?: number) {
    try {
      if (action === 'read') {
        const list = await api<{ id: number }[]>('/groups/' + c.id + '/messages');
        const last = list.at(-1);
        if (last) await api('/groups/' + c.id + '/read', { messageId: last.id });
      } else if (action === 'mute' || action === 'unmute')
        await api('/groups/' + c.id + '/mute', { value: action === 'mute', hours });
      else await api('/groups/' + c.id + '/archive-for-me', { value: action === 'archive' });
      await refresh();
      if (action === 'archive') {
        if (id === c.id) setId(undefined);
        toast('Chat archived. Find it under Archived chats.');
      } else if (action === 'unarchive') toast('Chat moved back to Chats');
      if (action === 'read') toast('Marked as read');
      else if (action === 'mute') toast(hours ? `Muted for ${hours >= 24 ? hours / 24 + ' days' : hours + ' hours'}` : 'Muted');
      else if (action === 'unmute') toast('Notifications on');
    } catch (e) {
      toast((e as Error).message);
    }
  }
  function popOut(c: Chat) {
    window.open('/chats?chat=' + c.id, 'jhamgat-chat-' + c.id, 'width=460,height=720');
  }

  const contacts = view === 'New chat';
  const inArchive = view === 'Archived';
  const matches = (name: string) => name.toLowerCase().includes(query.trim().toLowerCase());
  const pool = inArchive ? archived : chats;
  const shown = pool
    .filter(
      (c) =>
        matches(c.name) &&
        (inArchive ||
          filter === 'All' ||
          (filter === 'Unread'
            ? c.unreadCount > 0
            : filter === 'Groups'
              ? c.kind !== 'DIRECT'
              : c.kind === 'DIRECT')),
    )
    .sort((a, b) => {
      const pa = pins.indexOf(a.id),
        pb = pins.indexOf(b.id);
      if (pa >= 0 || pb >= 0) return (pa < 0 ? 999 : pa) - (pb < 0 ? 999 : pb);
      return 0;
    });
  const available = people?.filter((p) => matches(p.name));
  const unread = chats.filter((c) => c.unreadCount && !c.muted).length;
  // The desktop app shows this count on the Dock / taskbar icon.
  useEffect(() => {
    document.title = unread ? `(${unread}) Jhamgat` : 'Jhamgat';
  }, [unread]);

  // Keyboard shortcuts for the whole app.
  const keyState = useRef({ shown, id, chats });
  keyState.current = { shown, id, chats };
  useEffect(() => {
    function keys(e: KeyboardEvent) {
      const cmd = e.metaKey || e.ctrlKey;
      const k = e.key.toLowerCase();
      const { shown, id, chats } = keyState.current;
      if (e.key === 'Escape') setAccount(false);
      if (cmd && k === 'k') {
        e.preventDefault();
        showPalette((p) => !p);
      } else if (cmd && !e.shiftKey && k === 'n') {
        e.preventDefault();
        compose();
      } else if (cmd && k === ',') {
        e.preventDefault();
        showPrefs(true);
      } else if (cmd && (k === '/' || k === '?')) {
        e.preventDefault();
        showHelp(true);
      } else if (cmd && e.shiftKey && k === 'u') {
        e.preventDefault();
        const order = chats.filter((c) => c.unreadCount > 0);
        const next = order.find((c) => c.id !== id) || order[0];
        if (next) open(next.id);
        else toast('You’re all caught up');
      } else if (cmd && !e.shiftKey && /^[1-9]$/.test(e.key)) {
        const c = shown[Number(e.key) - 1];
        if (c) {
          e.preventDefault();
          open(c.id);
        }
      } else if (e.altKey && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) {
        e.preventDefault();
        const i = shown.findIndex((c) => c.id === id);
        const next = shown[e.key === 'ArrowDown' ? i + 1 : i < 0 ? shown.length - 1 : i - 1];
        if (next) open(next.id);
      }
    }
    document.addEventListener('keydown', keys);
    return () => document.removeEventListener('keydown', keys);
  }, []);

  const commands: Command[] = [
    { id: 'new', label: 'New chat', hint: mod + 'N', icon: <SquarePen />, run: compose },
    { id: 'group', label: 'New group', icon: <UsersRound />, run: () => (compose(), showGroup(true)) },
    { id: 'ai', label: 'Ask Jhamgat AI', icon: <Sparkles />, run: () => navigate('AI') },
    { id: 'explore', label: 'Explore places', icon: <Compass />, run: () => navigate('Explore') },
    { id: 'money', label: 'Shared balances', icon: <Wallet />, run: () => navigate('Money') },
    { id: 'community', label: 'Community', icon: <Newspaper />, run: () => navigate('Community') },
    { id: 'spaces', label: 'Spaces: channels and voice rooms', icon: <Boxes />, run: () => navigate('Spaces') },
    ...(archived.length ? [{ id: 'arch', label: 'Archived chats', icon: <Archive />, run: () => navigate('Archived') }] : []),
    {
      id: 'theme',
      label: dark ? 'Switch to light theme' : 'Switch to dark theme',
      icon: dark ? <Sun /> : <Moon />,
      run: () => chooseTheme(dark ? 'light' : 'dark'),
    },
    { id: 'prefs', label: 'Settings', hint: mod + ',', icon: <Settings />, run: () => showPrefs(true) },
    { id: 'keys', label: 'Keyboard shortcuts', hint: mod + '/', icon: <Keyboard />, run: () => showHelp(true) },
  ];

  if (soloId) {
    return (
      <div className={'shell solo-shell ' + (dark ? 'dark ' : '') + (winFrame ? 'winframe' : '')}>
        {winFrame && <TitleBar />}
      {prefs && <Preferences me={me} close={() => showPrefs(false)} />}
        {help && <Shortcuts close={() => showHelp(false)} />}
        {chat ? (
          <Thread solo open={(n) => window.open('/chats?chat=' + n, 'jhamgat-chat-' + n, 'width=460,height=720')} plan={() => {}} key={chat.id} chat={chat} refresh={refresh} back={() => {}} />
        ) : (
          <main className="welcome">
            <p>{loaded ? 'This chat isn’t available.' : 'Loading…'}</p>
          </main>
        )}
        <Toasts />
      </div>
    );
  }

  return (
    <div
      className={
        'shell ' +
        (dark ? 'dark ' : '') +
        (chat && !contacts ? 'selected ' : '') +
        (view === 'Money' ? 'finance ' : '') +
        (winFrame ? 'winframe' : '')
      }
    >
      {winFrame && <TitleBar />}
      <nav>
        <img className="logo" src={logo} alt="Jhamgat" />
        <button
          className={view === 'Chats' || inArchive ? 'on' : ''}
          title="Chats"
          onClick={() => {
            navigate('Chats');
            if (innerWidth <= 740) setId(undefined);
          }}
        >
          <MessagesSquare />
          Chats{!!unread && <i className="count">{unread > 99 ? '99+' : unread}</i>}
        </button>
        <button title="Spaces: channels and voice rooms" className={view === 'Spaces' ? 'on' : ''} onClick={() => navigate('Spaces')}>
          <Boxes />
          Spaces
        </button>
        <button
          title="Jhamgat AI & reminders"
          className={view === 'AI' ? 'on' : ''}
          onClick={() => navigate('AI')}
        >
          <Sparkles />
          Jhamgat AI
        </button>
        <button className={view === 'Explore' ? 'on' : ''} onClick={() => navigate('Explore')}>
          <Compass />
          Explore
        </button>
        <button className={contacts ? 'on' : ''} onClick={compose}>
          <UsersRound />
          People
        </button>
        <button className={view === 'Money' ? 'on' : ''} onClick={() => navigate('Money')}>
          <Wallet />
          Money
        </button>
        <button className={view === 'Community' ? 'on' : ''} onClick={() => navigate('Community')}>
          <Newspaper />
          Community
        </button>
        <div className="spacer" />
        <button
          title={sound ? 'Mute message sounds' : 'Turn message sounds on'}
          aria-label="Message sounds"
          aria-pressed={sound}
          onClick={() => {
            localStorage.setItem('jw-sound', sound ? 'off' : 'on');
            setSound(!sound);
            setBlocked(false);
            if (!sound) play().catch(() => setBlocked(true));
          }}
        >
          {sound ? <Volume2 /> : <VolumeOff />}
        </button>
        <button
          aria-label="Toggle theme"
          title={dark ? 'Light theme' : 'Dark theme'}
          onClick={() => chooseTheme(dark ? 'light' : 'dark')}
        >
          {dark ? <Sun /> : <Moon />}
        </button>
        <button aria-label="Account" title="Account" onClick={() => setAccount(!account)}>
          <Avatar person={me} size={36} />
        </button>
      </nav>
      {offline && (
        <div className="offline" role="status">
          <WifiOff /> No connection to Jhamgat. Trying again…
          <button onClick={refresh}>Retry now</button>
        </div>
      )}
      {blocked && (
        <button
          className="blocked"
          onClick={() =>
            play()
              .then(() => setBlocked(false))
              .catch(() => setBlocked(true))
          }
        >
          <Volume2 />
          Click to enable audio
        </button>
      )}
      {account && (
        <>
          <button className="veil" aria-label="Close menu" onClick={() => setAccount(false)} />
          <div className="profile">
            <div className="profile-head">
              <Avatar person={me} size={40} />
              <span>
                <b>{me?.displayName || me?.name || 'My account'}</b>
                <StatusLine status={(me as { status?: Status })?.status} />
              </span>
            </div>
            <button
              onClick={() => {
                setAccount(false);
                showStatus(true);
              }}
            >
              <SmilePlus />
              {(me as { status?: Status })?.status ? 'Change status' : 'Set a status'}
            </button>
            <button
              onClick={() => {
                setAccount(false);
                showPrefs(true);
              }}
            >
              <Settings />
              Settings <kbd className="push">{mod},</kbd>
            </button>
            <button
              onClick={() => {
                setAccount(false);
                showHelp(true);
              }}
            >
              <Keyboard />
              Keyboard shortcuts
            </button>
            <div className="theme-switch" role="radiogroup" aria-label="Theme">
              {(['system', 'light', 'dark'] as Theme[]).map((t) => (
                <button key={t} role="radio" aria-checked={theme === t} className={theme === t ? 'active' : ''} onClick={() => chooseTheme(t)}>
                  {t === 'system' ? <Monitor /> : t === 'light' ? <Sun /> : <Moon />}
                  {t[0].toUpperCase() + t.slice(1)}
                </button>
              ))}
            </div>
            <button className="danger" onClick={logout}>
              <LogOut />
              Log out
            </button>
          </div>
        </>
      )}
      <Updates />
      {prefs && <Preferences me={me} close={() => showPrefs(false)} />}
      {statusOpen && (
        <StatusEditor
          current={(me as { status?: Status })?.status}
          close={() => showStatus(false)}
          saved={(status) => setMe((m) => (m ? ({ ...m, status } as Person) : m))}
        />
      )}
      {help && <Shortcuts close={() => showHelp(false)} />}
      {palette && <Palette chats={all} commands={commands} close={() => showPalette(false)} />}
      {group && (
        <GroupForm
          people={people || []}
          close={() => showGroup(false)}
          done={async (id) => {
            showGroup(false);
            await refresh();
            open(id);
          }}
        />
      )}
      {task != null && (
        <Planner
          initial={task}
          close={() => plan(undefined)}
          review={(text) => {
            plan(undefined);
            setDraft(text);
            navigate('AI');
          }}
        />
      )}
      {chatMenu && (
        <Menu
          x={chatMenu.x}
          y={chatMenu.y}
          close={() => setChatMenu(undefined)}
          items={[
            { label: 'Open in new window', icon: <PictureInPicture2 />, onClick: () => popOut(chatMenu.c) },
            ...(chatMenu.c.unreadCount
              ? [{ label: 'Mark as read', icon: <CheckCheck />, onClick: () => chatAction(chatMenu.c, 'read') }]
              : []),
            {
              label: pins.includes(chatMenu.c.id) ? 'Unpin' : 'Pin to top',
              icon: pins.includes(chatMenu.c.id) ? <PinOff /> : <Pin />,
              onClick: () => togglePin(chatMenu.c),
            },
            'divider',
            ...(chatMenu.c.muted
              ? [{ label: 'Unmute', icon: <Bell />, onClick: () => chatAction(chatMenu.c, 'unmute') }]
              : [
                  { label: 'Mute for 8 hours', icon: <BellOff />, onClick: () => chatAction(chatMenu.c, 'mute', 8) },
                  { label: 'Mute for 1 week', icon: <BellOff />, onClick: () => chatAction(chatMenu.c, 'mute', 168) },
                  { label: 'Mute always', icon: <BellOff />, onClick: () => chatAction(chatMenu.c, 'mute') },
                ]),
            ...(chatMenu.c.myStatus === 'ACTIVE' && !chatMenu.c.archived
              ? [
                  chatMenu.c.archivedByMe
                    ? { label: 'Unarchive', icon: <ArchiveRestore />, onClick: () => chatAction(chatMenu.c, 'unarchive') }
                    : { label: 'Archive', icon: <Archive />, onClick: () => chatAction(chatMenu.c, 'archive') },
                ]
              : []),
          ]}
        />
      )}
      {view === 'Spaces' ? (
        <Spaces me={me} open={open} />
      ) : view === 'Community' ? (
        <Community />
      ) : view === 'AI' ? (
        <Assistant draft={draft} clear={() => setDraft('')} />
      ) : view === 'Explore' ? (
        <Explore />
      ) : view === 'Money' ? (
        <Money chats={chats} open={open} />
      ) : (
        <>
          <aside className="inbox">
            <header>
              {(contacts || inArchive) && (
                <button aria-label="Back" onClick={() => navigate('Chats')}>
                  <ArrowLeft />
                </button>
              )}
              <h1>{view}</h1>
              {!contacts && !inArchive && (
                <button className="compose" title={`New chat (${mod}N)`} aria-label="New chat" onClick={compose}>
                  <SquarePen />
                </button>
              )}
            </header>
            <label className="search">
              <Search />
              <input
                ref={search}
                placeholder={contacts ? 'Search people' : 'Search chats'}
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter' && !contacts && shown[0]) open(shown[0].id);
                  if (e.key === 'Escape') setQuery('');
                }}
              />
              {query ? (
                <button aria-label="Clear search" onClick={() => setQuery('')}>
                  <X />
                </button>
              ) : (
                <button className="kbd" title="Jump anywhere" onClick={() => showPalette(true)}>
                  <kbd>{mod}K</kbd>
                </button>
              )}
            </label>
            {!contacts && !inArchive && (
              <div className="filters">
                {filters.map((f) => (
                  <button key={f} className={filter === f ? 'active' : ''} onClick={() => setFilter(f)}>
                    {f}
                    {f === 'Unread' && !!unread && <span className="mini">{unread}</span>}
                  </button>
                ))}
              </div>
            )}
            {error && (
              <button className="notice" onClick={contacts ? compose : refresh}>
                {error} Retry
              </button>
            )}
            <div className="rows">
              {contacts ? (
                <>
                  <button className="contact" disabled={!people} onClick={() => showGroup(true)}>
                    <span className="contact-icon">
                      <UsersRound />
                    </span>
                    New group
                    <ChevronRight className="push" />
                  </button>
                  {available?.map((p) => (
                    <button className="contact" key={p.id} disabled={opening} onClick={() => direct(p)}>
                      <Avatar person={p} />
                      {p.name}
                    </button>
                  ))}
                  <p>{!available ? 'Loading contacts…' : !available.length ? 'No contacts found.' : ''}</p>
                </>
              ) : (
                <>
                  {!inArchive && !!archived.length && !query && (
                    <button className="row archived-link" onClick={() => navigate('Archived')}>
                      <span className="contact-icon">
                        <Archive />
                      </span>
                      <b>Archived</b>
                      <small className="push">{archived.length}</small>
                    </button>
                  )}
                  {!loaded &&
                    [0, 1, 2, 3, 4, 5].map((i) => (
                      <div key={i} className="row ghost">
                        <i className="avatar" />
                        <span>
                          <i />
                          <i />
                        </span>
                      </div>
                    ))}
                  {shown.map((c) => {
                    const at = c.lastMessage?.at || c.lastActivityAt;
                    const saved = c.id !== id ? localStorage.getItem('jw-draft-' + c.id) : null;
                    return (
                      <button
                        key={c.id}
                        className={'row ' + (c.id === id ? 'current ' : '') + (c.unreadCount ? 'unread' : '')}
                        onClick={() => open(c.id)}
                        onContextMenu={(e) => {
                          e.preventDefault();
                          setChatMenu({ x: e.clientX, y: e.clientY, c });
                        }}
                      >
                        <Avatar chat={c} size={47} />
                        <span className="summary">
                          <span>
                            <b>{c.name}</b>
                            {c.peer?.verified && <BadgeCheck />}
                            <time>{at && (day(at) === 'Today' ? clock(at) : day(at))}</time>
                          </span>
                          <span>
                            {c.muted && <VolumeOff />}
                            <span>
                              {saved ? (
                                <>
                                  <span className="draft">Draft: </span>
                                  {saved}
                                </>
                              ) : (
                                <>
                                  {c.lastMessage?.text ||
                                    (c.peer?.official
                                      ? 'Announcements from Jhamgat'
                                      : c.peer
                                        ? 'Start a conversation'
                                        : c.memberCount + ' members')}
                                </>
                              )}
                            </span>
                            {pins.includes(c.id) && <Pin className="pinned" />}
                            {c.unreadCount > 0 && <em className={c.muted ? 'muted' : ''}>{c.unreadCount}</em>}
                          </span>
                        </span>
                      </button>
                    );
                  })}
                  {loaded && !shown.length && (
                    <div className="empty">
                      {query ? (
                        <p>No chats match “{query}”.</p>
                      ) : filter === 'Unread' ? (
                        <>
                          <CheckCheck />
                          <p>You’re all caught up.</p>
                        </>
                      ) : (
                        <p>No conversations here yet.</p>
                      )}
                    </div>
                  )}
                </>
              )}
            </div>
          </aside>
          {chat && !contacts ? (
            <Thread
              open={open}
              plan={plan}
              key={chat.id}
              chat={chat}
              refresh={refresh}
              back={() => setId(undefined)}
            />
          ) : (
            <Welcome compose={compose} />
          )}
        </>
      )}
      <CallLayer me={me} enabled />
      <Toasts />
    </div>
  );
}
createRoot(document.getElementById('root')!).render(<App />);
