'use client';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { api, fileUrl, gifUrl, onSignedOut } from './net';
import GifPicker from './GifPicker';

type Chat = any;
type Msg = any;

function Avatar({ person, name, size = 44 }: { person?: any; name?: string; size?: number }) {
  const label = person?.name || name || '';
  const initials = person?.initials || label.split(/\s+/).map((p: string) => p[0]).join('').slice(0, 2).toUpperCase();
  const hue = [...label].reduce((a, c) => a + c.charCodeAt(0), 0) % 360;
  return person?.avatarFileId
    ? <img className="avatar" src={fileUrl(person.avatarFileId)} alt="" width={size} height={size} style={{ width: size, height: size }} />
    : <div className="avatar" style={{ width: size, height: size, background: `hsl(${hue} 60% 45%)`, fontSize: size * 0.38 }}>{initials}</div>;
}

const time = (iso?: string) => {
  if (!iso) return '';
  const d = new Date(iso);
  const now = new Date();
  if (d.toDateString() === now.toDateString()) return d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  const diff = (now.getTime() - d.getTime()) / 86400000;
  return diff < 6 ? d.toLocaleDateString([], { weekday: 'short' }) : d.toLocaleDateString([], { day: 'numeric', month: 'short' });
};

export default function Messenger({ me, onLoggedOut }: { me: any; onLoggedOut: () => void }) {
  const [chats, setChats] = useState<Chat[] | null>(null);
  const [openId, setOpenId] = useState<number | null>(null);
  const [filter, setFilter] = useState('');
  const [menu, setMenu] = useState(false);
  const [session, setSession] = useState<any>(null);

  useEffect(() => { onSignedOut(onLoggedOut); }, [onLoggedOut]);

  const loadChats = useCallback(async () => {
    try { setChats(await api('/api/groups')); } catch { /* keep the old list */ }
  }, []);

  useEffect(() => {
    loadChats();
    api('/api/auth/me-session').then(setSession).catch(() => null);
    const t = window.setInterval(loadChats, 8000);
    return () => clearInterval(t);
  }, [loadChats]);

  const logout = async () => {
    setMenu(false);
    if (!confirm('Log out of Jhamgat Web on this computer?')) return;
    await api('/bff/logout', { method: 'POST' }).catch(() => null);
    onLoggedOut();
  };

  const shown = useMemo(() => (chats || [])
    .filter((c) => c.myStatus === 'ACTIVE' && !c.archived)
    .filter((c) => !filter || String(c.name).toLowerCase().includes(filter.toLowerCase())), [chats, filter]);
  const open = (chats || []).find((c) => c.id === openId);

  return (
    <div className={`app ${openId ? 'has-chat' : ''}`}>
      <aside className="side">
        <header className="side-head">
          <Avatar person={{ name: me.displayName, initials: me.initials, avatarFileId: me.avatarFileId }} size={40} />
          <b className="grow">Chats</b>
          <div className="menu-wrap">
            <button className="icon-btn" aria-label="Menu" onClick={() => setMenu(!menu)}>⋮</button>
            {menu && (
              <div className="menu" onMouseLeave={() => setMenu(false)}>
                {session?.expiresAt && <div className="menu-note">Logs out by itself on {new Date(session.expiresAt).toLocaleString([], { weekday: 'short', day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })}</div>}
                <button onClick={logout}>Log out</button>
              </div>
            )}
          </div>
        </header>
        <div className="search"><input placeholder="Search chats" value={filter} onChange={(e) => setFilter(e.target.value)} /></div>
        <ul className="chat-list">
          {chats === null && <li className="muted pad">Loading chats…</li>}
          {chats !== null && shown.length === 0 && <li className="muted pad">No chats yet.</li>}
          {shown.map((c) => (
            <li key={c.id} className={c.id === openId ? 'active' : ''} onClick={() => setOpenId(c.id)}>
              <Avatar person={c.kind === 'DIRECT' ? c.peer : undefined} name={c.name} />
              <div className="grow ellipsis">
                <div className="row"><b className="grow ellipsis">{c.name}</b><span className={`when ${c.unreadCount ? 'unread' : ''}`}>{time(c.lastMessage?.at || c.lastActivityAt)}</span></div>
                <div className="row">
                  <span className="grow ellipsis muted">{c.muted ? '🔕 ' : ''}{c.lastMessage?.text || ''}</span>
                  {c.unreadCount > 0 && <span className="badge">{c.unreadCount}</span>}
                </div>
              </div>
            </li>
          ))}
        </ul>
      </aside>
      <main className="main">
        {open ? <Conversation key={open.id} chat={open} onBack={() => setOpenId(null)} onChanged={loadChats} />
          : (
            <div className="empty">
              <img src="/icon.png" alt="" width={72} height={72} />
              <h2>Jhamgat Web</h2>
              <p>Send and read messages from your computer. Your phone doesn&apos;t need to stay online.</p>
              <p className="muted small">🔒 Logged out automatically 7 days after linking. Log out any time from ⋮, or from your phone under Linked devices.</p>
            </div>
          )}
      </main>
    </div>
  );
}

function Conversation({ chat, onBack, onChanged }: { chat: Chat; onBack: () => void; onChanged: () => void }) {
  const [msgs, setMsgs] = useState<Msg[] | null>(null);
  const [text, setText] = useState('');
  const [busy, setBusy] = useState(false);
  const [gifs, setGifs] = useState(false);
  const [typing, setTyping] = useState<string[]>([]);
  const [error, setError] = useState<string | null>(null);
  const list = useRef<HTMLDivElement>(null);
  const alive = useRef(true);
  const lastRead = useRef(0);
  const fileInput = useRef<HTMLInputElement>(null);

  const load = useCallback(async () => {
    const m: Msg[] = await api(`/api/groups/${chat.id}/messages`);
    if (!alive.current) return;
    setMsgs(m);
    const newest = m.filter((x) => !x.mine).at(-1);
    if (newest && newest.id > lastRead.current) {
      lastRead.current = newest.id;
      api(`/api/groups/${chat.id}/read`, { method: 'POST', json: { messageId: newest.id } }).then(onChanged).catch(() => null);
    }
  }, [chat.id, onChanged]);

  // Live: the server holds /events open until something changes in this chat.
  useEffect(() => {
    alive.current = true;
    let since: number | undefined;
    load().catch((e) => setError(e.message));
    (async () => {
      while (alive.current) {
        try {
          const ev = await api(`/api/groups/${chat.id}/events${since !== undefined ? `?since=${since}` : ''}`);
          if (!alive.current) break;
          setTyping((ev.typing || []).map((t: any) => t.name || t.firstName || '').filter(Boolean));
          if (since !== undefined && ev.version !== since) await load();
          since = ev.version;
        } catch {
          await new Promise((r) => setTimeout(r, 4000));
        }
      }
    })();
    return () => { alive.current = false; };
  }, [chat.id, load]);

  useEffect(() => { list.current?.scrollTo({ top: list.current.scrollHeight }); }, [msgs?.length]);

  const send = async (payload: Record<string, unknown>) => {
    setBusy(true);
    setError(null);
    try {
      await api(`/api/groups/${chat.id}/messages`, { method: 'POST', json: { clientId: crypto.randomUUID(), ...payload } });
      await load();
      onChanged();
    } catch (e: any) {
      setError(e.message);
    } finally {
      setBusy(false);
    }
  };

  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    const t = text.trim();
    if (!t || busy) return;
    setText('');
    send({ body: t });
  };

  const photo = async (f: File | undefined) => {
    if (!f) return;
    if (!/^image\/(jpeg|png|webp)$/.test(f.type)) { setError('Send a JPEG, PNG or WebP photo.'); return; }
    if (f.size > 8 * 1024 * 1024) { setError('Photos can be up to 8 MB.'); return; }
    setBusy(true);
    try {
      const fd = new FormData();
      fd.append('file', f);
      fd.append('purpose', 'CHAT_IMAGE');
      const r = await fetch('/api/files', { method: 'POST', body: fd, credentials: 'same-origin' });
      const up = await r.json();
      if (!r.ok) throw new Error(up?.message || 'Upload failed.');
      await send({ imageFileId: up.id });
    } catch (e: any) {
      setError(e.message);
      setBusy(false);
    }
  };

  const peerLine = chat.kind === 'DIRECT'
    ? (typing.length ? 'typing…' : chat.peerPresence?.online ? 'online' : '')
    : (typing.length ? `${typing.join(', ')} typing…` : `${chat.memberCount} members`);

  return (
    <section className="convo">
      <header className="convo-head">
        <button className="icon-btn back" aria-label="Back" onClick={onBack}>←</button>
        <Avatar person={chat.kind === 'DIRECT' ? chat.peer : undefined} name={chat.name} size={40} />
        <div className="grow">
          <b>{chat.name}</b>
          <div className="muted small">{chat.muted ? '🔕 muted · ' : ''}{peerLine}</div>
        </div>
      </header>
      <div className="msgs" ref={list}>
        {msgs === null && <div className="muted pad center">Loading…</div>}
        {msgs?.map((m) => <Bubble key={m.id} m={m} direct={chat.kind === 'DIRECT'} />)}
      </div>
      {error && <div className="err" onClick={() => setError(null)}>{error}</div>}
      {gifs && <GifPicker onPick={(g) => { setGifs(false); send({ gif: g }); }} onClose={() => setGifs(false)} />}
      <form className="composer" onSubmit={submit}>
        <button type="button" className="icon-btn" title="GIFs" onClick={() => setGifs(!gifs)}>GIF</button>
        <button type="button" className="icon-btn" title="Send a photo" onClick={() => fileInput.current?.click()}>📎</button>
        <input ref={fileInput} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={(e) => { photo(e.target.files?.[0]); e.target.value = ''; }} />
        <input className="grow" placeholder="Type a message" value={text} maxLength={2000} onChange={(e) => setText(e.target.value)} autoFocus />
        <button className="send" disabled={busy || !text.trim()} aria-label="Send">➤</button>
      </form>
    </section>
  );
}

function Bubble({ m, direct }: { m: Msg; direct: boolean }) {
  if (m.kind === 'SYSTEM') return <div className="system">{m.body}</div>;
  const ticks = m.mine ? (m.seenCount && m.seenCount >= m.recipientCount ? '✓✓' : m.deliveredCount ? '✓✓' : '✓') : '';
  const seen = m.mine && m.recipientCount > 0 && m.seenCount >= m.recipientCount;
  const bare = (m.gif || m.sticker) && !m.replyTo;
  let content: React.ReactNode;
  if (m.deleted) content = <i className="muted">This message was deleted</i>;
  else if (m.blockedSender) content = <i className="muted">Message from someone you blocked</i>;
  else if (m.gif) content = <img className="gif" src={gifUrl(m.gif)} alt="GIF" />;
  else if (m.kind === 'IMAGE' && m.imageFileId) content = <a href={fileUrl(m.imageFileId)} target="_blank" rel="noreferrer"><img className="photo" src={fileUrl(m.imageFileId)} alt="Photo" /></a>;
  else if (m.kind === 'PLAN' && m.plan) content = <div className="card">📅 <b>Plan</b> · {m.plan.title || m.body}<div className="muted small">Open the app to RSVP</div></div>;
  else if (m.kind === 'EXPENSE' && m.expense) content = <div className="card">🧾 <b>Bill</b> · {m.expense.title || m.body}<div className="muted small">Open the app for details</div></div>;
  else content = <span className="text">{m.body}</span>;
  return (
    <div className={`bubble-row ${m.mine ? 'mine' : ''}`}>
      <div className={`bubble ${bare ? 'bare' : ''}`}>
        {!m.mine && !direct && m.sender && <div className="sender">{m.sender.name}</div>}
        {m.replyTo && <div className="reply">{m.replyTo.sender}: {m.replyTo.snippet}</div>}
        {content}
        <div className="meta">
          {m.edited && 'edited · '}{time(m.createdAt)} {m.mine && <span className={seen ? 'seen' : ''}>{ticks}</span>}
        </div>
        {m.reactions?.length > 0 && <div className="reactions">{m.reactions.map((r: any) => <span key={r.emoji}>{r.emoji}{r.count > 1 ? r.count : ''}</span>)}</div>}
      </div>
    </div>
  );
}
