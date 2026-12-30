import { api, Person } from './api';

/**
 * Calls for Jhamgat Desktop.
 * - One-to-one: the phone app's /api/calls signalling (whole SDP, no trickle), so desktop and phone can call each other.
 * - Rooms (group calls and Spaces voice channels): /api/rooms, every person connected to every other (a mesh).
 * Every connection carries three slots from the start: microphone, camera and screen. Turning the camera or screen
 * sharing on or off swaps the track in its slot (replaceTrack), so nothing has to be renegotiated mid-call.
 */

export type Slot = 'audio' | 'camera' | 'screen';
const SLOTS: Slot[] = ['audio', 'camera', 'screen'];
type Ice = { iceServers: RTCIceServer[] };
/** Small messages between the computers in a call: reactions, raised hands, drawings on a shared screen. */
export type CallData = { t: string; by?: string; [k: string]: unknown };
type DataHandler = (m: CallData) => void;

export class LocalMedia {
  mic?: MediaStreamTrack;
  camera?: MediaStreamTrack;
  screen?: MediaStreamTrack;
  muted = false;
  private listeners = new Set<() => void>();
  on(fn: () => void) {
    this.listeners.add(fn);
    return () => {
      this.listeners.delete(fn);
    };
  }
  changed() {
    this.listeners.forEach((f) => f());
  }
  async startMic(deviceId?: string) {
    const s = await navigator.mediaDevices.getUserMedia({
      audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true, ...(deviceId ? { deviceId: { exact: deviceId } } : {}) },
      video: false,
    });
    this.mic?.stop();
    this.mic = s.getAudioTracks()[0];
    this.mic.enabled = !this.muted;
    this.changed();
    return this.mic;
  }
  setMuted(m: boolean) {
    this.muted = m;
    if (this.mic) this.mic.enabled = !m;
    this.changed();
  }
  async startCamera(deviceId?: string) {
    const s = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: { width: { ideal: 1280 }, height: { ideal: 720 }, frameRate: { ideal: 24, max: 30 }, ...(deviceId ? { deviceId: { exact: deviceId } } : {}) },
    });
    this.camera?.stop();
    this.camera = s.getVideoTracks()[0];
    this.camera.contentHint = 'motion';
    this.changed();
    return this.camera;
  }
  stopCamera() {
    this.camera?.stop();
    this.camera = undefined;
    this.changed();
  }
  async startScreen() {
    const s = await navigator.mediaDevices.getDisplayMedia({ video: { frameRate: { ideal: 15, max: 30 } }, audio: false });
    this.screen?.stop();
    this.screen = s.getVideoTracks()[0];
    this.screen.contentHint = 'detail';
    this.screen.addEventListener('ended', () => {
      this.screen = undefined;
      this.changed();
    });
    this.changed();
    return this.screen;
  }
  stopScreen() {
    this.screen?.stop();
    this.screen = undefined;
    this.changed();
  }
  track(slot: Slot) {
    return slot === 'audio' ? this.mic : slot === 'camera' ? this.camera : this.screen;
  }
  stop() {
    this.mic?.stop();
    this.camera?.stop();
    this.screen?.stop();
    this.mic = this.camera = this.screen = undefined;
  }
}

/** The whole description once ICE gathering is done (or after a few seconds with what was found). */
async function gathered(pc: RTCPeerConnection, ms = 3500): Promise<string> {
  if (pc.iceGatheringState !== 'complete') {
    await new Promise<void>((done) => {
      const t = setTimeout(done, ms);
      pc.addEventListener('icegatheringstatechange', () => {
        if (pc.iceGatheringState === 'complete') {
          clearTimeout(t);
          done();
        }
      });
    });
  }
  return pc.localDescription!.sdp;
}

const BITRATE: Record<Slot, number> = { audio: 64_000, camera: 700_000, screen: 1_800_000 };

/** One connection to one other person. */
export class Peer {
  pc: RTCPeerConnection;
  streams: Partial<Record<Slot, MediaStream>> = {};
  live: Partial<Record<Slot, boolean>> = {};
  level = 0;
  dc?: RTCDataChannel;
  private analyser?: AnalyserNode;
  constructor(
    ice: Ice,
    private local: LocalMedia,
    private onChange: () => void,
    onData?: DataHandler,
    data = true,
  ) {
    this.pc = new RTCPeerConnection({ iceServers: ice.iceServers, bundlePolicy: 'max-bundle' });
    // Both sides open the same pre-agreed channel (id 0), so no extra signalling. Not with a phone's voice-only call.
    if (data) {
      try {
        this.dc = this.pc.createDataChannel('jhamgat', { negotiated: true, id: 0, ordered: true });
        this.dc.onmessage = (e) => {
          try {
            const m = JSON.parse(String(e.data));
            if (m && typeof m.t === 'string') onData?.(m);
          } catch {}
        };
      } catch {}
    }
    this.pc.addEventListener('track', (e) => {
      const i = this.pc.getTransceivers().indexOf(e.transceiver);
      const slot = SLOTS[i] ?? (e.track.kind === 'audio' ? 'audio' : 'camera');
      this.streams[slot] = new MediaStream([e.track]);
      this.live[slot] = !e.track.muted;
      e.track.addEventListener('mute', () => ((this.live[slot] = false), this.onChange()));
      e.track.addEventListener('unmute', () => ((this.live[slot] = true), this.onChange()));
      if (slot === 'audio') this.listen(this.streams.audio!);
      this.onChange();
    });
    this.pc.addEventListener('connectionstatechange', () => this.onChange());
  }
  get state() {
    return this.pc.connectionState;
  }
  send(m: CallData) {
    if (this.dc?.readyState === 'open') {
      try {
        this.dc.send(JSON.stringify(m));
      } catch {}
    }
  }
  /** Can this connection carry camera and screen? Not when a phone started a voice-only call. */
  get canVideo() {
    return this.pc.getTransceivers().length >= 3;
  }
  private listen(stream: MediaStream) {
    try {
      const ctx = audioContext();
      const src = ctx.createMediaStreamSource(stream);
      this.analyser = ctx.createAnalyser();
      this.analyser.fftSize = 512;
      src.connect(this.analyser);
    } catch {}
  }
  measure() {
    if (!this.analyser) return 0;
    const data = new Uint8Array(this.analyser.fftSize);
    this.analyser.getByteTimeDomainData(data);
    let sum = 0;
    for (const v of data) sum += (v - 128) * (v - 128);
    this.level = Math.sqrt(sum / data.length) / 128;
    return this.level;
  }
  private async limit() {
    this.pc.getTransceivers().forEach((t, i) => {
      const slot = SLOTS[i];
      if (!slot || !t.sender) return;
      const p = t.sender.getParameters();
      if (!p.encodings?.length) return;
      p.encodings[0].maxBitrate = BITRATE[slot];
      t.sender.setParameters(p).catch(() => {});
    });
  }
  /** Start: three slots, whatever is on now. */
  async offer(audioOnly = false) {
    for (const slot of audioOnly ? (['audio'] as Slot[]) : SLOTS) {
      const kind = slot === 'audio' ? 'audio' : 'video';
      this.pc.addTransceiver(this.local.track(slot) ?? kind, { direction: 'sendrecv' });
    }
    await this.pc.setLocalDescription(await this.pc.createOffer());
    return gathered(this.pc);
  }
  async answer(offer: string) {
    await this.pc.setRemoteDescription({ type: 'offer', sdp: offer });
    const ts = this.pc.getTransceivers();
    for (let i = 0; i < ts.length; i++) {
      const slot = SLOTS[i];
      if (!slot) continue;
      ts[i].direction = 'sendrecv';
      await ts[i].sender.replaceTrack(this.local.track(slot) ?? null);
    }
    await this.pc.setLocalDescription(await this.pc.createAnswer());
    const sdp = await gathered(this.pc);
    this.limit();
    return sdp;
  }
  async accept(answer: string) {
    if (this.pc.signalingState !== 'have-local-offer') return;
    await this.pc.setRemoteDescription({ type: 'answer', sdp: answer });
    this.limit();
  }
  /** Put the current mic/camera/screen tracks in their slots. */
  async sync() {
    const ts = this.pc.getTransceivers();
    for (let i = 0; i < ts.length; i++) {
      const slot = SLOTS[i];
      if (!slot || ts[i].currentDirection === 'stopped') continue;
      const want = this.local.track(slot) ?? null;
      if (ts[i].sender.track !== want) await ts[i].sender.replaceTrack(want).catch(() => {});
    }
  }
  close() {
    try {
      this.pc.close();
    } catch {}
  }
}

let ctx: AudioContext | undefined;
export function audioContext() {
  if (!ctx || ctx.state === 'closed') ctx = new AudioContext();
  if (ctx.state === 'suspended') ctx.resume().catch(() => {});
  return ctx;
}

/** How loud the microphone is right now (0..1), for the "speaking" ring on your own tile. */
export function micMeter(track: MediaStreamTrack) {
  const c = audioContext();
  const a = c.createAnalyser();
  a.fftSize = 512;
  c.createMediaStreamSource(new MediaStream([track])).connect(a);
  const data = new Uint8Array(a.fftSize);
  return () => {
    a.getByteTimeDomainData(data);
    let sum = 0;
    for (const v of data) sum += (v - 128) * (v - 128);
    return Math.sqrt(sum / data.length) / 128;
  };
}

// ------------------------------------------------------------------ one-to-one calls (phone compatible)

export type CallInfo = {
  id: number;
  groupId: number;
  status: 'RINGING' | 'ACCEPTED' | 'ENDED' | 'DECLINED' | 'CANCELLED' | 'MISSED';
  outgoing: boolean;
  peer: Person;
  offer?: string;
  answer?: string;
  answeredAt?: string;
};

export class DirectCall {
  peer?: Peer;
  onData?: DataHandler;
  send(m: CallData) {
    this.peer?.send(m);
  }
  info?: CallInfo;
  ended = false;
  reason = '';
  private timer?: ReturnType<typeof setInterval>;
  constructor(
    public local: LocalMedia,
    private onChange: () => void,
  ) {}
  async start(groupId: number, video: boolean) {
    await this.local.startMic();
    if (video) await this.local.startCamera().catch(() => {});
    const ice = await api<Ice>('/calls/ice');
    this.peer = new Peer(ice, this.local, this.onChange, (m) => this.onData?.(m));
    const offer = await this.peer.offer();
    if (this.ended) return;
    this.info = await api<CallInfo>('/calls', { groupId, offer });
    this.onChange();
    this.poll(1000);
  }
  async answer(id: number, video: boolean) {
    const info = await api<CallInfo>('/calls/' + id);
    if (info.status !== 'RINGING' || !info.offer) throw Error('This call has ended.');
    this.info = info;
    await this.local.startMic();
    if (video) await this.local.startCamera().catch(() => {});
    const ice = await api<Ice>('/calls/ice');
    // A voice-only offer comes from the phone app: no data channel, no video slots.
    const rich = /m=video/.test(info.offer);
    this.peer = new Peer(ice, this.local, this.onChange, (m) => this.onData?.(m), rich && /m=application/.test(info.offer));
    const answer = await this.peer.answer(info.offer);
    this.info = await api<CallInfo>('/calls/' + id + '/answer', { answer });
    this.onChange();
    this.poll(2000);
  }
  private poll(ms: number) {
    clearInterval(this.timer);
    this.timer = setInterval(async () => {
      if (!this.info || this.ended) return;
      try {
        const c = await api<CallInfo>('/calls/' + this.info.id);
        const was = this.info.status;
        this.info = c;
        if (c.status === 'ACCEPTED' && c.answer && this.peer?.pc.signalingState === 'have-local-offer') {
          await this.peer.accept(c.answer);
          this.poll(2000);
        }
        if (c.status !== 'RINGING' && c.status !== 'ACCEPTED') {
          this.finish(c.status === 'DECLINED' ? 'Declined' : c.status === 'MISSED' ? 'No answer' : c.status === 'CANCELLED' ? 'Cancelled' : 'Call ended');
        } else if (was !== c.status) this.onChange();
      } catch {}
    }, ms);
  }
  async sync() {
    if (this.ended) return;
    await this.peer?.sync();
    this.onChange();
  }
  async hangup() {
    const id = this.info?.id;
    this.finish('Call ended');
    if (id) await api('/calls/' + id + '/end', {}).catch(() => {});
  }
  finish(reason: string) {
    if (this.ended) return;
    this.ended = true;
    this.reason = reason;
    clearInterval(this.timer);
    this.peer?.close();
    this.local.stop();
    this.onChange();
  }
}

export async function declineCall(id: number) {
  await api('/calls/' + id + '/decline', {}).catch(() => {});
}

// ------------------------------------------------------------------ rooms (group calls, voice channels)

export type RoomPerson = {
  user: Person;
  joinSeq: number;
  joinedAt: string;
  muted: boolean;
  video: boolean;
  screen: boolean;
  deafened: boolean;
};
type RoomView = {
  groupId: number;
  version: number;
  startedAt: string;
  me: number;
  myJoinSeq: number;
  participants: RoomPerson[];
  signals?: { from: number; fromSid: string; kind: 'offer' | 'answer'; sdp: string }[];
  gone?: boolean;
  sid?: string;
  iceServers?: RTCIceServer[];
};

export class RoomCall {
  sid = '';
  me = 0;
  myJoinSeq = 0;
  startedAt = '';
  people: RoomPerson[] = [];
  peers = new Map<number, Peer>();
  ended = false;
  reason = '';
  deafened = false;
  onData?: DataHandler;
  send(m: CallData) {
    for (const p of this.peers.values()) p.send(m);
  }
  private version = 0;
  private ice: Ice = { iceServers: [] };
  private abort = new AbortController();
  constructor(
    public groupId: number,
    public local: LocalMedia,
    private onChange: () => void,
  ) {}
  async join(video: boolean) {
    await this.local.startMic();
    if (video) await this.local.startCamera().catch(() => {});
    const v = await api<RoomView>('/rooms/' + this.groupId + '/join', { muted: this.local.muted, video: !!this.local.camera });
    this.sid = v.sid!;
    this.me = v.me;
    this.myJoinSeq = v.myJoinSeq;
    this.ice = { iceServers: v.iceServers || [] };
    this.apply(v);
    this.loop();
  }
  private async loop() {
    while (!this.ended) {
      try {
        const v = await api<RoomView>(`/rooms/${this.groupId}/poll?sid=${encodeURIComponent(this.sid)}&since=${this.version}`, undefined, this.abort.signal);
        if (v.gone) return this.finish('You left the call');
        this.apply(v);
        for (const s of v.signals || []) await this.signal(s);
      } catch {
        if (this.ended) return;
        await new Promise((r) => setTimeout(r, 1500));
      }
    }
  }
  private apply(v: RoomView) {
    this.version = v.version;
    this.startedAt = v.startedAt;
    this.people = v.participants;
    const here = new Set(v.participants.map((p) => p.user.id));
    for (const [id, peer] of this.peers) {
      if (!here.has(id)) {
        peer.close();
        this.peers.delete(id);
      }
    }
    // The newer person calls everyone who was already there.
    for (const p of v.participants) {
      if (p.user.id === this.me || this.peers.has(p.user.id)) continue;
      if (p.joinSeq < this.myJoinSeq) this.connect(p.user.id);
    }
    this.onChange();
  }
  private async connect(to: number) {
    const peer = new Peer(this.ice, this.local, this.onChange, (m) => this.onData?.({ ...m, by: String(to) }));
    this.peers.set(to, peer);
    try {
      const sdp = await peer.offer();
      if (this.ended || this.peers.get(to) !== peer) return;
      await api(`/rooms/${this.groupId}/signal`, { sid: this.sid, to, kind: 'offer', sdp });
    } catch {
      if (this.peers.get(to) === peer) {
        peer.close();
        this.peers.delete(to);
      }
    }
  }
  private async signal(s: { from: number; kind: 'offer' | 'answer'; sdp: string }) {
    if (s.kind === 'offer') {
      this.peers.get(s.from)?.close();
      const from = s.from;
      const peer = new Peer(this.ice, this.local, this.onChange, (m) => this.onData?.({ ...m, by: String(from) }));
      this.peers.set(s.from, peer);
      try {
        const sdp = await peer.answer(s.sdp);
        await api(`/rooms/${this.groupId}/signal`, { sid: this.sid, to: s.from, kind: 'answer', sdp });
      } catch {}
    } else {
      await this.peers.get(s.from)?.accept(s.sdp).catch(() => {});
    }
  }
  /** Reconnect to someone whose connection failed (the newer side starts again). */
  retryFailed() {
    for (const [id, peer] of this.peers) {
      if (peer.state !== 'failed') continue;
      const them = this.people.find((p) => p.user.id === id);
      if (them && them.joinSeq < this.myJoinSeq) {
        peer.close();
        this.peers.delete(id);
        this.connect(id);
      }
    }
  }
  async sync() {
    if (this.ended || !this.sid) return;
    for (const p of this.peers.values()) await p.sync();
    await api(`/rooms/${this.groupId}/state`, {
      sid: this.sid,
      muted: this.local.muted,
      video: !!this.local.camera,
      screen: !!this.local.screen,
      deafened: this.deafened,
    }).catch(() => {});
    this.onChange();
  }
  async leave() {
    const sid = this.sid;
    this.finish('You left the call');
    if (sid) await api(`/rooms/${this.groupId}/leave`, { sid }).catch(() => {});
  }
  finish(reason: string) {
    if (this.ended) return;
    this.ended = true;
    this.reason = reason;
    this.abort.abort();
    for (const p of this.peers.values()) p.close();
    this.peers.clear();
    this.local.stop();
    this.onChange();
  }
}
