import { Status, StatusLine } from './status';
import { useState, useRef, useEffect, ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { X, Check, ChevronRight, Music2, BadgeCheck, Star, MapPin, Bookmark } from 'lucide-react';
import { api, Person, file } from './api';
import { play, tones } from './sound';

export function Panel({ title, close, children }: { title: string; close: () => void; children: ReactNode }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const el = ref.current!;
    el.showModal();
    return () => el.close();
  }, []);
  return createPortal(
    <dialog
      ref={ref}
      className="sheet"
      onCancel={close}
      onClick={(e) => {
        if (e.target === ref.current) close();
      }}
    >
      <div>
        <header>
          <h2>{title}</h2>
          <button aria-label="Close" onClick={close}>
            <X />
          </button>
        </header>
        {children}
      </div>
    </dialog>,
    document.querySelector('.shell')!,
  );
}

type Profile = {
  user: Person;
  phone?: string;
  joinedAt?: string;
  available: boolean;
  blockedByMe: boolean;
  commonGroups: { id: number; name: string; members: number }[];
  status?: Status;
};
export function PersonInfo({
  person,
  open,
  own = false,
}: {
  person: Person;
  open?: (id: number) => void;
  own?: boolean;
}) {
  const [profile, set] = useState<Profile>(),
    [failed, fail] = useState(false),
    [large, zoom] = useState(false);
  useEffect(() => {
    const abort = new AbortController();
    api<Profile>('/people/' + person.id, undefined, abort.signal)
      .then(set)
      .catch(() => {
        if (!abort.signal.aborted) fail(true);
      });
    return () => abort.abort();
  }, [person.id]);
  const user = profile?.user || person;
  const name = user.name || person.displayName || 'My account';
  const image = user.avatarFileId;
  return (
    <div className="person-info">
      {image && profile?.available !== false ? (
        <button
          className={large ? 'portrait big' : 'portrait'}
          aria-label="Enlarge profile photo"
          onClick={() => zoom(!large)}
        >
          <img src={file(image)} alt={name} />
        </button>
      ) : (
        <div className="monogram">{name.slice(0, 1)}</div>
      )}
      <h2>
        {name} {user.verified && <BadgeCheck />}
      </h2>
      {profile?.available !== false && <StatusLine status={profile?.status} className="profile-status" />}
      {failed ? (
        <p>Profile unavailable</p>
      ) : !profile ? (
        <p>Loading profile…</p>
      ) : !profile.available ? (
        <p>Profile unavailable</p>
      ) : (
        <>
          {profile.phone && <div className="number">{profile.phone}</div>}
          {profile.joinedAt && (
            <p>Joined {new Date(profile.joinedAt).toLocaleDateString([], { month: 'long', year: 'numeric' })}</p>
          )}
          {profile.blockedByMe && <p>Blocked</p>}
          {!own && (
            <>
              <h3>Groups in common · {profile.commonGroups.length}</h3>
              {profile.commonGroups.map((g) => (
                <button key={g.id} className="mutual" onClick={() => open?.(g.id)}>
                  <span>
                    {g.name}
                    <small>{g.members} members</small>
                  </span>
                  <ChevronRight />
                </button>
              ))}
            </>
          )}
        </>
      )}
    </div>
  );
}
function Toggle({ name, label, hint, onChange }: { name: string; label: string; hint?: string; onChange?: (on: boolean) => void }) {
  const [on, setOn] = useState(localStorage.getItem(name) !== 'off');
  return (
    <label className="toggle">
      <span>
        {label}
        {hint && <small>{hint}</small>}
      </span>
      <input
        type="checkbox"
        role="switch"
        checked={on}
        onChange={(e) => {
          localStorage.setItem(name, e.target.checked ? 'on' : 'off');
          setOn(e.target.checked);
          onChange?.(e.target.checked);
        }}
      />
    </label>
  );
}

export function Preferences({ me, close }: { me?: Person; close: () => void }) {
  const [tone, setTone] = useState(localStorage.getItem('jw-tone') || 'Dew');
  const [level, setLevel] = useState(Number(localStorage.getItem('jw-volume') || '70'));
  const [failed, fail] = useState(false);
  function preview(name: string) {
    setTone(name);
    localStorage.setItem('jw-tone', name);
    play()
      .then(() => fail(false))
      .catch(() => fail(true));
  }
  return (
    <Panel title="Settings" close={close}>
      {me && <PersonInfo person={me} own />}
      <h3>Message tone</h3>
      <p>Select a sound to preview it on this computer.</p>
      <div className="tones">
        {Object.keys(tones).map((name) => (
          <button key={name} className={name === tone ? 'active' : ''} onClick={() => preview(name)}>
            <Music2 />
            {name}
            {tone === name && <Check />}
          </button>
        ))}
      </div>
      <label>
        Volume · {level}%
        <input
          type="range"
          min="5"
          max="100"
          value={level}
          onChange={(e) => {
            setLevel(+e.target.value);
            localStorage.setItem('jw-volume', e.target.value);
          }}
          onPointerUp={() => preview(tone)}
        />
      </label>
      {failed && <p>Audio unavailable. Check your device output.</p>}
      <h3>Notifications</h3>
      <Toggle
        name="jw-notify"
        label="Show pop-ups for new messages"
        hint="When Jhamgat is in the background. Muted chats stay quiet."
        onChange={(on) => {
          if (on && 'Notification' in window && Notification.permission === 'default') void Notification.requestPermission();
        }}
      />
      <Toggle name="jw-notify-preview" label="Show message text in pop-ups" hint="Turn off to only see who wrote." />
    </Panel>
  );
}

export function Audience({
  people,
  ids,
  pick,
}: {
  people: Person[];
  ids: number[];
  pick: (ids: number[]) => void;
}) {
  const [q, search] = useState('');
  return (
    <>
      <h3>Choose people · {ids.length} selected</h3>
      <input className="field" placeholder="Search people" value={q} onChange={(e) => search(e.target.value)} />
      <div className="audience">
        {people
          .filter((p) => p.name.toLowerCase().includes(q.toLowerCase()))
          .map((p) => (
            <label key={p.id}>
              <input
                type="checkbox"
                checked={ids.includes(p.id)}
                onChange={(e) => pick(e.target.checked ? [...ids, p.id] : ids.filter((x) => x !== p.id))}
              />
              {p.name}
            </label>
          ))}
        {!people.length && <p>No eligible contacts.</p>}
      </div>
    </>
  );
}
export function GroupForm({
  people,
  close,
  done,
}: {
  people: Person[];
  close: () => void;
  done: (id: number) => void;
}) {
  const [name, set] = useState(''),
    [ids, pick] = useState<number[]>([]),
    [busy, lock] = useState(false),
    [error, fail] = useState('');
  async function create() {
    lock(true);
    try {
      const group = await api<{ id: number }>('/groups', { name: name.trim(), memberIds: ids });
      done(group.id);
    } catch (e) {
      fail((e as Error).message);
      lock(false);
    }
  }
  return (
    <Panel title="New group" close={close}>
      <input
        className="field"
        placeholder="Group name"
        maxLength={60}
        value={name}
        onChange={(e) => set(e.target.value)}
      />
      <Audience people={people.filter((p) => !p.official)} ids={ids} pick={pick} />
      {error && <p>{error}</p>}
      <button className="primary" disabled={busy || !name.trim() || !ids.length} onClick={create}>
        Create group
      </button>
    </Panel>
  );
}

export type Place = {
  id: string;
  name: string;
  area?: string;
  rating?: number;
  openNow?: boolean;
  type?: string;
  address?: string;
  summary?: string;
  phone?: string;
  hours?: string[];
  features?: string[];
  reviews?: { author: string; when: string; text: string; rating?: number }[];
};
export function LocationInfo({
  place,
  close,
  saved,
  toggle,
}: {
  place: Place;
  close: () => void;
  saved: boolean;
  toggle: () => Promise<void>;
}) {
  const [detail, set] = useState<Place>(),
    [error, fail] = useState('');
  useEffect(() => {
    api<Place>('/explore/places/' + encodeURIComponent(place.id))
      .then(set)
      .catch((e) => fail(e.message));
  }, [place.id]);
  const p = { ...place, ...detail };
  return (
    <Panel title="Place details" close={close}>
      <div className="place">
        <div className="place-head">
          <h1>{p.name}</h1>
          <p>
            {p.type}{' '}
            {p.rating && (
              <>
                <Star />
                {p.rating}
              </>
            )}{' '}
            {p.openNow === true ? ' · Open now' : p.openNow === false ? ' · Closed' : ''}
          </p>
        </div>
        <div className="address">
          <MapPin />
          {p.address || p.area || 'Address unavailable'}
        </div>
        {p.phone && <p>{p.phone}</p>}
        <button className="active" onClick={toggle}>
          <Bookmark fill={saved ? 'currentColor' : 'none'} />
          {saved ? 'Saved' : 'Save place'}
        </button>
        {!detail && <p>{error || 'Loading details…'}</p>}
        {p.summary && <p>{p.summary}</p>}
        {!!p.features?.length && <p>{p.features.join(' · ')}</p>}
        {!!p.hours?.length && (
          <>
            <h3>Opening hours</h3>
            {p.hours.map((h) => (
              <p key={h}>{h}</p>
            ))}
          </>
        )}
        {!!p.reviews?.length && (
          <>
            <h3>Reviews</h3>
            {p.reviews.map((r, i) => (
              <section key={i}>
                <b>{r.author}</b> {r.rating && '★ ' + r.rating} <small>{r.when}</small>
                <p>{r.text}</p>
              </section>
            ))}
          </>
        )}
        <small>Google Maps</small>
      </div>
    </Panel>
  );
}
