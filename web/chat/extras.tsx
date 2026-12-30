import { Planner } from './planner';
import { LocationInfo, Place } from './panels';
import { useState, useEffect, useRef } from 'react';
import { Bell, Bookmark, ArrowUp, Sparkles, Search, MapPin, Star, X, NotebookPen, Compass } from 'lucide-react';
import { api, clock, day } from './api';

type State = {
  enabled: boolean;
  limits: { messagesLeft: number };
  messages: { id: number; text: string; at: string; role: string }[];
  reminders: { id: number; text: string; dueAt: string }[];
  memories: { id: number; fact: string }[];
};
export function Assistant({ draft, clear }: { draft: string; clear: () => void }) {
  const [planning, plan] = useState(false),
    [find, filter] = useState('');
  const [receipt, confirmReminder] = useState('');
  useEffect(() => {
    if (draft) {
      setText(draft);
      clear();
      if (innerWidth <= 900) setPanel(false);
    }
  }, [draft]);
  const [state, setState] = useState<State>(),
    [text, setText] = useState(''),
    [busy, setBusy] = useState(false),
    [error, setError] = useState('');
  const [panel, setPanel] = useState(innerWidth > 900);
  const list = useRef<HTMLDivElement>(null),
    input = useRef<HTMLTextAreaElement>(null);
  function load() {
    setError('');
    api<State>('/assistant')
      .then(setState)
      .catch((e) => setError(e.message));
  }
  useEffect(load, []);
  useEffect(() => {
    if (list.current) list.current.scrollTop = list.current.scrollHeight;
  }, [state, busy]);
  function fill(t: string) {
    setText(t);
    input.current?.focus();
    if (innerWidth <= 900) setPanel(false);
  }
  async function ask() {
    if (!text.trim() || busy || !state?.enabled) return;
    setBusy(true);
    setError('');
    try {
      const result = await api<State>('/assistant/ask', { text: text.trim() });
      const added = result.reminders.filter((r) => !state.reminders.some((item) => item.id === r.id));
      confirmReminder(
        added.map((r) => 'Scheduled · ' + r.text + ' · ' + new Date(r.dueAt).toLocaleString()).join(' · '),
      );
      setState(result);
      setText('');
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
      requestAnimationFrame(() => input.current?.focus());
    }
  }
  async function remove(kind: string, id: number) {
    if (
      !confirm(
        kind === 'reminders'
          ? 'Cancel this reminder on all your devices?'
          : 'Forget this note on all your devices?',
      )
    )
      return;
    setBusy(true);
    try {
      setState(await api<State>('/assistant/' + kind + '/' + id, undefined, undefined, 'DELETE'));
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  return (
    <main className="conversation ai">
      <section className="thread">
        <header className="top">
          <div className="identity">
            <span className="spark">
              <Sparkles />
            </span>
            <span>
              <b>Jhamgat AI</b>
              <small>
                {state
                  ? state.enabled
                    ? state.limits.messagesLeft + ' messages left today'
                    : 'Assistant unavailable'
                  : 'Personal assistant'}
              </small>
            </span>
          </div>
          <button className="remind" onClick={() => setPanel(!panel)}>
            <Bell />
            Reminders {state?.reminders.length || ''}
          </button>
        </header>
        <div className="history" ref={list}>
          {state && !state.messages.length && !busy && (
            <div className="welcome">
              <span className="spark">
                <Sparkles />
              </span>
              <h1>What can I help you remember?</h1>
              <p>Set a reminder or save something for later.</p>
              <div className="prompts">
                {['Remind me tomorrow at 9 AM to ', 'Remember that ', 'What reminders do I have?'].map((t, i) => (
                  <button onClick={() => (i === 0 ? plan(true) : fill(t))} key={t}>
                    {['Set a reminder', 'Save a note', 'Review reminders'][i]}
                  </button>
                ))}
              </div>
            </div>
          )}
          {state?.messages.map((m) => (
            <article key={m.id} className={m.role === 'user' ? 'mine' : ''}>
              <div className="bubble">
                {m.text}
                <time>
                  {day(m.at)} · {clock(m.at)}
                </time>
              </div>
            </article>
          ))}
          {busy && <p>Working on it…</p>}
        </div>
        {error && (
          <button className="notice" onClick={load}>
            {error} Refresh
          </button>
        )}
        {receipt && (
          <button className="positive" onClick={() => confirmReminder('')}>
            <Bell />
            {receipt}
            <X />
          </button>
        )}
        {planning && (
          <Planner
            initial=""
            close={() => plan(false)}
            review={(text) => {
              plan(false);
              fill(text);
            }}
          />
        )}
        <footer>
          <div className="composer">
            <textarea
              autoFocus
              ref={input}
              disabled={busy || !state?.enabled}
              maxLength={1000}
              rows={1}
              value={text}
              placeholder="Message Jhamgat AI"
              onChange={(e) => setText(e.target.value)}
              onKeyDown={(e) => {
                if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) {
                  e.preventDefault();
                  ask();
                }
              }}
            />
            <button
              className="send"
              aria-label="Send"
              disabled={!text.trim() || busy || !state?.enabled}
              onClick={ask}
            >
              <ArrowUp />
            </button>
          </div>
        </footer>
      </section>
      {panel && (
        <aside className="details agenda">
          <header>
            <h2>Reminders</h2>
            <button aria-label="Close reminders" onClick={() => setPanel(false)}>
              <X />
            </button>
          </header>
          <p>When a reminder is due, it appears in your Jhamgat chat.</p>
          {state?.reminders.map((r) => (
            <div className="task" key={r.id}>
              <Bell />
              <span>
                {r.text}
                <small>{new Date(r.dueAt).toLocaleString([], { dateStyle: 'medium', timeStyle: 'short' })}</small>
              </span>
              <button disabled={busy} aria-label="Cancel reminder" onClick={() => remove('reminders', r.id)}>
                <X />
              </button>
            </div>
          ))}
          {state && !state.reminders.length && <p>No upcoming reminders.</p>}
          <button className="primary" disabled={!state?.enabled || busy} onClick={() => plan(true)}>
            New reminder
          </button>
          <h3>Saved notes</h3>
          {!!state?.memories.length && (
            <input
              className="field"
              placeholder="Find a note"
              value={find}
              onChange={(e) => filter(e.target.value)}
            />
          )}
          {state?.memories
            .filter((m) => m.fact.toLowerCase().includes(find.toLowerCase()))
            .map((m) => (
              <div className="task" key={m.id}>
                <NotebookPen />
                <span>{m.fact}</span>
                <button disabled={busy} aria-label="Forget note" onClick={() => remove('memories', m.id)}>
                  <X />
                </button>
              </div>
            ))}
          {!state?.memories.length && <p>No saved notes yet.</p>}
        </aside>
      )}
    </main>
  );
}

type Answer = { places: Place[]; reply?: string; suggestions?: string[] };
export function Explore() {
  const [place, show] = useState<Place>();
  const [q, setQ] = useState(''),
    [ai, setAi] = useState(false),
    [busy, setBusy] = useState(false),
    [error, setError] = useState('');
  const [saved, setSaved] = useState<Place[]>([]),
    [result, setResult] = useState<Answer>(),
    [history, setHistory] = useState<{ role: string; text: string }[]>([]);
  const input = useRef<HTMLInputElement>(null);
  useEffect(() => {
    api<Place[]>('/explore/saved')
      .then(setSaved)
      .catch((e) => setError(e.message));
  }, []);
  async function search(question: string) {
    if (busy || !question.trim()) return;
    setError('');
    setBusy(true);
    setQ(question);
    try {
      const data = await (ai
        ? api<Answer>('/explore/ask', { question, history })
        : api<Answer>('/explore/nearby?q=' + encodeURIComponent(question)));
      setResult(data);
      if (ai)
        setHistory(
          [...history, { role: 'user', text: question }, { role: 'assistant', text: data.reply || '' }].slice(-4),
        );
    } catch (e) {
      setError((e as Error).message);
    } finally {
      setBusy(false);
    }
  }
  async function toggle(p: Place, on: boolean) {
    try {
      if (on) await api('/explore/saved/' + encodeURIComponent(p.id), undefined, undefined, 'DELETE');
      else await api('/explore/saved', { placeId: p.id, name: p.name, type: p.type });
      setSaved((prev) => (on ? prev.filter((x) => x.id !== p.id) : [p, ...prev.filter((x) => x.id !== p.id)]));
    } catch (e) {
      setError((e as Error).message);
    }
  }
  const places = result?.places || saved;
  return (
    <main className="money explore">
      <div className="wrap">
        <header>
          <h1>Explore</h1>
          <button
            disabled={busy}
            onClick={() => {
              setResult(undefined);
              setQ('');
              setError('');
            }}
          >
            <Bookmark />
            Saved places
          </button>
        </header>
        <section className="discovery">
          <Compass />
          <h2>Where would you like to go?</h2>
          <div className="filters">
            {['Places', 'Ask AI'].map((t, i) => (
              <button
                key={t}
                disabled={busy}
                className={!!i === ai ? 'active' : ''}
                onClick={() => {
                  setAi(!!i);
                  setError('');
                  setResult(undefined);
                  input.current?.focus();
                }}
              >
                {i === 1 && <Sparkles />}
                {t}
              </button>
            ))}
          </div>
          <form
            className="composer"
            onSubmit={(e) => {
              e.preventDefault();
              search(q);
            }}
          >
            <MapPin />
            <input
              ref={input}
              value={q}
              maxLength={ai ? 500 : 200}
              onChange={(e) => setQ(e.target.value)}
              placeholder={ai ? 'Ask about a place or plan a day out' : 'Try “Cafés in Patan”'}
            />
            <button aria-label="Search" disabled={busy || !q.trim()} className="send">
              <Search />
            </button>
          </form>
          <div className="prompts">
            {(result?.suggestions?.length
              ? result.suggestions
              : ['Cafés in Patan', 'Parks in Kathmandu', 'Museums in Bhaktapur']
            ).map((t) => (
              <button disabled={busy} key={t} onClick={() => search(t)}>
                {t}
              </button>
            ))}
          </div>
        </section>
        {error && <p className="notice">{error}</p>}
        <h2>{busy ? 'Searching…' : result ? 'Results' : 'Saved places'}</h2>
        {result?.reply && <p className="answer">{result.reply}</p>}
        {!busy && !places.length && (
          <p>{result ? 'No places found. Try another area.' : 'Bookmark a place to find it here.'}</p>
        )}
        {places.map((p) => {
          const on = saved.some((s) => s.id === p.id);
          return (
            <div className="contact" key={p.id}>
              <button className="place-row" onClick={() => show(p)}>
                <MapPin />
                <span>
                  <b>{p.name}</b>
                  <small>
                    {[p.type, p.area, p.openNow === true ? 'Open now' : p.openNow === false ? 'Closed' : '']
                      .filter(Boolean)
                      .join(' · ')}
                  </small>
                </span>
                {p.rating && (
                  <b className="rating">
                    <Star />
                    {p.rating}
                  </b>
                )}
              </button>
              <button
                className="push"
                aria-label={on ? 'Remove bookmark' : 'Save place'}
                onClick={() => toggle(p, on)}
              >
                <Bookmark fill={on ? 'currentColor' : 'none'} />
              </button>
            </div>
          );
        })}
        {place && (
          <LocationInfo
            place={place}
            close={() => show(undefined)}
            saved={saved.some((s) => s.id === place.id)}
            toggle={() =>
              toggle(
                place,
                saved.some((s) => s.id === place.id),
              )
            }
          />
        )}
        {!!result?.places.length && <p>Google Maps</p>}
      </div>
    </main>
  );
}
