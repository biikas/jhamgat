import { useEffect, useRef, useState } from 'react';
import { Check, ChartBar, Lock, Plus, Trash2, X } from 'lucide-react';
import { api, Person } from './api';
import { Avatar } from './thread';
import { Panel } from './panels';
import { toast } from './menu';

/** Polls in chats (create, vote, add an option, close) and link previews under messages. */

export type PollOption = { id: number; text: string; votes: number; mine: boolean; leading: boolean; voters?: Person[] };
export type Poll = {
  id: number;
  question: string;
  multiple: boolean;
  anonymous: boolean;
  allowAdd: boolean;
  closesAt?: string;
  closed: boolean;
  mine: boolean;
  canAdd: boolean;
  voters: number;
  voted: boolean;
  options: PollOption[];
};

function closesText(p: Poll) {
  if (p.closed) return 'Final results';
  if (!p.closesAt) return p.multiple ? 'Pick one or more' : 'Pick one';
  const ms = new Date(p.closesAt).getTime() - Date.now();
  const h = Math.round(ms / 3600000);
  const left = ms < 3600000 ? Math.max(1, Math.round(ms / 60000)) + ' min' : h < 48 ? h + ' h' : Math.round(h / 24) + ' days';
  return (p.multiple ? 'Pick one or more' : 'Pick one') + ' · closes in ' + left;
}

export function PollCard({ poll, canManage }: { poll: Poll; canManage?: boolean }) {
  const [p, setP] = useState(poll);
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState<string | null>(null);
  const [who, setWho] = useState<PollOption | null>(null);
  // A newer copy from the live chat wins, unless I'm in the middle of something.
  useEffect(() => {
    if (!busy) setP(poll);
  }, [poll]);
  const total = p.options.reduce((n, o) => n + o.votes, 0);

  async function run(path: string, body: unknown) {
    setBusy(true);
    try {
      setP(await api<Poll>('/polls/' + p.id + path, body));
    } catch (e) {
      toast((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  function pick(o: PollOption) {
    if (p.closed || busy) return;
    const now = p.options.filter((x) => x.mine).map((x) => x.id);
    const next = p.multiple ? (o.mine ? now.filter((x) => x !== o.id) : [...now, o.id]) : o.mine ? [] : [o.id];
    // Show it at once; the server's answer replaces it.
    setP({
      ...p,
      options: p.options.map((x) => {
        const was = x.mine,
          is = next.includes(x.id);
        return { ...x, mine: is, votes: x.votes + (is && !was ? 1 : !is && was ? -1 : 0) };
      }),
    });
    run('/vote', { optionIds: next });
  }
  return (
    <div className={'poll' + (p.closed ? ' closed' : '')} onClick={(e) => e.stopPropagation()}>
      <div className="poll-head">
        <ChartBar />
        <div>
          <strong>{p.question}</strong>
          <small>
            {p.anonymous && (
              <>
                <Lock /> Anonymous ·{' '}
              </>
            )}
            {closesText(p)}
          </small>
        </div>
      </div>
      <div className="poll-options" role={p.multiple ? 'group' : 'radiogroup'} aria-label={p.question}>
        {p.options.map((o) => {
          const share = total ? Math.round((o.votes / total) * 100) : 0;
          return (
            <div key={o.id} className={'poll-option' + (o.mine ? ' mine' : '') + (p.closed && o.leading ? ' won' : '')}>
              <button
                role={p.multiple ? 'checkbox' : 'radio'}
                aria-checked={o.mine}
                disabled={p.closed}
                onClick={() => pick(o)}
                className="poll-pick"
              >
                <span className={'poll-box' + (p.multiple ? ' square' : '')}>{o.mine && <Check />}</span>
                <span className="poll-text">{o.text}</span>
                {!p.anonymous && o.voters && o.voters.length > 0 && (
                  <span className="poll-voters">
                    {o.voters.slice(0, 3).map((v) => (
                      <Avatar key={v.id} person={v} size={20} />
                    ))}
                  </span>
                )}
                <span className="poll-count">{o.votes}</span>
                <span className="poll-bar" style={{ width: share + '%' }} />
              </button>
            </div>
          );
        })}
      </div>
      {adding !== null ? (
        <form
          className="poll-add"
          onSubmit={(e) => {
            e.preventDefault();
            if (adding.trim()) run('/options', { text: adding.trim() }).then(() => setAdding(null));
          }}
        >
          <input className="field" autoFocus maxLength={100} placeholder="New option" value={adding} onChange={(e) => setAdding(e.target.value)} />
          <button className="primary" disabled={!adding.trim() || busy}>
            Add
          </button>
          <button type="button" aria-label="Cancel" onClick={() => setAdding(null)}>
            <X />
          </button>
        </form>
      ) : null}
      <div className="poll-foot">
        {!p.anonymous && p.voters > 0 ? (
          <button className="poll-seen" onClick={() => setWho(p.options[0])}>
            {p.voters} {p.voters === 1 ? 'person' : 'people'} voted · See votes
          </button>
        ) : (
          <span>
            {p.voters} {p.voters === 1 ? 'person' : 'people'} voted
          </span>
        )}
        {p.canAdd && adding === null && (
          <button onClick={() => setAdding('')}>
            <Plus /> Add option
          </button>
        )}
        {!p.closed && (p.mine || canManage) && (
          <button onClick={() => run('/close', {})} disabled={busy}>
            End poll
          </button>
        )}
      </div>
      {who && (
        <Panel title={'Votes · ' + p.question} close={() => setWho(null)}>
          {p.options.map((o) => (
            <section key={o.id} className="poll-who">
              <h3>
                {o.text} <small>{o.votes}</small>
              </h3>
              {(o.voters || []).length ? (
                <ul>
                  {(o.voters || []).map((v) => (
                    <li key={v.id}>
                      <Avatar person={v} size={32} />
                      {v.name}
                    </li>
                  ))}
                </ul>
              ) : (
                <p>No votes</p>
              )}
            </section>
          ))}
        </Panel>
      )}
    </div>
  );
}

const HOURS: [string, number | null][] = [
  ['No end', null],
  ['1 hour', 1],
  ['1 day', 24],
  ['3 days', 72],
  ['1 week', 168],
];

export function NewPoll({ groupId, close, sent }: { groupId: number; close: () => void; sent?: () => void }) {
  const [question, setQuestion] = useState('');
  const [options, setOptions] = useState(['', '']);
  const [multiple, setMultiple] = useState(false);
  const [anonymous, setAnonymous] = useState(false);
  const [allowAdd, setAllowAdd] = useState(true);
  const [hours, setHours] = useState<number | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const clientId = useRef(crypto.randomUUID());
  const filled = options.map((o) => o.trim()).filter(Boolean);
  const dupes = new Set(filled.map((o) => o.toLowerCase())).size !== filled.length;
  const ok = question.trim() && filled.length >= 2 && !dupes;

  function setOption(i: number, v: string) {
    const next = options.map((o, j) => (j === i ? v : o));
    // A fresh empty row appears as soon as the last one is used, up to 12.
    if (i === next.length - 1 && v.trim() && next.length < 12) next.push('');
    setOptions(next);
  }
  async function send() {
    setBusy(true);
    setError('');
    try {
      await api('/groups/' + groupId + '/polls', {
        question: question.trim(),
        options: filled,
        multiple,
        anonymous,
        allowAdd,
        closeInHours: hours,
        clientId: clientId.current,
      });
      toast('Poll sent');
      sent?.();
      close();
    } catch (e) {
      setError((e as Error).message);
      setBusy(false);
    }
  }
  return (
    <Panel title="New poll" close={close}>
      <div className="bill-form poll-form">
        <label>
          Question
          <input className="field" autoFocus maxLength={300} placeholder="Where should we go on Saturday?" value={question} onChange={(e) => setQuestion(e.target.value)} />
        </label>
        <div className="poll-form-options">
          <span className="label">Options</span>
          {options.map((o, i) => (
            <div key={i} className="poll-form-row">
              <input
                className="field"
                maxLength={100}
                placeholder={'Option ' + (i + 1)}
                aria-label={'Option ' + (i + 1)}
                value={o}
                onChange={(e) => setOption(i, e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') {
                    e.preventDefault();
                    (e.currentTarget.parentElement?.nextElementSibling?.querySelector('input') as HTMLInputElement | null)?.focus();
                  }
                }}
              />
              {options.length > 2 && (
                <button aria-label={'Remove option ' + (i + 1)} onClick={() => setOptions(options.filter((_, j) => j !== i))}>
                  <Trash2 />
                </button>
              )}
            </div>
          ))}
          {dupes && <p className="notice">Two options are the same.</p>}
        </div>
        <div className="poll-switches">
          <label className="switch-row">
            <input type="checkbox" checked={multiple} onChange={(e) => setMultiple(e.target.checked)} />
            <span>
              Allow more than one answer
              <small>People can tick several options.</small>
            </span>
          </label>
          <label className="switch-row">
            <input type="checkbox" checked={anonymous} onChange={(e) => setAnonymous(e.target.checked)} />
            <span>
              Anonymous votes
              <small>Everyone sees the counts, nobody sees who voted.</small>
            </span>
          </label>
          <label className="switch-row">
            <input type="checkbox" checked={allowAdd} onChange={(e) => setAllowAdd(e.target.checked)} />
            <span>
              Let people add options
              <small>Members can suggest more answers.</small>
            </span>
          </label>
        </div>
        <div>
          <span className="label">Close the poll</span>
          <div className="mx-tabs poll-hours" role="tablist" aria-label="Close the poll">
            {HOURS.map(([l, h]) => (
              <button key={l} role="tab" aria-selected={hours === h} className={hours === h ? 'on' : ''} onClick={() => setHours(h)}>
                {l}
              </button>
            ))}
          </div>
        </div>
        {error && <p className="notice">{error}</p>}
        <button className="primary wide" disabled={!ok || busy} onClick={send}>
          Send poll
        </button>
      </div>
    </Panel>
  );
}

/* ---------------------------------------------------------------- link previews */

type Preview = { url: string; title?: string; description?: string; siteName?: string; image?: string };
const cache = new Map<string, Promise<Preview | null>>();
function preview(url: string) {
  let p = cache.get(url);
  if (!p) {
    p = api<Preview | undefined>('/link-preview?url=' + encodeURIComponent(url))
      .then((r) => r || null)
      .catch(() => null);
    cache.set(url, p);
  }
  return p;
}

export function LinkCard({ url }: { url: string }) {
  const [p, setP] = useState<Preview | null>();
  useEffect(() => {
    let live = true;
    preview(url).then((r) => live && setP(r));
    return () => {
      live = false;
    };
  }, [url]);
  if (!p) return null;
  const host = (() => {
    try {
      return new URL(p.url).hostname.replace(/^www\./, '');
    } catch {
      return '';
    }
  })();
  return (
    <a className={'link-card' + (p.image && !p.title ? ' only-image' : '')} href={url} target="_blank" rel="noopener noreferrer">
      {p.image && <img src={'/api' + p.image.replace(/^\/api/, '')} alt="" loading="lazy" />}
      <span>
        <small>{p.siteName || host}</small>
        {p.title && <strong>{p.title}</strong>}
        {p.description && <em>{p.description}</em>}
      </span>
    </a>
  );
}
