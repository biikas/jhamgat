'use client';
import { useEffect, useRef, useState } from 'react';
import { api } from './net';

let catalog: any = null;

/** Jhamgat's animated emoji GIFs, plus Tenor search when the server has it switched on. */
export default function GifPicker({ onPick, onClose }: { onPick: (gif: string) => void; onClose: () => void }) {
  const [cat, setCat] = useState(0);
  const [q, setQ] = useState('');
  const [data, setData] = useState<any>(catalog);
  const [tenor, setTenor] = useState<any[] | null>(null);
  const timer = useRef<number>(0);

  useEffect(() => {
    if (!catalog) fetch('/media/gifs/catalog.json').then((r) => r.json()).then((c) => { catalog = c; setData(c); }).catch(() => null);
  }, []);

  useEffect(() => {
    clearTimeout(timer.current);
    if (!q.trim()) { setTenor(null); return; }
    timer.current = window.setTimeout(() => {
      api(`/api/gifs/search?q=${encodeURIComponent(q.trim())}`).then((r) => setTenor(r.enabled ? r.results : null)).catch(() => setTenor(null));
    }, 450);
  }, [q]);

  const ql = q.trim().toLowerCase();
  const items: any[] = !data ? [] : ql
    ? data.categories.flatMap((c: any) => c.items).filter((i: any) => String(i[1]).includes(ql))
    : data.categories[cat]?.items || [];

  return (
    <div className="gif-picker" onKeyDown={(e) => e.key === 'Escape' && onClose()}>
      <div className="gif-top">
        <input autoFocus placeholder="Search GIFs" value={q} onChange={(e) => setQ(e.target.value)} />
        <button className="icon-btn" aria-label="Close" onClick={onClose}>✕</button>
      </div>
      {!ql && data && (
        <div className="gif-cats">
          {data.categories.map((c: any, i: number) => <button key={c.name} className={i === cat ? 'on' : ''} onClick={() => setCat(i)}>{c.name}</button>)}
        </div>
      )}
      <div className="gif-grid">
        {tenor?.map((g) => <button key={g.gif} className="tenor" onClick={() => onPick(g.gif)}><img src={g.preview} alt={g.title} loading="lazy" /></button>)}
        {items.map((i: any) => <button key={i[0]} title={i[1]} onClick={() => onPick(`noto/${i[0]}`)}><img src={`/media/gifs/noto/t/${i[0]}.webp`} alt={i[1]} loading="lazy" /></button>)}
        {data && !items.length && !tenor?.length && <p className="muted pad">No GIFs for “{q}”.</p>}
      </div>
      <div className="gif-credit">{data?.credit}{tenor ? ' · Search by Tenor' : ''}</div>
    </div>
  );
}
