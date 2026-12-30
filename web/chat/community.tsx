import { useState, useEffect, useRef } from 'react';
import {
  Plus,
  Heart,
  MessageCircle,
  Send,
  ChevronLeft,
  ChevronRight,
  ImagePlus,
  RefreshCw,
  Trash2,
} from 'lucide-react';
import { api, Person, file, day, clock } from './api';
import { Avatar } from './thread';
import { Panel, Audience } from './panels';

type Post = {
  id: number;
  author: Person;
  body: string;
  createdAt: string;
  commentCount: number;
  supportCount: number;
  supported: boolean;
  mine: boolean;
  imageFileId?: number;
  videoFileId?: number;
  place?: string;
  comments?: { id: number; author: Person; body: string }[];
};
type Story = {
  id: number;
  mine: boolean;
  mediaType: string;
  fileId: number;
  overlayFileId?: number;
  caption?: string;
  seen: boolean;
  trimStartMs?: number;
  durationMs?: number;
  allowReplies: boolean;
  viewCount?: number;
  createdAt: string;
};
type Mode = 'contacts' | 'except' | 'only' | 'close';
type Tray = { user: Person; stories: Story[]; allSeen?: boolean };
type Stories = { enabled: boolean; me?: Tray; people?: Tray[] };

function Share({ story, close, done }: { story: boolean; close: () => void; done: () => void }) {
  const [contacts, setContacts] = useState<Person[]>([]),
    [mode, setMode] = useState<Mode>(() => (localStorage.getItem('jw-audience') as Mode) || 'contacts'),
    [ids, pick] = useState<number[]>(() => JSON.parse(localStorage.getItem('jw-audience-' + (localStorage.getItem('jw-audience') || 'contacts')) || '[]')),
    [choosing, setChoosing] = useState(false),
    [text, edit] = useState(''),
    [photo, select] = useState<File>(),
    [busy, lock] = useState(false),
    [error, fail] = useState('');
  const [src, show] = useState('');
  useEffect(() => {
    api<{ user: Person }[]>('/contacts/known')
      .then((data) => setContacts(data.map((c) => c.user).filter((p) => !p.official)))
      .catch((e) => fail(e.message));
  }, []);
  useEffect(() => {
    if (!photo) {
      show('');
      return;
    }
    const url = URL.createObjectURL(photo);
    show(url);
    return () => URL.revokeObjectURL(url);
  }, [photo]);
  const valid = new Set(contacts.map((c) => c.id));
  const picked = ids.filter((id) => valid.has(id));
  // Who actually gets it, like WhatsApp status privacy.
  const audienceIds =
    mode === 'contacts' ? contacts.map((c) => c.id) : mode === 'except' ? contacts.filter((c) => !picked.includes(c.id)).map((c) => c.id) : mode === 'only' ? picked : [];
  const count = mode === 'close' ? undefined : audienceIds.length;
  function choose(m: Mode) {
    setMode(m);
    pick(JSON.parse(localStorage.getItem('jw-audience-' + m) || '[]'));
    if (m === 'except' || m === 'only') setChoosing(true);
  }
  async function share() {
    localStorage.setItem('jw-audience', mode);
    localStorage.setItem('jw-audience-' + mode, JSON.stringify(picked));
    lock(true);
    fail('');
    try {
      let id;
      if (photo) {
        if (!['image/jpeg', 'image/png', 'image/webp'].includes(photo.type) || photo.size > 8388608)
          throw Error('Select a JPG, PNG or WebP under 8 MB.');
        const form = new FormData();
        form.append('file', photo);
        form.append('purpose', story ? 'STORY_IMAGE' : 'POST_IMAGE');
        id = (await api<{ id: number }>('/files', form)).id;
      }
      if (story)
        await api('/stories', {
          items: [{ mediaType: 'PHOTO', fileId: id, caption: text.trim() }],
          audience: mode === 'close' ? 'CLOSE' : mode === 'only' ? 'SELECTED' : 'CONTACTS',
          audienceIds: mode === 'close' ? [] : audienceIds,
          allowReplies: true,
        });
      else
        await api('/posts', { visibility: mode === 'only' ? 'SELECTED' : 'CONTACTS', audienceIds, body: text.trim(), imageFileId: id });
      done();
    } catch (e) {
      fail((e as Error).message);
      lock(false);
    }
  }
  return (
    <Panel
      title={story ? 'New story' : 'New post'}
      close={() => {
        if (!busy) close();
      }}
    >
      <p>{story ? 'Share a photo for 24 hours.' : 'Share an update.'}</p>
      <textarea
        className="field"
        rows={3}
        value={text}
        onChange={(e) => edit(e.target.value)}
        placeholder={story ? 'Add a caption' : 'What’s on your mind?'}
        maxLength={story ? 300 : 2000}
      />
      {src && <img className="preview" src={src} alt="Selected photo" />}
      <label className="photo-input">
        <ImagePlus />
        {photo ? 'Change photo' : 'Add photo'}
        <input
          type="file"
          disabled={busy}
          hidden
          accept="image/jpeg,image/png,image/webp"
          onChange={(e) => select(e.target.files?.[0])}
        />
      </label>
      <h3>Who can see this</h3>
      <div className="audience-modes" role="radiogroup">
        {(
          [
            ['contacts', 'My contacts', 'Everyone you chat with on Jhamgat'],
            ['except', 'My contacts except…', mode === 'except' && picked.length ? picked.length + ' excluded' : 'Hide it from some people'],
            ['only', 'Only share with…', mode === 'only' && picked.length ? picked.length + ' selected' : 'Pick the people who see it'],
            ...(story ? [['close', 'Close friends', 'Your close friends list']] : []),
          ] as [Mode, string, string][]
        ).map(([m, label, hint]) => (
          <button key={m} role="radio" aria-checked={mode === m} className={mode === m ? 'on' : ''} onClick={() => choose(m)}>
            <span className="dot" />
            <span>
              <b>{label}</b>
              <small>{hint}</small>
            </span>
            {(m === 'except' || m === 'only') && mode === m && (
              <u
                onClick={(e) => {
                  e.stopPropagation();
                  setChoosing(!choosing);
                }}
              >
                {choosing ? 'Done' : 'Change'}
              </u>
            )}
          </button>
        ))}
      </div>
      {choosing && (mode === 'except' || mode === 'only') && <Audience people={contacts} ids={picked} pick={pick} />}
      {error && <p className="notice">{error}</p>}
      <button
        className="primary"
        disabled={busy || count === 0 || (!photo && (story || !text.trim()))}
        onClick={share}
      >
        {busy ? 'Sharing…' : count === undefined ? 'Share with close friends' : 'Share with ' + count + (count === 1 ? ' person' : ' people')}
      </button>
    </Panel>
  );
}

function StoryView({ row, close }: { row: Tray; close: () => void }) {
  const [index, set] = useState(
      Math.max(
        0,
        row.stories.findIndex((s) => !s.seen),
      ),
    ),
    [body, edit] = useState(''),
    [status, report] = useState(''),
    [busy, lock] = useState(false);
  const s = row.stories[index],
    base = '/stories/' + s.id;
  const start = (s.trimStartMs || 0) / 1000;
  function move(n: number) {
    edit('');
    report('');
    set(n);
  }
  async function reply(emoji?: string) {
    lock(true);
    try {
      await api(base + (emoji ? '/react' : '/reply'), emoji ? { emoji } : { body: body.trim() });
      edit('');
      report('Sent in chat');
    } catch (e) {
      report((e as Error).message);
    } finally {
      lock(false);
    }
  }
  async function remove() {
    if (!confirm('Delete this story for everyone?')) return;
    try {
      await api(base, undefined, undefined, 'DELETE');
      close();
    } catch (e) {
      report((e as Error).message);
    }
  }
  function seen() {
    if (!s.mine && !s.seen) api(base + '/view', {}).catch(() => {});
  }
  return (
    <Panel title={row.user.name} close={close}>
      <div className="story-progress">
        {row.stories.map((item, i) => (
          <button
            key={item.id}
            disabled={busy}
            aria-label={'Story ' + (i + 1)}
            className={i <= index ? 'passed' : ''}
            onClick={() => move(i)}
          />
        ))}
      </div>
      <div className="story-media" key={s.id}>
        {s.mediaType === 'VIDEO' ? (
          <video
            controls
            playsInline
            src={file(s.fileId)}
            onLoadedMetadata={(e) => (e.currentTarget.currentTime = start)}
            onPlaying={seen}
            onTimeUpdate={(e) => {
              const v = e.currentTarget;
              if (s.durationMs && v.currentTime >= start + s.durationMs / 1000) {
                v.pause();
                v.currentTime = start;
              }
            }}
          />
        ) : (
          <img src={file(s.fileId)} onLoad={seen} alt="Story" />
        )}
        {s.overlayFileId && <img className="overlay" src={file(s.overlayFileId)} alt="" />}
        {index > 0 && (
          <button aria-label="Previous story" disabled={busy} onClick={() => move(index - 1)}>
            <ChevronLeft />
          </button>
        )}
        {index < row.stories.length - 1 && (
          <button className="next-story" disabled={busy} aria-label="Next story" onClick={() => move(index + 1)}>
            <ChevronRight />
          </button>
        )}
      </div>
      <p>{s.caption}</p>
      <small>
        {day(s.createdAt)} · {clock(s.createdAt)}
      </small>
      {s.mine ? (
        <div className="post-actions">
          {s.viewCount || 0} views
          <button className="push" onClick={remove}>
            <Trash2 />
            Delete story
          </button>
        </div>
      ) : (
        s.allowReplies && (
          <div className="composer">
            <input
              value={body}
              placeholder="Reply in chat"
              onChange={(e) => edit(e.target.value)}
              maxLength={1000}
            />
            <button disabled={busy} title="Send heart in chat" onClick={() => reply('❤️')}>
              <Heart />
            </button>
            <button aria-label="Send reply" disabled={busy || !body.trim()} onClick={() => reply()}>
              <Send />
            </button>
          </div>
        )
      )}
      {status && <p>{status}</p>}
    </Panel>
  );
}

function FeedItem({ post, remove }: { post: Post; remove: () => void }) {
  const [p, set] = useState(post),
    [text, edit] = useState(''),
    [busy, lock] = useState(false),
    [error, fail] = useState(''),
    [show, toggle] = useState(false);
  const base = '/posts/' + p.id;
  useEffect(() => set((old) => ({ ...old, ...post })), [post]);
  async function action(type: 'support' | 'comments' | 'write' | 'delete') {
    if (type === 'delete' && !confirm('Delete this post for everyone?')) return;
    lock(true);
    fail('');
    try {
      if (type === 'delete') {
        await api(base, undefined, undefined, 'DELETE');
        remove();
        return;
      }
      if (type === 'support') {
        if (p.supported) await api(base + '/support', undefined, undefined, 'DELETE');
        else await api(base + '/support', {});
      }
      if (type === 'write') {
        await api(base + '/comments', { body: text.trim() });
        edit('');
      }
      if (type === 'comments') toggle(true);
      set(await api<Post>(base));
    } catch (e) {
      fail((e as Error).message);
    } finally {
      lock(false);
    }
  }
  return (
    <section className="post">
      <header>
        <Avatar person={p.author} />
        <span>
          <b>{p.author?.name}</b>
          <small>
            {day(p.createdAt)} · {clock(p.createdAt)} {p.place && ' · ' + p.place}
          </small>
        </span>
        {p.mine && (
          <button className="push post-delete" disabled={busy} aria-label="Delete post" title="Delete post" onClick={() => action('delete')}>
            <Trash2 />
            Delete
          </button>
        )}
      </header>
      <div className="post-body">{p.body}</div>
      {p.imageFileId && <img loading="lazy" src={file(p.imageFileId)} alt="Post photo" />}
      {p.videoFileId && <video controls preload="metadata" src={file(p.videoFileId)} />}
      <div className="post-actions">
        <button disabled={busy} aria-pressed={p.supported} onClick={() => action('support')}>
          <Heart fill={p.supported ? 'currentColor' : 'none'} />
          {p.supportCount || 0} Support
        </button>
        <button disabled={busy} onClick={() => (show ? toggle(false) : action('comments'))}>
          <MessageCircle />
          {p.commentCount || 0} Comments
        </button>
      </div>
      {show && (
        <>
          {p.comments?.map((c) => (
            <p className="comment" key={c.id}>
              <b>{c.author?.name}</b> {c.body}
            </p>
          ))}
          <form
            className="composer"
            onSubmit={(e) => {
              e.preventDefault();
              if (!busy && text.trim()) action('write');
            }}
          >
            <input
              placeholder="Add a comment"
              maxLength={1000}
              value={text}
              onChange={(e) => edit(e.target.value)}
            />
            <button aria-label="Post comment" disabled={busy || !text.trim()}>
              <Send />
            </button>
          </form>
        </>
      )}
      {error && <p className="notice">{error}</p>}
    </section>
  );
}

export function Community() {
  const [posts, set] = useState<Post[]>([]),
    [tray, stories] = useState<Stories>(),
    [selected, view] = useState<Tray>(),
    [draft, create] = useState<'story' | 'post'>(),
    [next, page] = useState<number>(),
    [scope, filter] = useState('ALL'),
    [error, fail] = useState(''),
    [busy, lock] = useState(false);
  const revision = useRef(0);
  function update() {
    api<Stories>('/stories')
      .then(stories)
      .catch(() => stories(undefined));
  }
  async function load(before?: number) {
    const n = ++revision.current;
    lock(true);
    fail('');
    try {
      const data = await api<{ posts: Post[]; nextBefore?: number }>(
        '/feed?scope=' + scope + (before ? '&before=' + before : ''),
      );
      if (n === revision.current) {
        set((prev) => (before ? [...prev, ...data.posts] : data.posts));
        page(data.nextBefore);
      }
    } catch (e) {
      if (n === revision.current) fail((e as Error).message);
    } finally {
      if (n === revision.current) lock(false);
    }
  }
  useEffect(() => {
    update();
  }, []);
  useEffect(() => {
    set([]);
    page(undefined);
    load();
  }, [scope]);
  const rows = [...(tray?.me?.stories.length ? [tray.me] : []), ...(tray?.people || [])];
  return (
    <main className="money social">
      <div className="wrap">
        <header>
          <h1>Community</h1>
          <button
            aria-label="Refresh community"
            disabled={busy}
            onClick={() => {
              update();
              load();
            }}
          >
            <RefreshCw />
          </button>
          <button className="primary" onClick={() => create('post')}>
            <Plus />
            New post
          </button>
        </header>
        <section className="tray">
          <h2>Stories</h2>
          {tray?.enabled ? (
            <div className="rings">
              <button onClick={() => create('story')}>
                <span>
                  <Plus />
                </span>
                Add story
              </button>
              {rows
                .filter((row) => row.stories.length)
                .map((row) => (
                  <button key={row.user.id} className={row.allSeen ? 'seen-ring' : ''} onClick={() => view(row)}>
                    <span>
                      <Avatar person={row.user} size={54} />
                    </span>
                    <b>{row.user.name}</b>
                  </button>
                ))}
            </div>
          ) : (
            <p>
              {tray
                ? 'Stories aren’t enabled for this account yet.'
                : 'Stories unavailable. Refresh to try again.'}
            </p>
          )}
        </section>
        <div className="filters">
          {['ALL', 'MINE'].map((s) => (
            <button key={s} className={scope === s ? 'active' : ''} onClick={() => filter(s)}>
              {s === 'ALL' ? 'Feed' : 'My posts'}
            </button>
          ))}
        </div>
        {posts.map((post) => (
          <FeedItem key={post.id} post={post} remove={() => set((old) => old.filter((p) => p.id !== post.id))} />
        ))}
        {busy ? (
          <p>Loading posts…</p>
        ) : error ? (
          <button onClick={() => load()}>{error} Retry</button>
        ) : next ? (
          <button onClick={() => load(next)}>Load more</button>
        ) : (
          !posts.length && <p>No posts here yet.</p>
        )}
        {selected && (
          <StoryView
            row={selected}
            close={() => {
              view(undefined);
              update();
            }}
          />
        )}
        {draft && (
          <Share
            story={draft === 'story'}
            close={() => create(undefined)}
            done={() => {
              create(undefined);
              update();
              load();
            }}
          />
        )}
      </div>
    </main>
  );
}
