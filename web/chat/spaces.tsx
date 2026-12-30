import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Check,
  ChevronDown,
  Copy,
  Hash,
  LogOut,
  Mic,
  MicOff,
  MonitorUp,
  Plus,
  Settings,
  Trash2,
  UserPlus,
  UsersRound,
  Video,
  Volume2,
} from 'lucide-react';
import { api, Chat, Person } from './api';
import { Avatar, Thread } from './thread';
import { Panel } from './panels';
import { Menu, toast } from './menu';
import { joinRoom, useCalls } from './call';
import type { RoomPerson } from './rtc';

/**
 * Spaces, like Discord servers: a community with text channels (#general…) and voice rooms you drop in and out of.
 * Text channels are full Jhamgat chats (replies, reactions, photos, GIFs, voice notes); voice rooms are live calls
 * with screen sharing. Anyone with the invite code can join a space.
 */

type SpaceCard = {
  id: number;
  name: string;
  emoji?: string;
  color?: string;
  description?: string;
  memberCount: number;
  role: 'OWNER' | 'ADMIN' | 'MEMBER';
  unreadCount?: number;
  voiceLive?: boolean;
};
type Channel = {
  id: number;
  groupId: number;
  name: string;
  kind: 'TEXT' | 'VOICE';
  topic?: string;
  unreadCount?: number;
  participants?: RoomPerson[];
};
type SpaceDetail = SpaceCard & {
  inviteCode: string;
  ownerId: number;
  channels: Channel[];
  members: { user: Person; role: string; joinedAt: string }[];
};

const COLORS = ['#1f7a5a', '#2563eb', '#7c3aed', '#db2777', '#ea580c', '#0891b2', '#4d7c0f', '#475569'];
const EMOJI = ['🏔️', '🎮', '🎬', '📚', '⚽', '🎵', '💼', '🍜', '✈️', '🧑‍💻', '🎉', '🏠'];

function SpaceIcon({ s, size = 48 }: { s: Pick<SpaceCard, 'name' | 'emoji' | 'color'>; size?: number }) {
  return (
    <span className="space-icon" style={{ width: size, height: size, background: s.color || '#1f7a5a', fontSize: size * (s.emoji ? 0.5 : 0.36) }}>
      {s.emoji || s.name.trim().slice(0, 2).toUpperCase()}
    </span>
  );
}

function channelChat(c: Channel, space: SpaceDetail): Chat {
  return {
    id: c.groupId,
    kind: 'CHANNEL',
    name: '#' + c.name,
    myStatus: 'ACTIVE',
    memberCount: space.memberCount,
    lastActivityAt: '',
    muted: false,
    unreadCount: c.unreadCount || 0,
    owe: 0,
    owed: 0,
  };
}

function SpaceForm({ initial, done, close }: { initial?: SpaceDetail; done: (s: SpaceDetail) => void; close: () => void }) {
  const [name, setName] = useState(initial?.name || ''),
    [emoji, setEmoji] = useState(initial?.emoji ?? '🏔️'),
    [color, setColor] = useState(initial?.color || COLORS[0]),
    [about, setAbout] = useState(initial?.description || ''),
    [busy, setBusy] = useState(false);
  const save = async () => {
    setBusy(true);
    try {
      const body = { name, emoji, color, description: about };
      done(initial ? await api<SpaceDetail>('/spaces/' + initial.id, body, undefined, 'PATCH') : await api<SpaceDetail>('/spaces', body));
    } catch (e) {
      toast((e as Error).message);
    } finally {
      setBusy(false);
    }
  };
  return (
    <Panel title={initial ? 'Space settings' : 'Create a space'} close={close}>
      <div className="space-form">
        <div className="space-preview">
          <SpaceIcon s={{ name: name || 'Space', emoji, color }} size={72} />
        </div>
        <input className="field" autoFocus placeholder="Space name (e.g. Trek crew)" maxLength={60} value={name} onChange={(e) => setName(e.target.value)} />
        <input className="field" placeholder="What’s it about? (optional)" maxLength={200} value={about} onChange={(e) => setAbout(e.target.value)} />
        <h3>Icon</h3>
        <div className="space-swatches">
          <button className={!emoji ? 'on' : ''} onClick={() => setEmoji('')} title="Initials">
            Aa
          </button>
          {EMOJI.map((e) => (
            <button key={e} className={emoji === e ? 'on' : ''} onClick={() => setEmoji(e)}>
              {e}
            </button>
          ))}
        </div>
        <h3>Colour</h3>
        <div className="space-swatches">
          {COLORS.map((c) => (
            <button key={c} className={'dot' + (color === c ? ' on' : '')} style={{ background: c }} aria-label={'Colour ' + c} onClick={() => setColor(c)}>
              {color === c && <Check />}
            </button>
          ))}
        </div>
        <button className="primary" disabled={busy || name.trim().length < 2} onClick={save}>
          {initial ? 'Save' : 'Create space'}
        </button>
      </div>
    </Panel>
  );
}

function JoinForm({ done, close }: { done: (s: SpaceDetail) => void; close: () => void }) {
  const [code, setCode] = useState(''),
    [preview, setPreview] = useState<SpaceCard & { joined?: boolean }>(),
    [busy, setBusy] = useState(false);
  useEffect(() => {
    setPreview(undefined);
    const c = code.trim().split('/').pop() || '';
    if (c.length < 6) return;
    const t = setTimeout(() => api<SpaceCard & { joined: boolean }>('/spaces/invite/' + encodeURIComponent(c)).then(setPreview).catch(() => {}), 350);
    return () => clearTimeout(t);
  }, [code]);
  return (
    <Panel title="Join a space" close={close}>
      <p>Ask someone in the space for its invite code.</p>
      <input className="field" autoFocus placeholder="Invite code, e.g. K7QM2XPA" value={code} maxLength={80} onChange={(e) => setCode(e.target.value)} />
      {preview && (
        <div className="space-invite">
          <SpaceIcon s={preview} size={52} />
          <span>
            <b>{preview.name}</b>
            <small>
              {preview.memberCount} member{preview.memberCount === 1 ? '' : 's'}
              {preview.description ? ' · ' + preview.description : ''}
            </small>
          </span>
        </div>
      )}
      <button
        className="primary"
        disabled={!preview || busy}
        onClick={async () => {
          setBusy(true);
          try {
            done(await api<SpaceDetail>('/spaces/join', { code }));
          } catch (e) {
            toast((e as Error).message);
          } finally {
            setBusy(false);
          }
        }}
      >
        {preview?.joined ? 'Open space' : 'Join space'}
      </button>
    </Panel>
  );
}

function ChannelForm({ space, kind, done, close }: { space: SpaceDetail; kind: 'TEXT' | 'VOICE'; done: (s: SpaceDetail, c: Channel) => void; close: () => void }) {
  const [name, setName] = useState(''),
    [type, setType] = useState(kind),
    [topic, setTopic] = useState('');
  return (
    <Panel title="New channel" close={close}>
      <div className="tones">
        <button className={type === 'TEXT' ? 'active' : ''} onClick={() => setType('TEXT')}>
          <Hash /> Text
        </button>
        <button className={type === 'VOICE' ? 'active' : ''} onClick={() => setType('VOICE')}>
          <Volume2 /> Voice
        </button>
      </div>
      <input className="field" autoFocus placeholder={type === 'TEXT' ? 'channel-name' : 'Room name'} maxLength={40} value={name} onChange={(e) => setName(e.target.value)} />
      {type === 'TEXT' && <input className="field" placeholder="Topic (optional)" maxLength={200} value={topic} onChange={(e) => setTopic(e.target.value)} />}
      <button
        className="primary"
        disabled={!name.trim()}
        onClick={async () => {
          try {
            const r = await api<{ channel: Channel; space: SpaceDetail }>('/spaces/' + space.id + '/channels', { name, kind: type, topic });
            done(r.space, r.channel);
          } catch (e) {
            toast((e as Error).message);
          }
        }}
      >
        Create channel
      </button>
    </Panel>
  );
}

function EditChannel({ space, channel, done, close }: { space: SpaceDetail; channel: Channel; done: (s: SpaceDetail) => void; close: () => void }) {
  const [name, setName] = useState(channel.name),
    [topic, setTopic] = useState(channel.topic || '');
  return (
    <Panel title={channel.kind === 'TEXT' ? 'Edit #' + channel.name : 'Edit ' + channel.name} close={close}>
      <input className="field" autoFocus maxLength={40} value={name} onChange={(e) => setName(e.target.value)} />
      {channel.kind === 'TEXT' && <input className="field" placeholder="Topic (optional)" maxLength={200} value={topic} onChange={(e) => setTopic(e.target.value)} />}
      <button
        className="primary"
        disabled={!name.trim()}
        onClick={async () => {
          try {
            done(await api<SpaceDetail>(`/spaces/${space.id}/channels/${channel.id}`, { name, topic }, undefined, 'PATCH'));
          } catch (e) {
            toast((e as Error).message);
          }
        }}
      >
        Save
      </button>
    </Panel>
  );
}

function Invite({ space, close, changed }: { space: SpaceDetail; close: () => void; changed: (s: SpaceDetail) => void }) {
  const [known, setKnown] = useState<Person[]>(),
    [picked, setPicked] = useState<number[]>([]),
    [q, setQ] = useState('');
  const inSpace = useMemo(() => new Set(space.members.map((m) => m.user.id)), [space]);
  useEffect(() => {
    api<{ user: Person }[]>('/contacts/known')
      .then((r) => setKnown(r.map((x) => x.user).filter((u) => !inSpace.has(u.id))))
      .catch(() => setKnown([]));
  }, [inSpace]);
  const text = `Join “${space.name}” on Jhamgat: open Jhamgat Desktop → Spaces → Join, and enter ${space.inviteCode}`;
  const manage = space.role !== 'MEMBER';
  const shown = (known || []).filter((u) => u.name.toLowerCase().includes(q.trim().toLowerCase()));
  return (
    <Panel title={'Invite to ' + space.name} close={close}>
      <div className="space-code">
        <span>
          <small>Invite code</small>
          <b>{space.inviteCode}</b>
        </span>
        <button
          className="pill"
          onClick={() => {
            navigator.clipboard.writeText(text);
            toast('Invite copied');
          }}
        >
          <Copy /> Copy invite
        </button>
      </div>
      {manage && (
        <button
          className="link"
          onClick={async () => {
            try {
              changed(await api<SpaceDetail>('/spaces/' + space.id + '/invite/reset', {}));
              toast('New code made. The old one no longer works.');
            } catch (e) {
              toast((e as Error).message);
            }
          }}
        >
          Make a new code
        </button>
      )}
      <h3>Add people you chat with</h3>
      <input className="field" placeholder="Search" value={q} onChange={(e) => setQ(e.target.value)} />
      <div className="space-people">
        {known === undefined && <p>Loading…</p>}
        {known && !shown.length && <p>Everyone you chat with is already here.</p>}
        {shown.map((u) => (
          <label key={u.id} className="space-person">
            <input type="checkbox" checked={picked.includes(u.id)} onChange={(e) => setPicked(e.target.checked ? [...picked, u.id] : picked.filter((x) => x !== u.id))} />
            <Avatar person={u} size={34} />
            <span>{u.name}</span>
          </label>
        ))}
      </div>
      <button
        className="primary"
        disabled={!picked.length}
        onClick={async () => {
          try {
            changed(await api<SpaceDetail>('/spaces/' + space.id + '/members', { userIds: picked }));
            toast(picked.length === 1 ? 'Added' : picked.length + ' people added');
            close();
          } catch (e) {
            toast((e as Error).message);
          }
        }}
      >
        Add {picked.length || ''}
      </button>
    </Panel>
  );
}

function Members({ space, me, close, changed }: { space: SpaceDetail; me?: Person; close: () => void; changed: (s: SpaceDetail) => void }) {
  const [menu, setMenu] = useState<{ x: number; y: number; u: Person; role: string }>();
  const owner = space.role === 'OWNER',
    manage = space.role !== 'MEMBER';
  const act = async (p: Promise<SpaceDetail>) => {
    try {
      changed(await p);
    } catch (e) {
      toast((e as Error).message);
    }
  };
  return (
    <Panel title={space.memberCount + ' members'} close={close}>
      <div className="space-people">
        {space.members.map((m) => (
          <div
            key={m.user.id}
            className="space-person"
            onContextMenu={(e) => {
              if (!manage || m.user.id === me?.id || m.role === 'OWNER') return;
              e.preventDefault();
              setMenu({ x: e.clientX, y: e.clientY, u: m.user, role: m.role });
            }}
          >
            <Avatar person={m.user} size={34} />
            <span>
              {m.user.name}
              {m.user.id === me?.id ? ' (you)' : ''}
            </span>
            {m.role !== 'MEMBER' && <i className={'role ' + m.role.toLowerCase()}>{m.role === 'OWNER' ? 'Owner' : 'Admin'}</i>}
            {manage && m.user.id !== me?.id && m.role !== 'OWNER' && (
              <button aria-label={'Options for ' + m.user.name} onClick={(e) => setMenu({ x: e.clientX, y: e.clientY, u: m.user, role: m.role })}>
                <ChevronDown />
              </button>
            )}
          </div>
        ))}
      </div>
      {menu && (
        <Menu
          x={menu.x}
          y={menu.y}
          close={() => setMenu(undefined)}
          items={[
            ...(owner
              ? [
                  menu.role === 'ADMIN'
                    ? { label: 'Remove admin', onClick: () => act(api('/spaces/' + space.id + '/members/' + menu.u.id + '/role', { role: 'MEMBER' })) }
                    : { label: 'Make admin', onClick: () => act(api('/spaces/' + space.id + '/members/' + menu.u.id + '/role', { role: 'ADMIN' })) },
                  { label: 'Make owner', onClick: () => act(api('/spaces/' + space.id + '/members/' + menu.u.id + '/role', { role: 'OWNER' })) },
                ]
              : []),
            { label: 'Remove from space', danger: true, onClick: () => act(api('/spaces/' + space.id + '/members/' + menu.u.id, undefined, undefined, 'DELETE')) },
          ]}
        />
      )}
    </Panel>
  );
}

function VoiceRoom({ channel, space }: { channel: Channel; space: SpaceDetail }) {
  const calls = useCalls();
  const here = calls.active?.kind === 'room' && calls.active.call.groupId === channel.groupId && !calls.active.call.ended;
  const people = channel.participants || [];
  return (
    <main className="voice-room">
      <div className="voice-card">
        <span className="voice-badge">
          <Volume2 />
        </span>
        <h2>{channel.name}</h2>
        <p>{people.length ? people.length + ' in the room' : 'Nobody’s here yet. Drop in, others will see you’re in.'}</p>
        {!!people.length && (
          <div className="voice-faces">
            {people.map((p) => (
              <span key={p.user.id} title={p.user.name}>
                <Avatar person={p.user} size={64} />
                <small>
                  {p.muted && <MicOff />}
                  {p.screen && <MonitorUp />}
                  {p.video && <Video />}
                  {p.user.name.split(' ')[0]}
                </small>
              </span>
            ))}
          </div>
        )}
        {here ? (
          <p className="positive">You’re in this room.</p>
        ) : (
          <div className="voice-actions">
            <button className="primary" onClick={() => joinRoom(channel.groupId, channel.name + ' · ' + space.name, false, true)}>
              <Mic /> Join voice
            </button>
            <button className="pill" onClick={() => joinRoom(channel.groupId, channel.name + ' · ' + space.name, true, true)}>
              <Video /> Join with video
            </button>
          </div>
        )}
        <small className="muted">Share your screen from the call controls once you’re in.</small>
      </div>
    </main>
  );
}

export function Spaces({ me, open }: { me?: Person; open: (id: number) => void }) {
  const [list, setList] = useState<SpaceCard[]>(),
    [spaceId, setSpaceId] = useState<number | undefined>(() => Number(localStorage.getItem('jw-space')) || undefined),
    [space, setSpace] = useState<SpaceDetail>(),
    [channelId, setChannelId] = useState<number>();
  const [dialog, setDialog] = useState<'create' | 'join' | 'settings' | 'invite' | 'members' | 'text' | 'voice'>(),
    [menu, setMenu] = useState<{ x: number; y: number }>(),
    [chanMenu, setChanMenu] = useState<{ x: number; y: number; c: Channel }>();
  const [editing, setEditing] = useState<Channel>();
  const calls = useCalls();

  const loadList = useCallback(() => api<SpaceCard[]>('/spaces').then(setList).catch(() => setList((l) => l || [])), []);
  const loadSpace = useCallback(async (id: number) => {
    try {
      const s = await api<SpaceDetail>('/spaces/' + id);
      setSpace(s);
      return s;
    } catch {
      setSpace(undefined);
      setSpaceId(undefined);
      localStorage.removeItem('jw-space');
    }
  }, []);

  useEffect(() => {
    loadList();
  }, [loadList]);
  useEffect(() => {
    if (!list) return;
    if (!list.length) return setSpaceId(undefined);
    if (!spaceId || !list.some((s) => s.id === spaceId)) setSpaceId(list[0].id);
  }, [list, spaceId]);
  useEffect(() => {
    if (!spaceId) return setSpace(undefined);
    localStorage.setItem('jw-space', String(spaceId));
    let alive = true;
    loadSpace(spaceId).then((s) => {
      if (!alive || !s) return;
      const saved = Number(localStorage.getItem('jw-channel-' + s.id));
      setChannelId(s.channels.some((c) => c.id === saved) ? saved : s.channels.find((c) => c.kind === 'TEXT')?.id);
    });
    // Unread counts and who's in the voice rooms.
    const t = setInterval(() => {
      if (!document.hidden) {
        loadSpace(spaceId);
        loadList();
      }
    }, 6000);
    return () => {
      alive = false;
      clearInterval(t);
    };
  }, [spaceId, loadSpace, loadList]);
  useEffect(() => {
    if (space && channelId) localStorage.setItem('jw-channel-' + space.id, String(channelId));
  }, [space?.id, channelId]);

  const changed = (s: SpaceDetail) => {
    setSpace(s);
    loadList();
  };
  const channel = space?.channels.find((c) => c.id === channelId);
  const texts = space?.channels.filter((c) => c.kind === 'TEXT') || [];
  const voices = space?.channels.filter((c) => c.kind === 'VOICE') || [];
  const manage = space && space.role !== 'MEMBER';
  const inRoom = calls.active?.kind === 'room' && !calls.active.call.ended ? calls.active.call.groupId : undefined;
  const chat = useMemo(() => (channel && space && channel.kind === 'TEXT' ? channelChat(channel, space) : undefined), [channel?.groupId, space?.id]);

  return (
    <>
      <aside className="spaces-side">
        <div className="space-rail" aria-label="Your spaces">
          {(list || []).map((s) => (
            <button key={s.id} className={'space-pick' + (s.id === spaceId ? ' on' : '')} title={s.name} onClick={() => setSpaceId(s.id)}>
              <SpaceIcon s={s} />
              {!!s.unreadCount && s.id !== spaceId && <i className="count">{s.unreadCount > 99 ? '99+' : s.unreadCount}</i>}
              {s.voiceLive && <i className="voice-live" title="Someone’s in a voice room" />}
            </button>
          ))}
          <button className="space-add" title="Create a space" aria-label="Create a space" onClick={() => setDialog('create')}>
            <Plus />
          </button>
          <button className="space-add" title="Join with a code" aria-label="Join a space" onClick={() => setDialog('join')}>
            <UserPlus />
          </button>
        </div>
        <div className="space-channels">
          {space ? (
            <>
              <button className="space-head" onClick={(e) => setMenu({ x: e.clientX, y: e.clientY })}>
                <span>
                  <b>{space.name}</b>
                  <small>
                    {space.memberCount} member{space.memberCount === 1 ? '' : 's'}
                  </small>
                </span>
                <ChevronDown />
              </button>
              <div className="chan-scroll">
                <div className="chan-group">
                  <span>Text channels</span>
                  {manage && (
                    <button aria-label="New text channel" title="New text channel" onClick={() => setDialog('text')}>
                      <Plus />
                    </button>
                  )}
                </div>
                {texts.map((c) => (
                  <button
                    key={c.id}
                    className={'chan' + (c.id === channelId ? ' on' : '') + (c.unreadCount ? ' unread' : '')}
                    onClick={() => setChannelId(c.id)}
                    onContextMenu={(e) => {
                      if (!manage) return;
                      e.preventDefault();
                      setChanMenu({ x: e.clientX, y: e.clientY, c });
                    }}
                  >
                    <Hash />
                    <span>{c.name}</span>
                    {!!c.unreadCount && c.id !== channelId && <i className="count">{c.unreadCount > 99 ? '99+' : c.unreadCount}</i>}
                  </button>
                ))}
                <div className="chan-group">
                  <span>Voice rooms</span>
                  {manage && (
                    <button aria-label="New voice room" title="New voice room" onClick={() => setDialog('voice')}>
                      <Plus />
                    </button>
                  )}
                </div>
                {voices.map((c) => (
                  <div key={c.id}>
                    <button
                      className={'chan' + (c.id === channelId ? ' on' : '') + (inRoom === c.groupId ? ' live' : '')}
                      onClick={() => setChannelId(c.id)}
                      onDoubleClick={() => joinRoom(c.groupId, c.name + ' · ' + space.name, false, true)}
                      onContextMenu={(e) => {
                        if (!manage) return;
                        e.preventDefault();
                        setChanMenu({ x: e.clientX, y: e.clientY, c });
                      }}
                    >
                      <Volume2 />
                      <span>{c.name}</span>
                      {!!c.participants?.length && <small>{c.participants.length}</small>}
                    </button>
                    {(c.participants || []).map((p) => (
                      <div key={p.user.id} className="chan-person">
                        <Avatar person={p.user} size={22} />
                        <span>{p.user.name}</span>
                        {p.screen && <MonitorUp />}
                        {p.video && <Video />}
                        {p.muted && <MicOff />}
                      </div>
                    ))}
                  </div>
                ))}
              </div>
              <footer className="space-foot">
                <button className="pill" onClick={() => setDialog('invite')}>
                  <UserPlus /> Invite
                </button>
                <button className="pill" onClick={() => setDialog('members')}>
                  <UsersRound /> Members
                </button>
              </footer>
            </>
          ) : (
            <div className="space-empty">
              <h2>Spaces</h2>
              <p>Your own community: text channels for every topic and voice rooms to hang out, share screens and talk.</p>
              <button className="primary" onClick={() => setDialog('create')}>
                <Plus /> Create a space
              </button>
              <button className="pill" onClick={() => setDialog('join')}>
                Join with a code
              </button>
            </div>
          )}
        </div>
      </aside>
      {space && channel && channel.kind === 'VOICE' ? (
        <VoiceRoom key={channel.id} channel={channel} space={space} />
      ) : space && chat ? (
        <Thread
          key={chat.id}
          chat={chat}
          refresh={() => {
            loadSpace(space.id);
            loadList();
          }}
          back={() => setChannelId(undefined)}
          open={open}
          plan={() => {}}
          channel={{ topic: channel?.topic, space: space.name }}
        />
      ) : (
        <main className="welcome">
          <div className="space-hero">
            <span>🏔️ 🎮 🎬</span>
            <h2>Hang out in Spaces</h2>
            <p>Make a space for your friends, trek group, team or class. Add channels for each topic and voice rooms to drop in any time.</p>
          </div>
        </main>
      )}
      {menu && space && (
        <Menu
          x={menu.x}
          y={menu.y}
          close={() => setMenu(undefined)}
          items={[
            { label: 'Invite people', icon: <UserPlus />, onClick: () => setDialog('invite') },
            { label: 'Members', icon: <UsersRound />, onClick: () => setDialog('members') },
            ...(manage
              ? [
                  { label: 'New text channel', icon: <Hash />, onClick: () => setDialog('text') },
                  { label: 'New voice room', icon: <Volume2 />, onClick: () => setDialog('voice') },
                  { label: 'Space settings', icon: <Settings />, onClick: () => setDialog('settings') },
                ]
              : []),
            space.role === 'OWNER'
              ? {
                  label: 'Delete space',
                  icon: <Trash2 />,
                  danger: true,
                  onClick: async () => {
                    if (!confirm(`Delete “${space.name}” and all its channels for everyone? This can’t be undone.`)) return;
                    try {
                      await api('/spaces/' + space.id, undefined, undefined, 'DELETE');
                      setSpaceId(undefined);
                      loadList();
                    } catch (e) {
                      toast((e as Error).message);
                    }
                  },
                }
              : {
                  label: 'Leave space',
                  icon: <LogOut />,
                  danger: true,
                  onClick: async () => {
                    try {
                      await api('/spaces/' + space.id + '/leave', {});
                      setSpaceId(undefined);
                      loadList();
                    } catch (e) {
                      toast((e as Error).message);
                    }
                  },
                },
          ]}
        />
      )}
      {chanMenu && space && (
        <Menu
          x={chanMenu.x}
          y={chanMenu.y}
          close={() => setChanMenu(undefined)}
          items={[
            { label: 'Edit channel', onClick: () => setEditing(chanMenu.c) },
            {
              label: 'Delete channel',
              danger: true,
              onClick: async () => {
                if (!confirm(`Delete ${chanMenu.c.kind === 'TEXT' ? '#' : ''}${chanMenu.c.name} and its messages for everyone?`)) return;
                try {
                  changed(await api<SpaceDetail>(`/spaces/${space.id}/channels/${chanMenu.c.id}`, undefined, undefined, 'DELETE'));
                } catch (e) {
                  toast((e as Error).message);
                }
              },
            },
          ]}
        />
      )}
      {dialog === 'create' && (
        <SpaceForm
          close={() => setDialog(undefined)}
          done={(s) => {
            setDialog(undefined);
            setSpace(s);
            setSpaceId(s.id);
            loadList();
          }}
        />
      )}
      {dialog === 'settings' && space && (
        <SpaceForm
          initial={space}
          close={() => setDialog(undefined)}
          done={(s) => {
            setDialog(undefined);
            changed(s);
          }}
        />
      )}
      {dialog === 'join' && (
        <JoinForm
          close={() => setDialog(undefined)}
          done={(s) => {
            setDialog(undefined);
            setSpaceId(s.id);
            loadList();
          }}
        />
      )}
      {(dialog === 'text' || dialog === 'voice') && space && (
        <ChannelForm
          space={space}
          kind={dialog === 'text' ? 'TEXT' : 'VOICE'}
          close={() => setDialog(undefined)}
          done={(s, c) => {
            setDialog(undefined);
            changed(s);
            setChannelId(c.id);
          }}
        />
      )}
      {editing && space && (
        <EditChannel
          space={space}
          channel={editing}
          close={() => setEditing(undefined)}
          done={(s) => {
            setEditing(undefined);
            changed(s);
          }}
        />
      )}
      {dialog === 'invite' && space && <Invite space={space} close={() => setDialog(undefined)} changed={changed} />}
      {dialog === 'members' && space && <Members space={space} me={me} close={() => setDialog(undefined)} changed={changed} />}
    </>
  );
}
