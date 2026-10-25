'use client';

import { AnimatePresence, motion, useScroll, useSpring, useTransform } from 'motion/react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { Magnetic, SplitWords } from './Fx';
import { LiveChat, Phone, ScreenBill, ScreenChat, ScreenMoney, ScreenPay } from './Phone';

/* ------------------------------------------------------------------ nav */

export function Nav({ cta, playUrl }: { cta: string; playUrl: string }) {
  const [scrolled, setScrolled] = useState(false);
  const [open, setOpen] = useState(false);
  useEffect(() => {
    const on = () => setScrolled(scrollY > 20);
    on();
    addEventListener('scroll', on, { passive: true });
    return () => removeEventListener('scroll', on);
  }, []);
  const links = [['#features', 'Features'], ['#how', 'How it works'], ['#money', 'My Money'], ['#news', 'News'], ['#faq', 'FAQ']];
  return (
    <>
      <nav className={`nav ${scrolled ? 'scrolled' : ''}`}>
        <div className="wrap">
          <a href="#top" className="brand display"><img src="/brand/symbol.png" alt="" />Jhamgat</a>
          <div className="links">{links.map(([h, l]) => <a key={h} href={h}>{l}</a>)}</div>
          <Magnetic className="btn primary small getBtn" href={playUrl}>{cta.replace('Get it on ', '').length < 14 ? cta : 'Get the app'}</Magnetic>
          <button className="burger" aria-label="Menu" onClick={() => setOpen(true)}>☰</button>
        </div>
      </nav>
      <AnimatePresence>
        {open && (
          <motion.div className="mobileMenu display" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}>
            <button aria-label="Close" style={{ position: 'absolute', top: 24, right: 24, fontSize: 30 }} onClick={() => setOpen(false)}>✕</button>
            {links.map(([h, l], i) => (
              <motion.a key={h} href={h} onClick={() => setOpen(false)} initial={{ x: -30, opacity: 0 }} animate={{ x: 0, opacity: 1 }} transition={{ delay: 0.05 * i }}>{l}</motion.a>
            ))}
            <a className="btn primary" href={playUrl} style={{ alignSelf: 'flex-start', marginTop: 20 }}>Get the app</a>
          </motion.div>
        )}
      </AnimatePresence>
    </>
  );
}

/* ------------------------------------------------------------------ hero */

type Hero = { badge?: string; title?: string; highlight?: string; subtitle?: string; nepali?: string; cta?: string; playUrl?: string; note?: string };

export function HeroSection({ h, qrSvg }: { h: Hero; qrSvg: string }) {
  const stage = useRef<HTMLDivElement>(null);
  const [tilt, setTilt] = useState({ x: 0, y: 0 });
  const { scrollY } = useScroll();
  const lift = useSpring(useTransform(scrollY, [0, 600], [0, -80]), { stiffness: 80, damping: 20 });
  const turn = useSpring(useTransform(scrollY, [0, 600], [0, 18]), { stiffness: 80, damping: 20 });
  useEffect(() => {
    if (matchMedia('(pointer: coarse)').matches) return;
    const move = (e: PointerEvent) => setTilt({ x: (e.clientX / innerWidth - 0.5) * 2, y: (e.clientY / innerHeight - 0.5) * 2 });
    addEventListener('pointermove', move, { passive: true });
    return () => removeEventListener('pointermove', move);
  }, []);
  const chips = [
    { style: { top: 60, left: -10 }, ic: '🧾', bg: '#ff8a3d', t: 'NPR 600 each', s: 'Split 3 ways', d: 0 },
    { style: { top: 210, right: -30 }, ic: '✓✓', bg: '#7360f2', t: 'Seen', s: 'by Asha & Milan', d: 1.2 },
    { style: { bottom: 160, left: -40 }, ic: '🪁', bg: '#14c79a', t: 'Dashain plan', s: '6 going', d: 0.6, cls: 'hideSm' },
    { style: { bottom: 40, right: 0 }, ic: '🔒', bg: '#5c7cfa', t: 'My Money', s: 'Only you can see it', d: 1.8 },
  ];
  return (
    <header className="hero" id="top">
      <div className="wrap">
        <div>
          <motion.span className="badge" initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 0.1 }}>
            <span className="dot" />{h.badge}
          </motion.span>
          <h1 className="heroTitle display">
            <SplitWords className="line" text={h.title ?? ''} delay={0.2} />
            <span className="line grad"><SplitWords text={h.highlight ?? ''} delay={0.55} /></span>
          </h1>
          <motion.p className="heroSub" initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 0.9, duration: 0.8 }}>{h.subtitle}</motion.p>
          {h.nepali && <motion.p className="heroNp np" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 1.1 }}>{h.nepali}</motion.p>}
          <motion.div className="ctaRow" initial={{ opacity: 0, y: 20 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 1.2 }}>
            <Magnetic className="btn primary" href={h.playUrl}><PlayIcon />{h.cta}</Magnetic>
            <div className="qr" aria-label="QR code to download Jhamgat">
              <span dangerouslySetInnerHTML={{ __html: qrSvg }} />
              <span>Scan to<br />download</span>
            </div>
          </motion.div>
          {h.note && <motion.div className="note" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 1.4 }}>✦ {h.note}</motion.div>}
        </div>
        <motion.div className="stage" ref={stage} style={{ y: lift }} initial={{ opacity: 0, scale: 0.85, rotateY: -30 }} animate={{ opacity: 1, scale: 1, rotateY: 0 }} transition={{ duration: 1.2, delay: 0.3, ease: [0.2, 0.8, 0.2, 1] }}>
          <motion.div style={{ rotateX: turn, transformStyle: 'preserve-3d' }}>
            <div style={{ transform: `rotateX(${-tilt.y * 8}deg) rotateY(${tilt.x * 12}deg)`, transition: 'transform .4s cubic-bezier(.2,.8,.2,1)', transformStyle: 'preserve-3d' }}>
              <Phone><LiveChat /></Phone>
            </div>
          </motion.div>
          {chips.map((c, i) => (
            <motion.div key={i} className={`chip ${c.cls ?? ''}`} style={c.style} initial={{ opacity: 0, scale: 0.6 }} animate={{ opacity: 1, scale: 1, y: [0, -12, 0] }}
              transition={{ opacity: { delay: 1 + c.d * 0.3 }, scale: { delay: 1 + c.d * 0.3, type: 'spring' }, y: { duration: 5 + i, repeat: Infinity, ease: 'easeInOut', delay: c.d } }}>
              <span className="ic" style={{ background: c.bg }}>{c.ic}</span>
              <span>{c.t}<small>{c.s}</small></span>
            </motion.div>
          ))}
        </motion.div>
      </div>
    </header>
  );
}

function PlayIcon() {
  return (
    <svg width="22" height="22" viewBox="0 0 24 24" aria-hidden>
      <path d="M4 2.5v19l10.5-9.5z" fill="#02130f" opacity=".85" />
      <path d="M14.5 12 18 8.8l3 1.7c1 .6 1 2.4 0 3L18 15.2z" fill="#02130f" />
    </svg>
  );
}

/* ------------------------------------------------------------------ how it works: sticky phone, scrolling steps */

export function HowStory({ steps, qr }: { steps: { title: string; text: string }[]; qr?: string }) {
  const [on, setOn] = useState(0);
  const refs = useRef<(HTMLDivElement | null)[]>([]);
  useEffect(() => {
    const io = new IntersectionObserver((entries) => {
      for (const e of entries) if (e.isIntersecting) setOn(Number((e.target as HTMLElement).dataset.i));
    }, { rootMargin: '-45% 0px -45% 0px' });
    refs.current.forEach((r) => r && io.observe(r));
    return () => io.disconnect();
  }, [steps.length]);
  const screens = [<ScreenChat key={0} />, <ScreenBill key={1} />, <ScreenPay key={2} qr={qr} />, <ScreenMoney key={3} />];
  return (
    <div className="how">
      <div className="sticky">
        <div style={{ position: 'relative' }}>
          <Phone>
            {screens.map((s, i) => <div key={i} className={`screenSwap ${i === Math.min(on, 3) ? '' : 'off'}`}>{s}</div>)}
          </Phone>
          <div style={{ position: 'absolute', left: -50, top: '50%', display: 'grid', gap: 10, transform: 'translateY(-50%)' }}>
            {steps.slice(0, 4).map((_, i) => (
              <span key={i} style={{ width: 8, height: i === on ? 34 : 8, borderRadius: 8, background: i === on ? 'var(--teal2)' : 'var(--line)', transition: 'all .4s' }} />
            ))}
          </div>
        </div>
      </div>
      <div>
        {steps.map((s, i) => (
          <div key={i} data-i={i} ref={(el) => { refs.current[i] = el; }} className={`step ${i === on ? 'on' : ''}`}>
            <div className="num">{i + 1}</div>
            <h3 className="display">{s.title}</h3>
            <p>{s.text}</p>
          </div>
        ))}
      </div>
    </div>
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
  // To the paisa: the remainder goes to the first person, like the app.
  const shares = useMemo(() => {
    const n = Math.max(1, people.length);
    const paisa = amount * 100;
    const base = Math.floor(paisa / n);
    return people.map((_, i) => (base + (i === 0 ? paisa - base * n : 0)) / 100);
  }, [amount, people.length]); // eslint-disable-line react-hooks/exhaustive-deps
  const toggle = (i: number) => setIn((s) => {
    const n = new Set(s);
    if (n.has(i) && n.size > 1) n.delete(i); else n.add(i);
    return n;
  });
  return (
    <div className="play">
      <div className="panel">
        <div className="eyebrow">Try it</div>
        <div className="amount display" style={{ marginTop: 10 }}>NPR {amount.toLocaleString('en-IN')}</div>
        <input type="range" min={100} max={20000} step={50} value={amount} onChange={(e) => setAmount(Number(e.target.value))} aria-label="Bill amount" />
        <p style={{ color: 'var(--ink2)', margin: '18px 0 4px', fontWeight: 600 }}>Who was there? Tap to add or remove.</p>
        <div className="people">
          {FRIENDS.map((f, i) => (
            <motion.button key={f.k} whileTap={{ scale: 0.85 }} className={`person ${inIds.has(i) ? 'on' : 'off'}`} onClick={() => toggle(i)} aria-pressed={inIds.has(i)}>
              <img src={`/avatars/${f.k}.png`} alt="" />{f.n}
            </motion.button>
          ))}
        </div>
        <Magnetic className="btn primary" onClick={() => setBurst((b) => b + 1)}>Split it ✨</Magnetic>
      </div>
      <div className="panel">
        <div className="eyebrow">Everyone's share</div>
        <div className="shares" style={{ marginTop: 18 }}>
          <AnimatePresence initial={false}>
            {people.map((p, i) => (
              <motion.div layout key={p.k} className="share" initial={{ opacity: 0, x: 40 }} animate={{ opacity: 1, x: 0 }} exit={{ opacity: 0, x: -40 }} transition={{ type: 'spring', stiffness: 300, damping: 26 }}>
                <img src={`/avatars/${p.k}.png`} alt="" />
                <span style={{ fontWeight: 700 }}>{p.n}</span>
                <b>NPR {shares[i]?.toLocaleString('en-IN', { minimumFractionDigits: shares[i] % 1 ? 2 : 0 })}</b>
              </motion.div>
            ))}
          </AnimatePresence>
        </div>
        <p style={{ color: 'var(--ink3)', fontSize: 14, marginTop: 16 }}>In the app, each person pays by QR and you confirm. Exact amounts and shares work too.</p>
      </div>
      <Confetti fire={burst} />
    </div>
  );
}

function Confetti({ fire }: { fire: number }) {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    if (!fire || !ref.current) return;
    const c = ref.current, g = c.getContext('2d')!;
    c.width = innerWidth; c.height = innerHeight;
    const colors = ['#8beac4', '#14c79a', '#e6399b', '#f5c542', '#5c7cfa', '#ff8a3d', '#dc143c'];
    const ps = Array.from({ length: 180 }, () => ({
      x: innerWidth / 2, y: innerHeight * 0.6, vx: (Math.random() - 0.5) * 22, vy: -Math.random() * 22 - 6,
      r: Math.random() * 7 + 4, c: colors[(Math.random() * colors.length) | 0], a: Math.random() * 6, va: (Math.random() - 0.5) * 0.4,
    }));
    let frame = 0, id = 0;
    const tick = () => {
      g.clearRect(0, 0, c.width, c.height);
      for (const p of ps) {
        p.vy += 0.55; p.vx *= 0.99; p.x += p.vx; p.y += p.vy; p.a += p.va;
        g.save(); g.translate(p.x, p.y); g.rotate(p.a); g.fillStyle = p.c; g.fillRect(-p.r / 2, -p.r / 4, p.r, p.r / 2); g.restore();
      }
      if (++frame < 160) id = requestAnimationFrame(tick); else g.clearRect(0, 0, c.width, c.height);
    };
    tick();
    return () => cancelAnimationFrame(id);
  }, [fire]);
  return <canvas ref={ref} className="confetti" aria-hidden />;
}

/* ------------------------------------------------------------------ my money: donut + Nepali calendar */

export function MoneyVisual() {
  const ref = useRef<HTMLDivElement>(null);
  const [seen, setSeen] = useState(false);
  useEffect(() => {
    const io = new IntersectionObserver(([e]) => e.isIntersecting && setSeen(true), { threshold: 0.4 });
    if (ref.current) io.observe(ref.current);
    return () => io.disconnect();
  }, []);
  const segs = [['#ff8a3d', 34, 'Food'], ['#22d3ee', 20, 'Transport'], ['#e6399b', 18, 'Shopping'], ['#a78bfa', 16, 'Rent'], ['#8beac4', 12, 'Health']] as const;
  let acc = 0;
  // Kartik 2083: 1 Kartik = Sunday 18 Oct 2026, 30 days (checked with nepali_utils, as in the app).
  const spend: Record<number, string> = { 3: '−450', 6: '−1.2k', 9: '−300', 12: '+25k', 15: '−800', 17: '−2.1k', 21: '−600', 24: '−350' };
  return (
    <div ref={ref}>
      <div className="donutWrap">
        <svg viewBox="0 0 42 42" width="300" height="300" style={{ transform: 'rotate(-90deg)' }}>
          <circle cx="21" cy="21" r="15.9" fill="none" stroke="rgba(255,255,255,.08)" strokeWidth="5" />
          {segs.map(([c, p], i) => {
            const off = acc;
            acc += p;
            // Each slice grows from nothing to its share once the card is on screen.
            return (
              <circle key={c} cx="21" cy="21" r="15.9" fill="none" stroke={c} strokeWidth="5" strokeLinecap="round"
                strokeDasharray={seen ? `${p - 1.5} ${100 - p + 1.5}` : '0 100'} strokeDashoffset={-off}
                style={{ transition: `stroke-dasharray 1s cubic-bezier(.2,.8,.2,1) ${0.15 * i}s` }} />
            );
          })}
        </svg>
        <div className="donutCenter">
          <div>
            <div style={{ fontSize: 13, opacity: 0.75 }}>Spent this month</div>
            <div className="display" style={{ fontSize: 40, fontWeight: 700 }}>NPR 18.4k</div>
            <div style={{ fontSize: 13, color: '#8beac4', fontWeight: 700 }}>28% under budget</div>
          </div>
        </div>
      </div>
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: '8px 14px', justifyContent: 'center', marginTop: 14, fontSize: 13 }}>
        {segs.map(([c, p, n]) => <span key={n}><span style={{ display: 'inline-block', width: 10, height: 10, borderRadius: 3, background: c, marginRight: 6 }} />{n} {p}%</span>)}
      </div>
      <div className="np" style={{ marginTop: 26, fontWeight: 700, textAlign: 'center' }}>कार्तिक २०८३ · Kartik 2083</div>
      <div className="cal">
        {['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'].map((d) => <div key={d} style={{ background: 'none', fontSize: 11, opacity: 0.6 }}>{d}</div>)}
        {Array.from({ length: 30 }, (_, i) => i + 1).map((d) => (
          <motion.div key={d} className={d === 8 ? 'today' : ''} initial={{ opacity: 0, scale: 0.6 }} animate={seen ? { opacity: 1, scale: 1 } : {}} transition={{ delay: 0.4 + d * 0.015 }}>
            {d}
            {spend[d] && <em style={{ color: spend[d].startsWith('+') ? '#8beac4' : undefined }}>{spend[d]}</em>}
          </motion.div>
        ))}
      </div>
    </div>
  );
}

/* ------------------------------------------------------------------ faq */

export function Faq({ items }: { items: { q: string; a: string }[] }) {
  const [open, setOpen] = useState<number | null>(0);
  return (
    <div className="faq">
      {items.map((it, i) => (
        <div key={i} className={`qa ${open === i ? 'open' : ''}`}>
          <button onClick={() => setOpen(open === i ? null : i)} aria-expanded={open === i}>
            <span>{it.q}</span><span>+</span>
          </button>
          <AnimatePresence initial={false}>
            {open === i && (
              <motion.div initial={{ height: 0, opacity: 0 }} animate={{ height: 'auto', opacity: 1 }} exit={{ height: 0, opacity: 0 }} transition={{ duration: 0.3 }}>
                <div className="ans">{it.a}</div>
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
  return <img className="photo" src={`/news-image/${id}`} alt="" loading="lazy" onError={() => setOk(false)} />;
}
