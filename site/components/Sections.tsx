'use client';

import { AnimatePresence, animate, motion, useInView, useMotionValueEvent, useScroll, useSpring, useTransform, type MotionValue } from 'motion/react';
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { LiveChat, Phone, screenFor } from './Phone';

const ease = [0.25, 0.1, 0.25, 1] as const;

/* ------------------------------------------------------------------ nav */

export function Nav({ playUrl }: { playUrl: string }) {
  const [open, setOpen] = useState(false);
  const links = [['#explore', 'Explore AI'], ['#features', 'Features'], ['#split', 'Split'], ['#money', 'My Money'], ['#nepal', 'Made for Nepal'], ['#desktop', 'Mac & Windows'], ['#faq', 'Support']];
  return (
    <>
      <nav className="nav">
        <div className="wrap">
          <a href="#top" className="logo"><img src="/brand/symbol.webp" alt="" />Jhamgat</a>
          <div className="menu">{links.map(([h, l]) => <a key={h} href={h}>{l}</a>)}</div>
          <a className="pill small" href="#desktop">Download</a>
          <button className="burger" aria-label="Menu" aria-expanded={open} onClick={() => setOpen(!open)}>
            <svg width="18" height="18" viewBox="0 0 18 18" stroke="#e8e8ed" strokeWidth="1.4">{open ? <path d="M3 3l12 12M15 3L3 15" /> : <path d="M2 6h14M2 12h14" />}</svg>
          </button>
        </div>
      </nav>
      <AnimatePresence>
        {open && (
          <motion.div className="sheet" initial={{ opacity: 0, y: -10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
            {links.map(([h, l], i) => (
              <motion.a key={h} href={h} onClick={() => setOpen(false)} initial={{ opacity: 0, y: -8 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 0.04 * i }}>{l}</motion.a>
            ))}
            <a href={playUrl} style={{ color: '#2ee0b2' }}>Download on Google Play</a>
            <a href="#desktop" onClick={() => setOpen(false)} style={{ color: '#2ee0b2' }}>Download for Mac or Windows</a>
          </motion.div>
        )}
      </AnimatePresence>
    </>
  );
}

/* ------------------------------------------------------------------ hero: words, then the phone rises out of it */

type Hero = { title?: string; highlight?: string; subtitle?: string; nepali?: string; playUrl?: string; note?: string };

export function HeroSection({ h }: { h: Hero }) {
  const ref = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start start', 'end start'] });
  const textY = useTransform(scrollYProgress, [0, 0.5], [0, -60]);
  const textO = useTransform(scrollYProgress, [0, 0.35], [1, 0]);
  const textS = useTransform(scrollYProgress, [0, 0.5], [1, 0.92]);
  const phoneS = useSpring(useTransform(scrollYProgress, [0, 0.6], [0.92, 1.08]), { stiffness: 120, damping: 30 });
  const phoneY = useTransform(scrollYProgress, [0, 0.6], [40, -40]);
  const notes = (h.note ?? '').split('·').map((s) => s.trim()).filter(Boolean);
  return (
    <header className="hero dark" id="top" ref={ref}>
      <motion.div className="wrap" style={{ y: textY, opacity: textO, scale: textS }}>
        <motion.h1 className="headline" initial={{ opacity: 0, y: 24 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 1, ease }}>
          {h.title}<br /><span style={{ color: '#2ee0b2' }}>{h.highlight}</span>
        </motion.h1>
        <motion.p className="sub" style={{ maxWidth: 720, marginLeft: 'auto', marginRight: 'auto' }} initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 1, delay: 0.15, ease }}>{h.subtitle}</motion.p>
        {h.nepali && <motion.p className="np" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 0.35, duration: 1 }}>{h.nepali}</motion.p>}
        <motion.div className="links" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 0.45, duration: 1 }}>
          <a className="pill" href={h.playUrl} target="_blank" rel="noopener" style={{ color: '#fff', textDecoration: 'none' }}>Download free</a>
          <a className="chev" href="#features" style={{ alignSelf: 'center' }}>See how it works</a>
        </motion.div>
        {notes.length > 0 && <motion.div className="meta" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 0.6 }}>{notes.map((n) => <span key={n}>{n}</span>)}</motion.div>}
      </motion.div>
      <motion.div className="heroPhone" style={{ scale: phoneS, y: phoneY }} initial={{ opacity: 0, y: 120 }} animate={{ opacity: 1, y: 40 }} transition={{ duration: 1.4, delay: 0.3, ease }}>
        <Phone><LiveChat /></Phone>
      </motion.div>
    </header>
  );
}

/* ------------------------------------------------------------------ words that light up as you scroll */

export function ScrollWords({ text, dim = '#3a3a3c', lit = '#f5f5f7' }: { text: string; dim?: string; lit?: string }) {
  const ref = useRef<HTMLParagraphElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start 85%', 'end 45%'] });
  const words = text.split(' ');
  return (
    <p ref={ref}>
      {words.map((w, i) => <Word key={i} p={scrollYProgress} at={i / words.length} span={1.5 / words.length} dim={dim} lit={lit}>{w}</Word>)}
    </p>
  );
}

function Word({ children, p, at, span, dim, lit }: { children: string; p: MotionValue<number>; at: number; span: number; dim: string; lit: string }) {
  const color = useTransform(p, [at, at + span], [dim, lit]);
  return <motion.span style={{ color }}>{children} </motion.span>;
}

/* ------------------------------------------------------------------ the pinned phone: every feature, one scroll */

type Feature = { icon: string; title: string; text: string };
const TINT: Record<string, string> = {
  chat: '47,107,255', split: '255,107,61', pay: '20,199,154', money: '59,91,219', calendar: '245,163,0',
  feed: '230,57,155', plan: '122,90,248', avatar: '251,113,133', call: '34,211,238',
};

export function FeatureShow({ items, qr }: { items: Feature[]; qr?: string }) {
  const ref = useRef<HTMLDivElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start start', 'end end'] });
  const [i, setI] = useState(0);
  useMotionValueEvent(scrollYProgress, 'change', (v) => setI(Math.min(items.length - 1, Math.max(0, Math.floor(v * items.length * 0.999)))));
  // The phone turns a little and breathes as the story moves on, but never leaves the middle.
  const rot = useSpring(useTransform(scrollYProgress, (v) => Math.sin(v * Math.PI * items.length) * 7), { stiffness: 80, damping: 20 });
  const scale = useSpring(useTransform(scrollYProgress, [0, 0.06, 0.94, 1], [0.9, 1, 1, 0.94]), { stiffness: 100, damping: 24 });
  const f = items[i];
  return (
    <section className="show dark" id="features" ref={ref} style={{ height: `${items.length * 90 + 40}vh`, padding: 0 }}>
      <div className="showPin">
        <div className="halo" style={{ background: `radial-gradient(60% 50% at 50% 55%, rgba(${TINT[f?.icon] ?? '46,224,178'},.22), transparent 70%)` }} />
        <div className="showGrid">
          <div className="showText left">
            <AnimatePresence mode="wait">
              <motion.div key={i} initial={{ opacity: 0, y: 30 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0, y: -30 }} transition={{ duration: 0.5, ease }}>
                <div className="big">{String(i + 1).padStart(2, '0')}</div>
                <div className="num" style={{ marginTop: 14 }}>of {String(items.length).padStart(2, '0')}</div>
              </motion.div>
            </AnimatePresence>
          </div>
          <motion.div style={{ rotateY: rot, scale, transformPerspective: 1400 }}>
            <Phone>
              {items.map((it, k) => (
                <motion.div key={k} className="layer" initial={false}
                  animate={{ opacity: k === i ? 1 : 0, scale: k === i ? 1 : 1.04, filter: k === i ? 'blur(0px)' : 'blur(6px)' }}
                  transition={{ duration: 0.55, ease }}>
                  {screenFor(it.icon, qr)}
                </motion.div>
              ))}
            </Phone>
          </motion.div>
          <div className="showText right">
            <AnimatePresence mode="wait">
              <motion.div key={i} initial={{ opacity: 0, x: 30 }} animate={{ opacity: 1, x: 0 }} exit={{ opacity: 0, x: -20 }} transition={{ duration: 0.5, ease }}>
                <div className="num">{f?.icon === 'money' ? 'Private' : 'Feature'}</div>
                <h3>{f?.title}</h3>
                <p>{f?.text}</p>
              </motion.div>
            </AnimatePresence>
          </div>
        </div>
        <div className="dots">{items.map((_, k) => <span key={k} className={k === i ? 'on' : ''} />)}</div>
      </div>
    </section>
  );
}

/* ------------------------------------------------------------------ fade up once */

export function Rise({ children, delay = 0, className, style }: { children: ReactNode; delay?: number; className?: string; style?: React.CSSProperties }) {
  return (
    <motion.div className={className} style={style} initial={{ opacity: 0, y: 40 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true, margin: '-60px' }} transition={{ duration: 0.9, delay, ease }}>
      {children}
    </motion.div>
  );
}

/* ------------------------------------------------------------------ horizontal gallery */

export function Gallery({ children }: { children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const go = (d: number) => ref.current?.scrollBy({ left: d * 392, behavior: 'smooth' });
  return (
    <>
      <div className="gallery" ref={ref}>{children}</div>
      <div className="gNav">
        <button aria-label="Previous" onClick={() => go(-1)}>‹</button>
        <button aria-label="Next" onClick={() => go(1)}>›</button>
      </div>
    </>
  );
}

/* ------------------------------------------------------------------ split playground */

const FRIENDS = [
  { k: 'dhaka-topi-dai', n: 'You' }, { k: 'teej-didi', n: 'Asha' }, { k: 'trekker', n: 'Milan' },
  { k: 'kite-kid', n: 'Riya' }, { k: 'sherpa-dai', n: 'Pasang' }, { k: 'newari-didi', n: 'Sujata' },
];

export function SplitPlayground() {
  const [amount, setAmount] = useState(3600);
  const [inIds, setIn] = useState<Set<number>>(new Set([0, 1, 2, 3]));
  const [burst, setBurst] = useState(0);
  const people = FRIENDS.filter((_, i) => inIds.has(i));
  const shares = useMemo(() => {
    const n = Math.max(1, people.length), paisa = amount * 100, base = Math.floor(paisa / n);
    return people.map((_, i) => (base + (i === 0 ? paisa - base * n : 0)) / 100); // the remainder goes to the first person, like the app
  }, [amount, people.length]); // eslint-disable-line react-hooks/exhaustive-deps
  const toggle = (i: number) => setIn((s) => {
    const n = new Set(s);
    if (n.has(i) && n.size > 1) n.delete(i); else n.add(i);
    return n;
  });
  return (
    <div className="play">
      <Rise className="panel">
        <div className="lab">The bill</div>
        <div className="amount">NPR {amount.toLocaleString('en-IN')}</div>
        <input className="range" type="range" min={100} max={20000} step={50} value={amount} onChange={(e) => setAmount(Number(e.target.value))} aria-label="Bill amount" />
        <div className="lab" style={{ marginTop: 18 }}>Who was there</div>
        <div className="people">
          {FRIENDS.map((f, i) => (
            <motion.button key={f.k} whileTap={{ scale: 0.88 }} className={`person ${inIds.has(i) ? 'on' : 'off'}`} onClick={() => toggle(i)} aria-pressed={inIds.has(i)}>
              <img loading="lazy" decoding="async" src={`/avatars/${f.k}.webp`} alt="" />{f.n}
            </motion.button>
          ))}
        </div>
        <button className="pill" onClick={() => setBurst((b) => b + 1)}>Split it</button>
      </Rise>
      <Rise className="panel" delay={0.1}>
        <div className="lab">Everyone pays</div>
        <div style={{ marginTop: 8 }}>
          <AnimatePresence initial={false}>
            {people.map((p, i) => (
              <motion.div layout key={p.k} className="share" initial={{ opacity: 0, height: 0 }} animate={{ opacity: 1, height: 'auto' }} exit={{ opacity: 0, height: 0 }} transition={{ duration: 0.35, ease }}>
                <img loading="lazy" decoding="async" src={`/avatars/${p.k}.webp`} alt="" />
                <span style={{ fontWeight: 500 }}>{p.n}</span>
                <b><Num v={shares[i] ?? 0} /></b>
              </motion.div>
            ))}
          </AnimatePresence>
        </div>
        <p style={{ color: 'var(--ink3)', fontSize: 14, marginTop: 18 }}>In the app each person pays by QR in their own banking app, and you confirm. Exact amounts and shares work too.</p>
      </Rise>
      <Confetti fire={burst} />
    </div>
  );
}

/** A number that rolls to its new value. */
function Num({ v }: { v: number }) {
  const [shown, setShown] = useState(v);
  const prev = useRef(v);
  useEffect(() => {
    const c = animate(prev.current, v, { duration: 0.5, ease: 'easeOut', onUpdate: setShown });
    prev.current = v;
    return () => c.stop();
  }, [v]);
  const cents = v % 1 !== 0;
  return <>NPR {shown.toLocaleString('en-IN', { maximumFractionDigits: cents ? 2 : 0, minimumFractionDigits: cents ? 2 : 0 })}</>;
}

function Confetti({ fire }: { fire: number }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    if (!fire || !ref.current) return;
    const c = ref.current, g = c.getContext('2d')!;
    c.width = innerWidth; c.height = innerHeight;
    const colors = ['#0a8f78', '#2ee0b2', '#e6399b', '#f5c542', '#3b5bdb', '#ff6b3d', '#dc143c'];
    const ps = Array.from({ length: 160 }, () => ({
      x: innerWidth / 2, y: innerHeight * 0.65, vx: (Math.random() - 0.5) * 20, vy: -Math.random() * 20 - 6,
      r: Math.random() * 7 + 4, c: colors[(Math.random() * colors.length) | 0], a: Math.random() * 6, va: (Math.random() - 0.5) * 0.4,
    }));
    let frame = 0, id = 0;
    const tick = () => {
      g.clearRect(0, 0, c.width, c.height);
      for (const p of ps) {
        p.vy += 0.5; p.vx *= 0.99; p.x += p.vx; p.y += p.vy; p.a += p.va;
        g.save(); g.translate(p.x, p.y); g.rotate(p.a); g.fillStyle = p.c; g.fillRect(-p.r / 2, -p.r / 4, p.r, p.r / 2); g.restore();
      }
      if (++frame < 150) id = requestAnimationFrame(tick); else g.clearRect(0, 0, c.width, c.height);
    };
    tick();
    return () => cancelAnimationFrame(id);
  }, [fire]);
  return <canvas ref={ref} className="confetti" aria-hidden />;
}

/* ------------------------------------------------------------------ avatar wall: rows glide in opposite directions */

export function AvatarWall({ keys }: { keys: string[] }) {
  const ref = useRef<HTMLDivElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start end', 'end start'] });
  const rows = [0, 1, 2, 3, 4, 5].map((r) => keys.slice(r * 11, r * 11 + 11)).filter((r) => r.length);
  return (
    <div ref={ref} style={{ marginTop: 70, display: 'grid', gap: 16 }}>
      {rows.map((row, r) => <WallRow key={r} row={row} p={scrollYProgress} dir={r % 2 ? 1 : -1} />)}
    </div>
  );
}

function WallRow({ row, p, dir }: { row: string[]; p: MotionValue<number>; dir: number }) {
  const x = useTransform(p, [0, 1], [`${-6 * dir}%`, `${6 * dir}%`]);
  return (
    <motion.div className="wall" style={{ x, marginTop: 0 }}>
      {row.map((k, i) => <img key={k} src={`/avatars/${k}.webp`} alt="" loading="lazy" decoding="async" className={i > 5 ? 'hideSm' : ''} />)}
    </motion.div>
  );
}

/* ------------------------------------------------------------------ my money */

export function MoneyVisual() {
  const ref = useRef<HTMLDivElement>(null);
  const seen = useInView(ref, { once: true, amount: 0.4 });
  const segs = [['#ff6b3d', 34, 'Food'], ['#22d3ee', 20, 'Transport'], ['#e6399b', 18, 'Shopping'], ['#a78bfa', 16, 'Rent'], ['#2ee0b2', 12, 'Health']] as const;
  let acc = 0;
  const spend: Record<number, string> = { 3: '−450', 6: '−1.2k', 9: '−300', 12: '+25k', 15: '−800', 17: '−2.1k', 21: '−600', 24: '−350' };
  return (
    <div ref={ref}>
      <div className="donut">
        <svg viewBox="0 0 42 42" width="300" height="300" style={{ transform: 'rotate(-90deg)' }}>
          <circle cx="21" cy="21" r="15.9" fill="none" stroke="#1c1c1e" strokeWidth="4.2" />
          {segs.map(([c, p], i) => {
            const off = acc;
            acc += p;
            return <circle key={c} cx="21" cy="21" r="15.9" fill="none" stroke={c} strokeWidth="4.2" strokeDasharray={seen ? `${p - 1.2} ${100 - p + 1.2}` : '0 100'} strokeDashoffset={-off} style={{ transition: `stroke-dasharray 1.1s cubic-bezier(.25,.1,.25,1) ${0.12 * i}s` }} />;
          })}
        </svg>
        <div className="c">
          <div>
            <div style={{ fontSize: 14, color: '#86868b' }}>Spent in Kartik</div>
            <div style={{ fontSize: 40, fontWeight: 700, letterSpacing: '-.04em' }}>NPR 18.4k</div>
            <div style={{ fontSize: 14, color: '#2ee0b2' }}>28% under budget</div>
          </div>
        </div>
      </div>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '6px 16px', justifyContent: 'center', marginTop: 16, fontSize: 13, color: '#a1a1a6' }}>
        {segs.map(([c, p, n]) => <span key={n}><span style={{ display: 'inline-block', width: 8, height: 8, borderRadius: 4, background: c, marginRight: 6 }} />{n} {p}%</span>)}
      </div>
      {/* 1 Kartik 2083 = Sunday 18 Oct 2026; 30 days (checked with nepali_utils, as in the app). */}
      <div className="cal">
        {['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((d, i) => <div key={i} style={{ background: 'none', fontSize: 11, color: '#6e6e73' }}>{d}</div>)}
        {Array.from({ length: 30 }, (_, i) => i + 1).map((d) => (
          <motion.div key={d} className={d === 8 ? 'today' : ''} initial={{ opacity: 0, scale: 0.7 }} animate={seen ? { opacity: 1, scale: 1 } : {}} transition={{ delay: 0.3 + d * 0.012, duration: 0.4 }}>
            {d}{spend[d] && <em style={{ color: d === 8 ? '#000' : spend[d].startsWith('+') ? '#2ee0b2' : undefined }}>{spend[d]}</em>}
          </motion.div>
        ))}
      </div>
    </div>
  );
}

/** Counts up once when on screen. */
export function CountUp({ to, prefix = '', suffix = '' }: { to: number; prefix?: string; suffix?: string }) {
  const ref = useRef<HTMLSpanElement>(null);
  const seen = useInView(ref, { once: true });
  const [v, setV] = useState(0);
  useEffect(() => {
    if (!seen) return;
    const c = animate(0, to, { duration: 1.6, ease: [0.25, 0.1, 0.25, 1], onUpdate: (n) => setV(Math.round(n)) });
    return () => c.stop();
  }, [seen, to]);
  return <span ref={ref}>{prefix}{v.toLocaleString('en-IN')}{suffix}</span>;
}

/* ------------------------------------------------------------------ download: the phone rises at the end */

export function DownloadPhone() {
  const ref = useRef<HTMLDivElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start end', 'end end'] });
  const y = useTransform(scrollYProgress, [0, 1], [220, 0]);
  return (
    <div ref={ref} style={{ display: 'flex', justifyContent: 'center', marginTop: 60, height: 440, overflow: 'hidden' }}>
      <motion.div style={{ y }}><Phone>{screenFor('feed')}</Phone></motion.div>
    </div>
  );
}

/* ------------------------------------------------------------------ faq */

export function Faq({ items }: { items: { q: string; a: string }[] }) {
  const [open, setOpen] = useState<number | null>(null);
  return (
    <div className="faq">
      {items.map((it, i) => (
        <div key={i} className={`qa ${open === i ? 'open' : ''}`}>
          <button onClick={() => setOpen(open === i ? null : i)} aria-expanded={open === i}>{it.q}<i>+</i></button>
          <AnimatePresence initial={false}>
            {open === i && (
              <motion.div initial={{ height: 0, opacity: 0 }} animate={{ height: 'auto', opacity: 1 }} exit={{ height: 0, opacity: 0 }} transition={{ duration: 0.35, ease }} style={{ overflow: 'hidden' }}>
                <div className="a">{it.a}</div>
              </motion.div>
            )}
          </AnimatePresence>
        </div>
      ))}
    </div>
  );
}

/** An official post's photo; disappears instead of showing a broken image. */
export function NewsPhoto({ id }: { id: number }) {
  const [ok, setOk] = useState(true);
  if (!ok) return null;
  return <img className="photo" src={`/news-image/${id}.webp`} alt="" loading="lazy" decoding="async" onError={() => setOk(false)} />;
}
