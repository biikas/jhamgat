import { useState } from 'react';
import { api } from './api';
import { Panel } from './panels';
import { toast } from './menu';

/** A profile status: "🎬 At the movies", optionally clearing itself. Long ones show in full on hover. */
export type Status = { text?: string; emoji?: string; until?: string } | null | undefined;

export function untilText(until?: string) {
  if (!until) return '';
  const d = new Date(until);
  const mins = Math.round((d.getTime() - Date.now()) / 60000);
  if (mins < 60) return 'for ' + Math.max(1, mins) + ' more min';
  const today = d.toDateString() === new Date().toDateString();
  return 'until ' + (today ? '' : d.toLocaleDateString([], { weekday: 'short', day: 'numeric', month: 'short' }) + ', ') + d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
}

export function StatusLine({ status, className = '' }: { status: Status; className?: string }) {
  if (!status || (!status.text && !status.emoji)) return null;
  const full = [status.emoji, status.text].filter(Boolean).join(' ');
  return (
    <span className={'status-line ' + className} tabIndex={0} aria-label={'Status: ' + full}>
      <span className="clip">
        {status.emoji && <span className="e">{status.emoji}</span>}
        {status.text}
      </span>
      <span className="status-full" role="tooltip">
        {full}
        {status.until && <small>{untilText(status.until)}</small>}
      </span>
    </span>
  );
}

const EMOJIS = ['💬', '😊', '💼', '📅', '🏠', '🏖️', '🎬', '🍽️', '🏋️', '✈️', '🤒', '🎮', '📚', '🎉', '😴', '🔕'];
const PRESETS: [string, string, number | null][] = [
  ['📅', 'In a meeting', 1],
  ['🍽️', 'Out for lunch', 1],
  ['🎬', 'At the movies', 4],
  ['🏋️', 'At the gym', 2],
  ['🤒', 'Feeling unwell', 24],
  ['🏖️', 'On holiday', 168],
];
const KEEP: [string, number | null | 'today'][] = [
  ['30 minutes', 0.5],
  ['1 hour', 1],
  ['4 hours', 4],
  ['Today', 'today'],
  ['1 day', 24],
  ['1 week', 168],
  ['Don’t clear', null],
];

export function StatusEditor({ current, close, saved }: { current: Status; close: () => void; saved: (s: Status) => void }) {
  const [emoji, setEmoji] = useState(current?.emoji || '💬'),
    [text, setText] = useState(current?.text || ''),
    [keep, setKeep] = useState<string>('4 hours'),
    [busy, setBusy] = useState(false);
  const hours = () => {
    const k = KEEP.find(([l]) => l === keep)?.[1];
    if (k === 'today') {
      const end = new Date();
      end.setHours(23, 59, 0, 0);
      return Math.max(1, Math.ceil((end.getTime() - Date.now()) / 3600000));
    }
    return k == null ? null : Math.max(1, Math.round(k));
  };
  async function save(clear = false) {
    setBusy(true);
    try {
      const r = await api<{ status: Status }>('/me/status', clear ? { text: '', emoji: '' } : { text: text.trim(), emoji, hours: hours() }, undefined, 'PUT');
      saved(r.status);
      toast(clear ? 'Status cleared' : 'Status set');
      close();
    } catch (e) {
      toast((e as Error).message);
      setBusy(false);
    }
  }
  return (
    <Panel title="Set a status" close={close}>
      <div className="status-edit">
        <div className="status-input">
          <span className="e">{emoji}</span>
          <input className="field" autoFocus maxLength={140} placeholder="What’s happening?" value={text} onChange={(e) => setText(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && text.trim() && save()} />
          <small>{140 - text.length}</small>
        </div>
        <div className="status-emojis">
          {EMOJIS.map((e) => (
            <button key={e} className={emoji === e ? 'on' : ''} onClick={() => setEmoji(e)} aria-label={'Emoji ' + e}>
              {e}
            </button>
          ))}
        </div>
        <h3>Suggestions</h3>
        <div className="status-presets">
          {PRESETS.map(([e, t, h]) => (
            <button
              key={t}
              onClick={() => {
                setEmoji(e);
                setText(t);
                setKeep(KEEP.find(([, v]) => v === h)?.[0] || '4 hours');
              }}
            >
              {e} {t}
            </button>
          ))}
        </div>
        <h3>Keep it for</h3>
        <div className="status-keep" role="radiogroup">
          {KEEP.map(([l]) => (
            <button key={l} role="radio" aria-checked={keep === l} className={keep === l ? 'on' : ''} onClick={() => setKeep(l)}>
              {l}
            </button>
          ))}
        </div>
        <p className="bill-muted">Everyone who can see your profile sees your status.</p>
        <div className="status-actions">
          {current && (current.text || current.emoji) && (
            <button disabled={busy} onClick={() => save(true)}>
              Clear status
            </button>
          )}
          <button className="primary" disabled={busy || !text.trim()} onClick={() => save()}>
            Save
          </button>
        </div>
      </div>
    </Panel>
  );
}
