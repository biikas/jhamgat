import { ReactNode, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import {
  Brush,
  Eraser,
  Hand,
  Highlighter,
  LayoutGrid,
  Minimize,
  MoveUpRight,
  PanelTop,
  PenLine,
  Pointer,
  SmilePlus,
  Square,
  Undo2,
  Users,
  Headphones,
  HeadphoneOff,
  Maximize2,
  Mic,
  MicOff,
  Minimize2,
  MonitorUp,
  MonitorX,
  Phone,
  PhoneOff,
  Settings2,
  Video,
  VideoOff,
  X,
} from 'lucide-react';
import { api, Person } from './api';
import { Avatar } from './thread';
import { toast } from './menu';
import { audioContext, CallData, CallInfo, declineCall, DirectCall, LocalMedia, micMeter, Peer, RoomCall, RoomPerson } from './rtc';
import { COLORS, InkBoard, InkMsg, Pen, Stroke, Tool, TOOLS } from './ink';
import { desktop } from './format';

/**
 * Calls in Jhamgat Desktop: one-to-one voice/video (rings the other person's phone and computers too), group calls
 * in group chats, and voice rooms in Spaces. One call at a time. The call lives here, above every screen, so you can
 * keep chatting while it shrinks to a small bar.
 */

type Active = { kind: 'direct'; call: DirectCall; title: string } | { kind: 'room'; call: RoomCall; title: string; channel?: boolean };
type RoomSummary = { groupId: number; startedAt: string; participants: RoomPerson[] };
type State = {
  active?: Active;
  ringing?: CallInfo;
  rooms: RoomSummary[];
  minimized: boolean;
  tick: number;
  lastEnded?: string;
};

let state: State = { rooms: [], minimized: false, tick: 0 };
const subs = new Set<() => void>();
function set(p: Partial<State>) {
  state = { ...state, ...p, tick: state.tick + 1 };
  subs.forEach((f) => f());
}
const bump = () => set({});
export function useCalls() {
  return useSyncExternalStore(
    (f) => {
      subs.add(f);
      return () => subs.delete(f);
    },
    () => state,
  );
}
export const inCall = () => !!state.active && !(state.active.call as { ended: boolean }).ended;
export const activeRoom = (groupId: number) => state.rooms.find((r) => r.groupId === groupId);

function busy() {
  if (!inCall()) return false;
  toast('You’re already in a call. Hang up first.');
  return true;
}

function failure(e: unknown) {
  const m = e instanceof Error ? e.message : '';
  if (/Permission|NotAllowed|denied/i.test(m)) return 'Jhamgat can’t use your microphone. Allow it in your computer’s privacy settings.';
  if (/NotFound|Requested device/i.test(m)) return 'No microphone found.';
  return m || 'Couldn’t start the call.';
}

export async function startDirect(groupId: number, title: string, video: boolean) {
  if (busy()) return;
  const call = new DirectCall(new LocalMedia(), bump);
  set({ active: { kind: 'direct', call, title }, minimized: false });
  try {
    await call.start(groupId, video);
  } catch (e) {
    call.finish(failure(e));
    toast(failure(e));
  }
}

export async function joinRoom(groupId: number, title: string, video = false, channel = false) {
  if (state.active?.kind === 'room' && state.active.call.groupId === groupId && !state.active.call.ended) {
    set({ minimized: false });
    return;
  }
  if (busy()) return;
  const call = new RoomCall(groupId, new LocalMedia(), bump);
  set({ active: { kind: 'room', call, title, channel }, minimized: false });
  try {
    await call.join(video);
  } catch (e) {
    call.finish(failure(e));
    toast(failure(e));
  }
}

async function answer(info: CallInfo, video: boolean) {
  stopRing();
  const call = new DirectCall(new LocalMedia(), bump);
  set({ ringing: undefined, active: { kind: 'direct', call, title: info.peer.name }, minimized: false });
  try {
    await call.answer(info.id, video);
  } catch (e) {
    call.finish(failure(e));
    toast(failure(e));
  }
}

// ---- ringing ------------------------------------------------------------------------------------------------
let ring: { stop: () => void } | undefined;
function startRing(outgoing = false) {
  if (ring) return;
  try {
    const ctx = audioContext();
    const gain = ctx.createGain();
    gain.gain.value = 0;
    gain.connect(ctx.destination);
    const a = ctx.createOscillator(),
      b = ctx.createOscillator();
    a.frequency.value = outgoing ? 425 : 523.25;
    b.frequency.value = outgoing ? 425 : 659.25;
    a.connect(gain);
    b.connect(gain);
    a.start();
    b.start();
    let on = true;
    const beat = () => {
      const t = ctx.currentTime;
      gain.gain.cancelScheduledValues(t);
      if (outgoing) {
        gain.gain.setValueAtTime(0.05, t);
        gain.gain.setValueAtTime(0, t + 1);
      } else {
        for (let i = 0; i < 2; i++) {
          gain.gain.setValueAtTime(0.07, t + i * 0.45);
          gain.gain.setValueAtTime(0, t + i * 0.45 + 0.3);
        }
      }
    };
    beat();
    const timer = setInterval(() => on && beat(), outgoing ? 3000 : 2400);
    ring = {
      stop: () => {
        on = false;
        clearInterval(timer);
        try {
          a.stop();
          b.stop();
          gain.disconnect();
        } catch {}
      },
    };
  } catch {}
}
function stopRing() {
  ring?.stop();
  ring = undefined;
}

// ---- watching for incoming calls and group calls in progress -------------------------------------------------
let watching = false;
function watch() {
  if (watching) return;
  watching = true;
  const incoming = async () => {
    if (!inCall()) {
      try {
        const c = await api<CallInfo | Record<string, never>>('/calls/incoming');
        const info = 'id' in c ? (c as CallInfo) : undefined;
        if (info?.id !== state.ringing?.id) {
          if (info) {
            startRing();
            if (document.hidden && Notification.permission === 'granted') {
              const n = new Notification('Incoming call', { body: info.peer.name + ' is calling you', tag: 'call-' + info.id, requireInteraction: true });
              n.onclick = () => window.focus();
            }
          } else stopRing();
          set({ ringing: info });
        }
      } catch {}
    }
    setTimeout(incoming, state.ringing ? 2000 : 3000);
  };
  const rooms = async () => {
    try {
      set({ rooms: await api<RoomSummary[]>('/rooms/active') });
    } catch {}
    setTimeout(rooms, 8000);
  };
  incoming();
  rooms();
}

// ---- pieces ---------------------------------------------------------------------------------------------------
const wrapped = new WeakMap<MediaStreamTrack, MediaStream>();
/** The same MediaStream for the same track, so <video> isn't reset on every render. */
function streamOf(t?: MediaStreamTrack) {
  if (!t) return undefined;
  let s = wrapped.get(t);
  if (!s) wrapped.set(t, (s = new MediaStream([t])));
  return s;
}
function VideoView({ stream, mirror, contain }: { stream?: MediaStream; mirror?: boolean; contain?: boolean }) {
  const ref = useRef<HTMLVideoElement>(null);
  useEffect(() => {
    if (ref.current && ref.current.srcObject !== (stream ?? null)) ref.current.srcObject = stream ?? null;
  }, [stream]);
  return <video ref={ref} autoPlay playsInline muted className={(mirror ? 'mirror ' : '') + (contain ? 'contain' : '')} />;
}

function RemoteAudio({ stream, deafened, sink }: { stream?: MediaStream; deafened: boolean; sink: string }) {
  const ref = useRef<HTMLAudioElement>(null);
  useEffect(() => {
    if (ref.current && ref.current.srcObject !== (stream ?? null)) {
      ref.current.srcObject = stream ?? null;
      ref.current.play().catch(() => {});
    }
  }, [stream]);
  useEffect(() => {
    const el = ref.current as (HTMLAudioElement & { setSinkId?: (id: string) => Promise<void> }) | null;
    if (el?.setSinkId && sink) el.setSinkId(sink).catch(() => {});
  }, [sink]);
  return <audio ref={ref} autoPlay muted={deafened} />;
}

type Tile = {
  key: string;
  person: Person;
  me: boolean;
  muted: boolean;
  camera?: MediaStream;
  screen?: MediaStream;
  audio?: MediaStream;
  speaking: boolean;
  connecting: boolean;
};

function useLevels(active?: Active) {
  const [levels, setLevels] = useState<Record<string, number>>({});
  useEffect(() => {
    if (!active) return;
    let meter: (() => number) | undefined,
      micTrack: MediaStreamTrack | undefined;
    const timer = setInterval(() => {
      const out: Record<string, number> = {};
      const local = active.call.local;
      if (local.mic && local.mic !== micTrack) {
        micTrack = local.mic;
        try {
          meter = micMeter(local.mic);
        } catch {}
      }
      out.me = local.muted ? 0 : meter?.() || 0;
      const peers: [string, Peer | undefined][] =
        active.kind === 'direct' ? [['peer', active.call.peer]] : [...active.call.peers].map(([id, p]) => [String(id), p]);
      for (const [k, p] of peers) out[k] = p?.measure() || 0;
      setLevels(out);
    }, 160);
    return () => clearInterval(timer);
  }, [active]);
  return levels;
}

function elapsed(from?: string) {
  if (!from) return '';
  const s = Math.max(0, Math.floor((Date.now() - new Date(from).getTime()) / 1000));
  const h = Math.floor(s / 3600),
    m = Math.floor((s % 3600) / 60),
    sec = s % 60;
  return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(sec).padStart(2, '0');
}

function Devices({ close, sink, setSink, active }: { close: () => void; sink: string; setSink: (s: string) => void; active: Active }) {
  const [list, setList] = useState<MediaDeviceInfo[]>([]);
  useEffect(() => {
    navigator.mediaDevices.enumerateDevices().then(setList).catch(() => {});
  }, []);
  const local = active.call.local;
  const pick = async (kind: 'mic' | 'camera', id: string) => {
    try {
      if (kind === 'mic') await local.startMic(id);
      else await local.startCamera(id);
      await active.call.sync();
    } catch {
      toast('Couldn’t switch to that device.');
    }
  };
  const group = (kind: MediaDeviceKind) => list.filter((d) => d.kind === kind && d.deviceId);
  const current = (t?: MediaStreamTrack) => t?.getSettings().deviceId;
  return (
    <div className="call-devices" role="dialog" aria-label="Devices">
      <header>
        <b>Devices</b>
        <button aria-label="Close" onClick={close}>
          <X />
        </button>
      </header>
      <label>
        Microphone
        <select value={current(local.mic) || ''} onChange={(e) => pick('mic', e.target.value)}>
          {group('audioinput').map((d) => (
            <option key={d.deviceId} value={d.deviceId}>
              {d.label || 'Microphone'}
            </option>
          ))}
        </select>
      </label>
      <label>
        Speaker
        <select value={sink} onChange={(e) => setSink(e.target.value)}>
          <option value="">System default</option>
          {group('audiooutput').map((d) => (
            <option key={d.deviceId} value={d.deviceId}>
              {d.label || 'Speaker'}
            </option>
          ))}
        </select>
      </label>
      <label>
        Camera
        <select value={current(local.camera) || ''} disabled={!local.camera} onChange={(e) => pick('camera', e.target.value)}>
          {!local.camera && <option value="">Turn the camera on first</option>}
          {group('videoinput').map((d) => (
            <option key={d.deviceId} value={d.deviceId}>
              {d.label || 'Camera'}
            </option>
          ))}
        </select>
      </label>
    </div>
  );
}

// ---- drawing on the presenter's real screen (Jhamgat Desktop) -------------------------------------------------
const bff = (path: string, body?: unknown) =>
  fetch('/bff/' + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body ?? {}) }).then((r) => r.ok);

const REACTIONS = ['👍', '👏', '😂', '❤️', '🎉', '😮', '🙏', '🔥'];
type Float = { id: number; uid: string; e: string; left: number };

function useKeys(map: Record<string, () => void>, on: boolean) {
  const ref = useRef(map);
  ref.current = map;
  useEffect(() => {
    if (!on) return;
    const f = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement;
      if (e.metaKey || e.ctrlKey || e.altKey || /INPUT|TEXTAREA|SELECT/.test(t.tagName) || t.isContentEditable) return;
      const k = e.key === 'Escape' ? 'Escape' : e.key.toLowerCase();
      if (ref.current[k]) {
        e.preventDefault();
        ref.current[k]();
      }
    };
    addEventListener('keydown', f);
    return () => removeEventListener('keydown', f);
  }, [on]);
}

/** The ink canvas over a shared screen; matches the video's picture exactly (object-fit: contain). */
function InkLayer({
  board,
  video,
  pen,
  drawing,
  only,
  version,
}: {
  board: InkBoard;
  video: HTMLVideoElement | null;
  pen: Pen;
  drawing: boolean;
  only?: (s: Stroke) => boolean;
  version: number;
}) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const box = useRef({ x: 0, y: 0, w: 1, h: 1 });
  const onlyRef = useRef(only);
  onlyRef.current = only;
  useEffect(() => {
    let raf = 0,
      last = -1,
      lastSize = '';
    const frame = () => {
      raf = requestAnimationFrame(frame);
      const c = canvas.current,
        v = video;
      if (!c || !v) return;
      const parent = c.parentElement!.getBoundingClientRect();
      const vw = v.videoWidth || 16,
        vh = v.videoHeight || 9;
      const s = Math.min(parent.width / vw, parent.height / vh);
      const w = vw * s,
        h = vh * s,
        x = (parent.width - w) / 2,
        y = (parent.height - h) / 2;
      const size = [x, y, w, h].map(Math.round).join();
      const dpr = devicePixelRatio || 1;
      if (size !== lastSize) {
        lastSize = size;
        box.current = { x, y, w, h };
        Object.assign(c.style, { left: x + 'px', top: y + 'px', width: w + 'px', height: h + 'px' });
        c.width = Math.round(w * dpr);
        c.height = Math.round(h * dpr);
        last = -1;
      }
      if (last === board.version && !board.busy) return;
      last = board.version;
      const ctx = c.getContext('2d')!;
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      ctx.clearRect(0, 0, w, h);
      board.draw(ctx, w, h, onlyRef.current);
    };
    frame();
    return () => cancelAnimationFrame(raf);
  }, [board, video]);
  useEffect(() => () => pen.stop(), [pen]);
  const at = (e: React.PointerEvent) => {
    const r = canvas.current!.getBoundingClientRect();
    return [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height] as const;
  };
  void version;
  return (
    <canvas
      ref={canvas}
      className={'ink' + (drawing ? ' drawing' : '')}
      onPointerDown={(e) => {
        if (!drawing) return;
        try {
          (e.target as HTMLElement).setPointerCapture(e.pointerId);
        } catch {}
        pen.down(...at(e));
      }}
      onPointerMove={(e) => drawing && pen.move(...at(e))}
      onPointerUp={() => drawing && pen.up()}
      onPointerLeave={() => drawing && pen.leave()}
    />
  );
}

const TOOL_ICON: Record<Tool, ReactNode> = {
  pen: <PenLine />,
  highlighter: <Highlighter />,
  arrow: <MoveUpRight />,
  rect: <Square />,
  laser: <Pointer />,
};
const TOOL_NAME: Record<Tool, string> = { pen: 'Pen', highlighter: 'Highlighter', arrow: 'Arrow', rect: 'Box', laser: 'Laser pointer' };

function InkTools({
  tool,
  setTool,
  color,
  setColor,
  undo,
  clear,
  close,
  canClearAll,
}: {
  tool: Tool;
  setTool: (t: Tool) => void;
  color: string;
  setColor: (c: string) => void;
  undo: () => void;
  clear: () => void;
  close: () => void;
  canClearAll: boolean;
}) {
  return (
    <div className="ink-tools" role="toolbar" aria-label="Drawing tools">
      {TOOLS.map((t) => (
        <button key={t} className={tool === t ? 'on' : ''} title={TOOL_NAME[t]} aria-label={TOOL_NAME[t]} onClick={() => setTool(t)}>
          {TOOL_ICON[t]}
        </button>
      ))}
      <span className="sep" />
      {COLORS.map((c) => (
        <button key={c} className={'swatch' + (color === c ? ' on' : '')} style={{ background: c }} aria-label={'Colour ' + c} onClick={() => setColor(c)} />
      ))}
      <span className="sep" />
      <button title="Undo" aria-label="Undo" onClick={undo}>
        <Undo2 />
      </button>
      <button title={canClearAll ? 'Clear all drawings' : 'Clear my drawings'} aria-label="Clear" onClick={clear}>
        <Eraser />
      </button>
      <button className="done" onClick={close}>
        Done
      </button>
    </div>
  );
}

function Stage({ active, me }: { active: Active; me?: Person }) {
  const s = useCalls();
  const [full, setFull] = useState(false),
    [panel, setPanel] = useState<'' | 'devices' | 'people' | 'react'>(''),
    [sink, setSink] = useState(() => localStorage.getItem('jw-speaker') || ''),
    [focus, setFocus] = useState<string>(),
    [layout, setLayout] = useState<'grid' | 'speaker'>(() => (localStorage.getItem('jw-call-layout') as 'grid' | 'speaker') || 'grid'),
    [drawing, setDrawing] = useState(false),
    [tool, setTool] = useState<Tool>('pen'),
    [color, setColor] = useState(COLORS[0]),
    [floats, setFloats] = useState<Float[]>([]),
    [hands, setHands] = useState<string[]>([]),
    [burnBy, setBurnBy] = useState(''),
    [onScreen, setOnScreen] = useState(false),
    [inkVersion, setInkVersion] = useState(0),
    [screenVideo, setScreenVideo] = useState<HTMLVideoElement | null>(null);
  const box = useRef<HTMLElement>(null);
  const board = useMemo(() => new InkBoard(), [active]);
  const levels = useLevels(active);
  const [, now] = useState(0);
  useEffect(() => {
    const t = setInterval(() => now((n) => n + 1), 1000);
    return () => clearInterval(t);
  }, []);
  useEffect(() => {
    const f = () => setFull(!!document.fullscreenElement);
    document.addEventListener('fullscreenchange', f);
    return () => document.removeEventListener('fullscreenchange', f);
  }, []);
  useEffect(() => {
    localStorage.setItem('jw-speaker', sink);
  }, [sink]);
  useEffect(() => {
    localStorage.setItem('jw-call-layout', layout);
  }, [layout]);

  const call = active.call;
  const local = call.local;
  const ended = call.ended;
  const myself: Person = me || { id: 0, name: 'You' };
  const myUid = String(active.kind === 'room' && call instanceof RoomCall && call.me ? call.me : myself.id);
  const myName = (myself.name || 'You').split(' ')[0];

  // ---- messages from the others: reactions, hands, drawings
  const inkOut = useRef<(m: InkMsg) => void>(() => {});
  const apply = (m: InkMsg, fromOverlay = false) => {
    board.apply(m);
    setInkVersion((v) => v + 1);
    if (onScreenRef.current && !fromOverlay) bff('ink/push', m);
  };
  const onScreenRef = useRef(false);
  onScreenRef.current = onScreen;
  const nameOf = (uid: string) => {
    if (active.kind === 'direct') return active.call.info?.peer.name.split(' ')[0] || '';
    return active.call.people.find((p) => String(p.user.id) === uid)?.user.name.split(' ')[0] || '';
  };
  const floatUp = (uid: string, e: string) => {
    const id = Math.random();
    setFloats((f) => [...f.slice(-14), { id, uid, e, left: 10 + Math.random() * 80 }]);
    setTimeout(() => setFloats((f) => f.filter((x) => x.id !== id)), 3200);
  };
  useEffect(() => {
    call.onData = (m: CallData) => {
      const uid = String(m.by || '');
      if (m.t === 'react' && typeof m.e === 'string' && REACTIONS.includes(m.e)) floatUp(uid, m.e);
      else if (m.t === 'hand') {
        setHands((h) => (m.on ? (h.includes(uid) ? h : [...h, uid]) : h.filter((x) => x !== uid)));
        if (m.on) toast('✋ ' + (nameOf(uid) || 'Someone') + ' raised their hand');
      } else if (m.t === 'burn') setBurnBy(m.on ? uid : '');
      else if (m.t === 'ink' || m.t === 'undo' || m.t === 'clear') {
        if (m.t === 'ink') (m as InkMsg & { by: string }).by = uid; // nobody draws in someone else's name
        apply(m as InkMsg);
      }
    };
    return () => {
      call.onData = undefined;
    };
  }, [call]);
  const send = (m: CallData) => call.send({ ...m, by: myUid });
  inkOut.current = (m: InkMsg) => {
    apply(m);
    send(m as unknown as CallData);
  };
  const pen = useMemo(() => new Pen(() => ({ by: myUid, name: myName, tool: toolRef.current, color: colorRef.current }), (m) => inkOut.current(m)), [myUid]);
  const toolRef = useRef(tool),
    colorRef = useRef(color);
  toolRef.current = tool;
  colorRef.current = color;

  // ---- tiles
  const tiles: Tile[] = [];
  const meTile: Tile = {
    key: 'me',
    person: myself,
    me: true,
    muted: local.muted,
    camera: streamOf(local.camera),
    screen: streamOf(local.screen),
    speaking: (levels.me || 0) > 0.04,
    connecting: false,
  };
  let status = '';
  let since: string | undefined;
  let canVideo = true;
  if (active.kind === 'direct') {
    const c = active.call;
    const info = c.info;
    const peer = c.peer;
    const connected = peer?.state === 'connected';
    canVideo = !peer || peer.canVideo;
    status = ended
      ? c.reason
      : !info
        ? 'Starting…'
        : info.status === 'RINGING'
          ? info.outgoing
            ? 'Ringing…'
            : 'Connecting…'
          : connected
            ? ''
            : peer?.state === 'failed'
              ? 'Can’t connect. One of you may be behind a strict network.'
              : 'Connecting…';
    since = connected ? info?.answeredAt : undefined;
    if (info?.peer)
      tiles.push({
        key: 'peer',
        person: info.peer,
        me: false,
        muted: false,
        camera: peer?.live.camera ? peer.streams.camera : undefined,
        screen: peer?.live.screen ? peer.streams.screen : undefined,
        audio: peer?.streams.audio,
        speaking: (levels.peer || 0) > 0.04,
        connecting: !connected,
      });
  } else {
    const c = active.call;
    since = c.startedAt;
    status = ended ? c.reason : !c.sid ? 'Joining…' : c.people.length <= 1 ? 'Waiting for others to join…' : '';
    for (const p of c.people) {
      if (p.user.id === c.me) {
        meTile.person = p.user;
        continue;
      }
      const peer = c.peers.get(p.user.id);
      tiles.push({
        key: String(p.user.id),
        person: p.user,
        me: false,
        muted: p.muted,
        camera: p.video && peer?.streams.camera ? peer.streams.camera : undefined,
        screen: p.screen && peer?.streams.screen ? peer.streams.screen : undefined,
        audio: peer?.streams.audio,
        speaking: (levels[String(p.user.id)] || 0) > 0.04,
        connecting: !peer || peer.state !== 'connected',
      });
    }
  }
  const uidOf = (t: Tile) => (t.me ? myUid : String(t.person.id));
  const everyone = [meTile, ...tiles];
  const sharing = everyone.filter((t) => t.screen);
  const big = sharing.find((t) => t.key === focus) || sharing.find((t) => !t.me) || sharing[0];
  const bigUid = big ? uidOf(big) : '';
  const deafened = active.kind === 'room' && active.call.deafened;
  const oneToOne = active.kind === 'direct';
  const speaker = !big && layout === 'speaker' ? tiles.find((t) => t.speaking) || tiles.find((t) => t.camera) || tiles[0] : undefined;
  const iPresent = !!local.screen;

  // A new screen on the big view: start with a clean page.
  const lastBig = useRef('');
  useEffect(() => {
    if (lastBig.current !== bigUid) {
      lastBig.current = bigUid;
      board.strokes.clear();
      board.version++;
      setInkVersion((v) => v + 1);
      if (!bigUid) setDrawing(false);
    }
  }, [bigUid]);
  // Stop drawing on my real screen when I stop sharing.
  useEffect(() => {
    if (!iPresent && onScreen) closeOnScreen();
  }, [iPresent]);
  useEffect(() => {
    if (!desktop) return;
    const local = (e: Event) => {
      const m = (e as CustomEvent).detail as InkMsg;
      if (m?.t === 'ink') (m as { by: string }).by = myUid;
      apply(m, true);
      send(m as unknown as CallData);
    };
    const stop = () => closeOnScreen(false);
    addEventListener('ink-local', local);
    addEventListener('ink-closed', stop);
    return () => {
      removeEventListener('ink-local', local);
      removeEventListener('ink-closed', stop);
    };
  }, [myUid]);
  async function openOnScreen() {
    const st = local.screen?.getSettings() || {};
    const ok = await bff('ink/open', { width: st.width, height: st.height, name: myName }).catch(() => false);
    if (!ok) return toast('Couldn’t open drawing on your screen.');
    setOnScreen(true);
    setDrawing(false);
    send({ t: 'burn', on: true });
    setBurnBy(myUid);
    for (const st of board.strokes.values())
      bff('ink/push', { t: 'ink', id: st.id, by: st.by, name: st.name, tool: st.tool, color: st.color, pts: st.pts, end: st.done });
  }
  function closeOnScreen(tell = true) {
    setOnScreen(false);
    if (tell) bff('ink/close');
    send({ t: 'burn', on: false });
    setBurnBy('');
  }
  // When the presenter draws on their real screen, the video already shows the finished drawings: only show my
  // stroke while I'm drawing it, so nothing appears twice.
  const only = burnBy && burnBy === bigUid ? (st: Stroke) => st.by === myUid && !st.done && st.tool !== 'laser' : undefined;

  // ---- controls
  const toggleMic = async () => {
    if (!local.mic) {
      try {
        await local.startMic();
      } catch (e) {
        return toast(failure(e));
      }
    }
    local.setMuted(!local.muted);
    await call.sync();
  };
  const toggleCamera = async () => {
    if (!canVideo) return toast('Video works between computers. The other person is on the phone app.');
    try {
      if (local.camera) local.stopCamera();
      else await local.startCamera();
      await call.sync();
    } catch {
      toast('Jhamgat can’t use your camera. Allow it in your computer’s privacy settings.');
    }
  };
  const toggleScreen = async () => {
    if (!canVideo) return toast('Screen sharing works between computers. The other person is on the phone app.');
    try {
      if (local.screen) local.stopScreen();
      else {
        await local.startScreen();
        toast('You’re sharing your screen. Everyone in the call can see it.');
      }
      await call.sync();
    } catch (e) {
      const m = String(e);
      if (/NotAllowed|Permission/i.test(m) && !/AbortError/.test(m) && /mac/i.test(navigator.userAgent) && !desktop)
        toast('Allow screen recording for your browser in System Settings → Privacy & Security, then try again.');
      else if (!/NotAllowed|Permission denied|AbortError/i.test(m)) toast('Couldn’t share your screen.');
    }
  };
  const raised = hands.includes(myUid);
  const toggleHand = () => {
    const on = !raised;
    setHands((h) => (on ? [...h, myUid] : h.filter((x) => x !== myUid)));
    send({ t: 'hand', on });
  };
  const react = (e: string) => {
    floatUp(myUid, e);
    send({ t: 'react', e });
    setPanel('');
  };
  const hangUp = () => {
    const took = elapsed(since);
    if (onScreen) closeOnScreen();
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    if (active.kind === 'direct') active.call.hangup();
    else active.call.leave();
    // Hanging up closes the call screen at once.
    set({ active: undefined, minimized: false, lastEnded: active.title });
    toast((active.kind === 'room' ? 'You left the call' : 'Call ended') + (took ? ' · ' + took : ''));
  };
  // The screen track can end from the OS ("Stop sharing"): tell the others.
  useEffect(() => local.on(() => call.sync()), [local, call]);
  // The other side ended it: show why for a moment, then close by itself.
  useEffect(() => {
    if (!ended) return;
    if (onScreenRef.current) closeOnScreen();
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    const t = setTimeout(() => {
      if (state.active === active) set({ active: undefined, minimized: false });
    }, 2600);
    return () => clearTimeout(t);
  }, [ended]);

  useKeys(
    {
      m: toggleMic,
      v: toggleCamera,
      s: toggleScreen,
      h: toggleHand,
      Escape: () => (drawing ? setDrawing(false) : panel ? setPanel('') : full ? document.exitFullscreen() : set({ minimized: true })),
    },
    !s.minimized && !ended,
  );

  if (s.minimized && !ended)
    return (
      <div className="call-pill" role="region" aria-label="Call in progress">
        <button className="call-pill-open" onClick={() => set({ minimized: false })} title="Back to the call">
          <span className="live-dot" />
          <span>
            <b>{active.title}</b>
            <small>{status || elapsed(since) || 'In call'}</small>
          </span>
        </button>
        <button className={local.muted ? 'off' : ''} aria-label={local.muted ? 'Unmute' : 'Mute'} title={local.muted ? 'Unmute' : 'Mute'} onClick={toggleMic}>
          {local.muted ? <MicOff /> : <Mic />}
        </button>
        <button className="hang" aria-label={oneToOne ? 'End call' : 'Leave call'} title={oneToOne ? 'End call' : 'Leave call'} onClick={hangUp}>
          <PhoneOff />
        </button>
        {tiles.map((t) => (
          <RemoteAudio key={t.key} stream={t.audio} deafened={deafened} sink={sink} />
        ))}
      </div>
    );

  const bubble = (t: Tile) =>
    floats
      .filter((f) => f.uid === uidOf(t))
      .map((f) => (
        <span key={f.id} className="float" style={{ left: f.left + '%' }}>
          {f.e}
        </span>
      ));
  const tile = (t: Tile, size: 'big' | 'small' | 'pip' = 'big') => (
    <div
      key={t.key + size}
      className={
        'call-tile ' + size + (t.speaking && !t.muted ? ' speaking' : '') + (t.connecting ? ' waiting' : '') + (t.camera ? ' has-video' : '')
      }
      onDoubleClick={() => (t.screen ? setFocus(t.key) : undefined)}
    >
      {t.camera ? (
        <VideoView stream={t.camera} mirror={t.me} />
      ) : (
        <span className="face">
          <Avatar person={t.person} size={size === 'big' ? 96 : size === 'pip' ? 48 : 40} />
          {size === 'big' && t.connecting && !t.me && <small>{oneToOne ? status || 'Connecting…' : 'Connecting…'}</small>}
        </span>
      )}
      <span className="who">
        {hands.includes(uidOf(t)) && <span className="hand">✋</span>}
        {t.muted && <MicOff />}
        {t.me ? 'You' : t.person.name.split(' ')[0]}
      </span>
      {bubble(t)}
    </div>
  );

  // 1:1 calls: the other person fills the screen, you're a small picture in the corner (like a phone call).
  const main = big ? (
    <div className="call-present">
      <div className={'call-screen' + (drawing ? ' drawing' : '')}>
        <ScreenVideo stream={big.screen!} setEl={setScreenVideo} />
        <InkLayer board={board} video={screenVideo} pen={pen} drawing={drawing} only={only} version={inkVersion} />
        <span className="who">
          <MonitorUp /> {big.me ? 'You’re presenting' : big.person.name.split(' ')[0] + ' is presenting'}
          {burnBy === bigUid && <i> · drawing on screen</i>}
        </span>
        {drawing && (
          <InkTools
            tool={tool}
            setTool={setTool}
            color={color}
            setColor={setColor}
            canClearAll={big.me}
            undo={() => {
              const last = board.lastOf(myUid);
              if (last) inkOut.current({ t: 'undo', id: last.id });
            }}
            clear={() => inkOut.current({ t: 'clear', by: big.me ? undefined : myUid })}
            close={() => setDrawing(false)}
          />
        )}
      </div>
      <div className="call-strip">{everyone.map((t) => tile(t, 'small'))}</div>
    </div>
  ) : oneToOne && tiles[0] ? (
    <div className="call-one">
      {tile(tiles[0])}
      {(local.camera || !tiles[0].camera) && <div className="call-pip">{tile(meTile, 'pip')}</div>}
    </div>
  ) : speaker ? (
    <div className="call-present">
      <div className="call-speaker">{tile(speaker)}</div>
      <div className="call-strip">{everyone.filter((t) => t !== speaker).map((t) => tile(t, 'small'))}</div>
    </div>
  ) : (
    <div className={'call-grid n' + Math.min(everyone.length, 9)}>{everyone.map((t) => tile(t))}</div>
  );

  const control = (label: string, icon: ReactNode, onClick: () => void, cls = '', key?: string, disabled = false) => (
    <button className={'ctl ' + cls} onClick={onClick} title={label + (key ? ' (' + key + ')' : '')} aria-label={label} disabled={disabled}>
      <span className="ic">{icon}</span>
      <small>{label}</small>
    </button>
  );

  return (
    <section ref={box} className={'call-stage v2' + (big ? ' presenting' : '') + (ended ? ' ended' : '')} role="dialog" aria-label={'Call: ' + active.title}>
      <header>
        <span className="call-title">
          <span className={ended ? 'end-dot' : 'live-dot'} />
          <b>{active.title}</b>
          <small>{status || elapsed(since)}</small>
        </span>
        <span className="grow" />
        {!oneToOne && (
          <button className={'chip' + (panel === 'people' ? ' on' : '')} onClick={() => setPanel(panel === 'people' ? '' : 'people')} title="People in the call">
            <Users /> {everyone.length}
          </button>
        )}
        {!oneToOne && !big && (
          <button
            className="chip"
            onClick={() => setLayout(layout === 'grid' ? 'speaker' : 'grid')}
            title={layout === 'grid' ? 'Speaker view: whoever is talking, big' : 'Grid view: everyone the same size'}
          >
            {layout === 'grid' ? <LayoutGrid /> : <PanelTop />} {layout === 'grid' ? 'Grid' : 'Speaker'}
          </button>
        )}
        <button aria-label="Settings" title="Microphone, speaker and camera" className={panel === 'devices' ? 'on' : ''} onClick={() => setPanel(panel === 'devices' ? '' : 'devices')}>
          <Settings2 />
        </button>
        <button aria-label={full ? 'Exit full screen' : 'Full screen'} title="Full screen" onClick={() => (full ? document.exitFullscreen() : box.current?.requestFullscreen())}>
          {full ? <Minimize /> : <Maximize2 />}
        </button>
        <button aria-label="Minimise call" title="Keep chatting, the call continues (Esc)" onClick={() => set({ minimized: true })}>
          <Minimize2 />
        </button>
      </header>
      {iPresent && !ended && (
        <div className="call-sharing">
          <span className="rec" /> You’re sharing your screen
          {big?.me && !drawing && (
            <button onClick={() => setDrawing(true)}>
              <PenLine /> Annotate
            </button>
          )}
          {desktop && local.screen?.getSettings().displaySurface !== 'window' && (
            <button onClick={() => (onScreen ? closeOnScreen() : openOnScreen())}>
              <Brush /> {onScreen ? 'Stop drawing on screen' : 'Draw on my screen'}
            </button>
          )}
          <button className="stop" onClick={toggleScreen}>
            <MonitorX /> Stop sharing
          </button>
        </div>
      )}
      {panel === 'devices' && <Devices active={active} sink={sink} setSink={setSink} close={() => setPanel('')} />}
      {panel === 'people' && (
        <div className="call-people" role="dialog" aria-label="People in the call">
          <header>
            <b>In the call · {everyone.length}</b>
            <button aria-label="Close" onClick={() => setPanel('')}>
              <X />
            </button>
          </header>
          {everyone.map((t) => (
            <div key={t.key} className="call-person">
              <Avatar person={t.person} size={32} />
              <span>
                {t.me ? myself.name + ' (you)' : t.person.name}
                {t.connecting && !t.me && <small>connecting…</small>}
              </span>
              {hands.includes(uidOf(t)) && <span title="Hand raised">✋</span>}
              {t.screen && <MonitorUp className="dim" />}
              {t.camera ? <Video className="dim" /> : <VideoOff className="dim" />}
              {t.muted ? <MicOff className="red" /> : <Mic className={t.speaking ? 'talk' : 'dim'} />}
            </div>
          ))}
        </div>
      )}
      {main}
      {tiles.map((t) => (
        <RemoteAudio key={t.key} stream={t.audio} deafened={deafened} sink={sink} />
      ))}
      {ended ? (
        <footer className="call-end">
          <PhoneOff />
          <b>{status || 'Call ended'}</b>
          {since && <small>{elapsed(since)}</small>}
          <button className="pill" onClick={() => set({ active: undefined })}>
            Close
          </button>
        </footer>
      ) : (
        <footer>
          {panel === 'react' && (
            <div className="react-pop" role="menu">
              {REACTIONS.map((e) => (
                <button key={e} onClick={() => react(e)} aria-label={'React ' + e}>
                  {e}
                </button>
              ))}
            </div>
          )}
          <div className="ctl-bar">
            {control(local.muted ? 'Unmute' : 'Mute', local.muted ? <MicOff /> : <Mic />, toggleMic, local.muted ? 'off' : '', 'M')}
            {control(local.camera ? 'Stop video' : 'Start video', local.camera ? <Video /> : <VideoOff />, toggleCamera, (local.camera ? 'on' : '') + (canVideo ? '' : ' unavailable'), 'V')}
            {control(local.screen ? 'Stop share' : 'Share screen', local.screen ? <MonitorX /> : <MonitorUp />, toggleScreen, (local.screen ? 'share-on' : '') + (canVideo ? '' : ' unavailable'), 'S')}
            {big && control(drawing ? 'Stop drawing' : 'Annotate', <PenLine />, () => setDrawing(!drawing), drawing ? 'on' : '')}
            {canVideo && control('React', <SmilePlus />, () => setPanel(panel === 'react' ? '' : 'react'), panel === 'react' ? 'on' : '')}
            {!oneToOne && control(raised ? 'Lower hand' : 'Raise hand', <Hand />, toggleHand, raised ? 'on' : '', 'H')}
            {active.kind === 'room' &&
              control(
                deafened ? 'Undeafen' : 'Deafen',
                deafened ? <HeadphoneOff /> : <Headphones />,
                () => {
                  active.call.deafened = !active.call.deafened;
                  active.call.sync();
                },
                deafened ? 'off' : '',
              )}
            <span className="ctl-sep" />
            <button className="end" onClick={hangUp} title={oneToOne ? 'End call' : 'Leave call'}>
              <PhoneOff /> {oneToOne ? 'End' : 'Leave'}
            </button>
          </div>
        </footer>
      )}
    </section>
  );
}

function ScreenVideo({ stream, setEl }: { stream: MediaStream; setEl: (v: HTMLVideoElement | null) => void }) {
  const ref = useRef<HTMLVideoElement>(null);
  useEffect(() => {
    if (ref.current && ref.current.srcObject !== stream) ref.current.srcObject = stream;
    setEl(ref.current);
  }, [stream]);
  return <video ref={ref} autoPlay playsInline muted className="contain" />;
}

function Incoming({ info }: { info: CallInfo }) {
  return (
    <div className="call-incoming" role="alertdialog" aria-label={'Incoming call from ' + info.peer.name}>
      <Avatar person={info.peer} size={64} />
      <span>
        <b>{info.peer.name}</b>
        <small>Jhamgat call</small>
      </span>
      <div>
        <button
          className="round hang"
          aria-label="Decline"
          title="Decline"
          onClick={() => {
            stopRing();
            declineCall(info.id);
            set({ ringing: undefined });
          }}
        >
          <PhoneOff />
        </button>
        <button className="round accept" aria-label="Answer with video" title="Answer with video" onClick={() => answer(info, true)}>
          <Video />
        </button>
        <button className="round accept" aria-label="Answer" title="Answer" onClick={() => answer(info, false)}>
          <Phone />
        </button>
      </div>
    </div>
  );
}

type Source = { id: string; name: string; screen: boolean; thumb: string; icon: string };
function ScreenPicker() {
  const [pick, setPick] = useState<{ sources: Source[]; denied: boolean }>();
  const [tab, setTab] = useState<'screens' | 'windows'>('screens');
  useEffect(() => {
    const on = (e: Event) => {
      setPick((e as CustomEvent).detail);
      setTab('screens');
    };
    window.addEventListener('pick-screen', on);
    return () => window.removeEventListener('pick-screen', on);
  }, []);
  if (!pick) return null;
  const choose = (id: string | null) => {
    setPick(undefined);
    fetch('/bff/screen/choose', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id }) }).catch(() => {});
  };
  const list = pick.sources.filter((s) => (tab === 'screens' ? s.screen : !s.screen));
  return (
    <div className="scrim call-pick-scrim" onClick={() => choose(null)}>
      <section className="call-pick" role="dialog" aria-label="Share your screen" onClick={(e) => e.stopPropagation()} onKeyDown={(e) => e.key === 'Escape' && choose(null)}>
        <header>
          <b>Share your screen</b>
          <button aria-label="Cancel" onClick={() => choose(null)}>
            <X />
          </button>
        </header>
        <div className="mx-tabs" role="tablist">
          <button role="tab" className={tab === 'screens' ? 'on' : ''} onClick={() => setTab('screens')}>
            Entire screen
          </button>
          <button role="tab" className={tab === 'windows' ? 'on' : ''} onClick={() => setTab('windows')}>
            Window
          </button>
        </div>
        {pick.denied && (
          <p className="hint">
            On a Mac, allow Jhamgat in System Settings → Privacy &amp; Security → Screen &amp; System Audio Recording, then
            restart Jhamgat.
          </p>
        )}
        <div className="call-pick-grid">
          {list.map((s) => (
            <button key={s.id} onClick={() => choose(s.id)} title={s.name} autoFocus={s === list[0]}>
              {s.thumb ? <img src={s.thumb} alt="" /> : <span className="blank" />}
              <span>
                {s.icon && <img src={s.icon} alt="" />}
                {s.name}
              </span>
            </button>
          ))}
          {!list.length && <p className="hint">Nothing to share here.</p>}
        </div>
      </section>
    </div>
  );
}

/** Mounted once by the app: incoming calls, the call screen or bar, and the screen picker. */
export function CallLayer({ me, enabled }: { me?: Person; enabled: boolean }) {
  const s = useCalls();
  useEffect(() => {
    if (enabled) watch();
  }, [enabled]);
  // Outgoing ring tone while the other phone rings.
  const outgoing = s.active?.kind === 'direct' && s.active.call.info?.status === 'RINGING' && s.active.call.info.outgoing && !s.active.call.ended;
  useEffect(() => {
    if (outgoing) startRing(true);
    else if (!s.ringing) stopRing();
  }, [outgoing, s.ringing]);
  // Hang up cleanly when the window closes.
  useEffect(() => {
    const bye = () => {
      const a = state.active;
      if (!a || a.call.ended) return;
      if (a.kind === 'direct' && a.call.info) navigator.sendBeacon?.('/api/calls/' + a.call.info.id + '/end');
      if (a.kind === 'room') a.call.leave();
    };
    window.addEventListener('beforeunload', bye);
    return () => window.removeEventListener('beforeunload', bye);
  }, []);
  const ringing = useMemo(() => (s.ringing && !inCall() ? s.ringing : undefined), [s.ringing, s.tick]);
  return (
    <>
      {ringing && <Incoming info={ringing} />}
      {s.active && <Stage active={s.active} me={me} />}
      <ScreenPicker />
    </>
  );
}
