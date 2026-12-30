import type { Chat, Message } from './api';

let context: AudioContext | undefined;
// Two short, overlapping notes with soft attacks and fading upper partials.
export const tones = {
  Dew: [783.99, 1174.66],
  Silk: [659.25, 880],
  Pearl: [987.77, 1318.51],
  Dusk: [587.33, 783.99],
};

function unlock() {
  if (!window.AudioContext) return;
  context ??= new AudioContext();
  if (context.state !== 'running') void context.resume().catch(() => {});
}
document.addEventListener('pointerdown', unlock);
document.addEventListener('keydown', unlock);

export async function play() {
  unlock();
  if (!context) throw Error('Audio unavailable');
  if (context.state !== 'running') await Promise.race([context.resume(), new Promise((r) => setTimeout(r, 800))]);
  if (context.state !== 'running') throw Error('Sound locked');
  const notes = tones[localStorage.getItem('jw-tone') as keyof typeof tones] || tones.Dew;
  const volume = Math.max(0.05, Math.min(1, Number(localStorage.getItem('jw-volume') || '70') / 100));
  const ctx = context;
  notes.forEach((pitch, index) => {
    const start = ctx.currentTime + 0.01 + index * 0.123;
    for (const [partial, gain, decay] of [
      [1, 0.22, 0.66],
      [2.003, 0.045, 0.35],
      [3.01, 0.012, 0.18],
    ]) {
      const osc = ctx.createOscillator(),
        env = ctx.createGain();
      osc.frequency.value = pitch * partial;
      env.gain.setValueAtTime(0, start);
      env.gain.linearRampToValueAtTime(volume * gain * (index ? 0.78 : 1), start + 0.012);
      env.gain.exponentialRampToValueAtTime(0.00001, start + decay);
      osc.connect(env).connect(ctx.destination);
      osc.start(start);
      osc.stop(start + decay + 0.01);
    }
  });
}

const newest = new Map<number, number>();
let started = false;
let previous = 0;
export function incoming(chat: Chat, message?: Message) {
  const at = message?.createdAt || chat.lastMessage?.at;
  const time = at ? Date.parse(at) : 0;
  const last = newest.get(chat.id) || 0;
  if (!Number.isFinite(time) || time <= last) return;
  newest.set(chat.id, time);
  const notify = message
    ? message.unread && !message.mine && !message.deleted && !message.blockedSender && message.kind !== 'SYSTEM'
    : chat.unreadCount > 0 && !chat.lastMessage?.mine;
  if (!started || !notify || chat.muted) return;
  popup(chat, message);
  if (localStorage.getItem('jw-sound') === 'off' || Date.now() - previous < 900) return;
  previous = Date.now();
  play().catch(() => window.dispatchEvent(new Event('sound-blocked')));
}
export function observeList(chats: Chat[]) {
  chats.forEach((chat) => incoming(chat));
  started = true;
}

/** A system notification while Jhamgat is in the background; clicking it brings the window back on that chat. */
function popup(chat: Chat, message?: Message) {
  if (!('Notification' in window) || localStorage.getItem('jw-notify') === 'off') return;
  if (document.visibilityState === 'visible' && document.hasFocus()) return;
  const show = () => {
    const sender = message?.sender?.name;
    const media = !message
      ? ''
      : message.kind === 'VOICE'
        ? '🎤 Voice message'
        : message.kind === 'VIDEO'
          ? '🎬 Video' + (message.body ? ': ' + message.body : '')
          : message.gif
            ? 'GIF'
            : message.sticker
              ? 'Sticker'
              : message.imageFileId
                ? '📷 Photo' + (message.body ? ': ' + message.body : '')
                : '';
    const text =
      localStorage.getItem('jw-notify-preview') === 'off'
        ? 'New message'
        : media || message?.body || chat.lastMessage?.text || 'New message';
    const n = new Notification(chat.name, {
      body: (chat.peer || !sender ? '' : sender + ': ') + (text.length > 140 ? text.slice(0, 139) + '…' : text),
      icon: document.querySelector<HTMLLinkElement>('link[rel=icon]')?.href,
      tag: 'chat-' + chat.id,
      silent: true, // our own tone plays instead
    });
    n.onclick = () => {
      window.focus();
      window.dispatchEvent(new CustomEvent('open-chat', { detail: chat.id }));
      n.close();
    };
  };
  if (Notification.permission === 'granted') show();
  else if (Notification.permission !== 'denied') void Notification.requestPermission().then((p) => p === 'granted' && show());
}
