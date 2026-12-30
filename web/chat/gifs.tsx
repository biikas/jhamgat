import { useEffect, useState } from 'react';
import { Search, X } from 'lucide-react';
type Category = { name: string; items: [string, string][] };
type Gif = { title: string; gif: string; preview: string };
export function GifBrowser({ choose, close }: { choose: (gif: string) => void; close: () => void }) {
  const [cats, set] = useState<Category[]>([]),
    [q, search] = useState(''),
    [tab, select] = useState('All'),
    [remote, results] = useState<Gif[]>([]),
    [failed, fail] = useState(false);
  const [hover, animate] = useState('');
  const [tenor, enable] = useState(false),
    [credit, setCredit] = useState('');
  useEffect(() => {
    fetch('/jhamgat-media/gifs/catalog.json')
      .then((r) => r.json())
      .then((c) => {
        set(c.categories);
        setCredit(c.credit);
      })
      .catch(() => fail(true));
  }, []);
  useEffect(() => {
    const abort = new AbortController();
    results([]);
    const timer = setTimeout(async () => {
      try {
        const response = await fetch('/api/gifs/search?q=' + encodeURIComponent(q.trim()), {
          signal: abort.signal,
        });
        const data = await response.json();
        if (!abort.signal.aborted && data.enabled) {
          enable(true);
          results(
            data.results.filter(
              (item: Gif) =>
                item.gif.startsWith('https://media.tenor.com/') &&
                item.preview.startsWith('https://media.tenor.com/'),
            ),
          );
        }
      } catch {}
    }, 550);
    return () => {
      clearTimeout(timer);
      abort.abort();
    };
  }, [q]);
  const local = cats
    .filter((c) => tab === 'All' || tab === c.name)
    .flatMap((c) => c.items)
    .filter(([, name]) => name.toLowerCase().includes(q.trim().toLowerCase()))
    .map(([code, title]) => ({
      title,
      gif: 'noto/' + code,
      preview: '/jhamgat-media/gifs/noto/t/' + code + '.webp',
    }));
  const items =
    tab === 'Tenor' ? remote : tab === 'All' ? [...local.slice(0, 18), ...remote, ...local.slice(18)] : local;
  return (
    <section className="gif-browser">
      <header>
        <h2>GIFs</h2>
        <button aria-label="Close GIFs" onClick={close}>
          <X />
        </button>
      </header>
      <label className="search">
        <Search />
        <input
          autoFocus
          value={q}
          onChange={(e) => {
            search(e.target.value);
            select('All');
          }}
          maxLength={50}
          placeholder="Search GIFs"
        />
      </label>
      <div className="filters">
        {['All', ...(tenor ? ['Tenor'] : []), ...cats.map((c) => c.name)].map((name) => (
          <button
            key={name}
            className={tab === name ? 'active' : ''}
            onClick={() => {
              select(name);
              if (name !== 'Tenor') search('');
            }}
          >
            {name}
          </button>
        ))}
      </div>
      <div className="gif-results" key={tab + q}>
        {items.map(({ gif, preview, title }, i) => (
          <button
            key={gif + i}
            title={title}
            aria-label={title}
            onPointerEnter={() => animate(gif)}
            onPointerLeave={() => animate('')}
            onClick={() => choose(gif)}
          >
            {gif.startsWith('noto/') && hover !== gif ? (
              <span>
                {String.fromCodePoint(
                  ...gif
                    .slice(5)
                    .split('_')
                    .map((c) => parseInt(c, 16)),
                )}
              </span>
            ) : (
              <img
                loading="lazy"
                alt={title}
                src={gif.startsWith('noto/') ? '/animation/' + gif.slice(5) : preview}
              />
            )}
          </button>
        ))}
        {!items.length && (
          <p>{failed ? 'Couldn’t load GIFs.' : !cats.length ? 'Loading GIFs…' : 'No matches yet.'}</p>
        )}
      </div>
      <small>
        {credit}
        {tenor ? ' · Powered by Tenor' : ''}
      </small>
    </section>
  );
}
