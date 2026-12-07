'use client';

import { AnimatePresence, motion, useInView, useScroll, useTransform } from 'motion/react';
import { useEffect, useRef, useState } from 'react';
import { Phone } from './Phone';

const ease = [0.25, 0.1, 0.25, 1] as const;

/* ------------------------------------------------------------------ 1. the opener: alpenglow on Machhapuchhre, then the words */

const ASKS = ['Momo for 8 friends, not too expensive', 'Sunrise view near Pokhara', 'Quiet café to work in Patan', 'साथीहरूसँग पिकनिक जाने ठाउँ?'];

export function ExploreHero({ playUrl }: { playUrl: string }) {
  const ref = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start start', 'end start'] });
  const bgScale = useTransform(scrollYProgress, [0, 1], [1.12, 1]);
  const bgY = useTransform(scrollYProgress, [0, 1], ['0%', '12%']);
  const textY = useTransform(scrollYProgress, [0, 0.6], [0, -80]);
  const textO = useTransform(scrollYProgress, [0.25, 0.65], [1, 0]);
  return (
    <section className="exHero" id="explore" ref={ref}>
      <motion.div className="exBg" style={{ scale: bgScale, y: bgY }}>
        <video autoPlay muted loop playsInline preload="metadata" poster="/explore/machhapuchhre.webp" aria-hidden>
          <source src="/explore/machhapuchhre.mp4" type="video/mp4" />
        </video>
      </motion.div>
      <div className="exShade" />
      <motion.div className="wrap exHeroText" style={{ y: textY, opacity: textO }}>
        <motion.div className="exBadge" initial={{ opacity: 0, y: 12 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 0.8, ease }}>
          <Spark /> New · Explore with AI
        </motion.div>
        <motion.h2 className="headline" initial={{ opacity: 0, y: 30 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 1.1, ease, delay: 0.1 }}>
          Nepal’s first<br /><span className="exGlow">AI place finder.</span>
        </motion.h2>
        <motion.p className="sub" initial={{ opacity: 0, y: 20 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 1, ease, delay: 0.3 }}>
          Don’t search. Just ask, the way you’d ask a friend who knows every corner of Nepal.
        </motion.p>
        <motion.p className="np exNp" initial={{ opacity: 0 }} whileInView={{ opacity: 1 }} viewport={{ once: true }} transition={{ duration: 1, delay: 0.5 }}>
          कहाँ जाने? अब झमगटलाई सोध्नुहोस्।
        </motion.p>
        <motion.div initial={{ opacity: 0, y: 24 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 1, ease, delay: 0.65 }}>
          <AskBar />
        </motion.div>
        <motion.div className="links" initial={{ opacity: 0 }} whileInView={{ opacity: 1 }} viewport={{ once: true }} transition={{ delay: 0.9 }}>
          <a className="chev" href="#ask">Try it below</a>
          <a className="chev" href={playUrl} target="_blank" rel="noopener">Get the app</a>
        </motion.div>
      </motion.div>
      <div className="exScroll" aria-hidden><span /></div>
    </section>
  );
}

/** A big ask field that types question after question by itself. */
function AskBar() {
  const [k, setK] = useState(0);
  const [n, setN] = useState(0);
  const text = ASKS[k % ASKS.length];
  useEffect(() => {
    const done = n >= [...text].length;
    const t = setTimeout(() => (done ? (setK(k + 1), setN(0)) : setN(n + 1)), done ? 2200 : n === 0 ? 500 : 45);
    return () => clearTimeout(t);
  }, [n, k, text]);
  const np = /[ऀ-ॿ]/.test(text);
  return (
    <a className="exAsk" href="#ask" aria-label="Try Explore">
      <Spark />
      <span className={np ? 'np' : undefined}>{[...text].slice(0, n).join('')}<i className="caret" /></span>
      <b>Ask</b>
    </a>
  );
}

function Spark({ size = 18 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden style={{ flex: 'none' }}>
      <path d="M12 2l2.2 6.3L20.5 10l-6.3 2.2L12 18.5l-2.2-6.3L3.5 10l6.3-1.7z" fill="currentColor" />
      <path d="M19 15l.9 2.1L22 18l-2.1.9L19 21l-.9-2.1L16 18l2.1-.9z" fill="currentColor" opacity=".7" />
    </svg>
  );
}

/* ------------------------------------------------------------------ 2. try it: pick a question, watch Jhamgat answer and plan it */

type Place = { name: string; area: string; tags: string[]; hue: string; emoji: string; rating?: string };
type Scenario = { chip: string; ask: string; where: string; answer: string; places: Place[]; plan: string; np?: boolean };

// Example answers for the demo. In the app the places come live from Google Maps.
const SCENARIOS: Scenario[] = [
  {
    chip: '🥟 Momo for 8', ask: 'Momo for 8 friends, not too expensive', where: 'Thamel',
    answer: 'Three momo places near Thamel with room for 8, about Rs 350 each. Himalayan Momo House is my top pick: big tables and open till 10.',
    places: [
      { name: 'Himalayan Momo House', area: 'Thamel · 350 m', tags: ['Open now', 'Rs 350 / person'], hue: '#ff6b3d', emoji: '🥟', rating: '4.6' },
      { name: 'Thakali Bhanchha Ghar', area: 'Jyatha · 600 m', tags: ['Seats 10+', 'Rs 420'], hue: '#f5a300', emoji: '🍛', rating: '4.5' },
      { name: 'Newa Momo Pasal', area: 'Asan · 1.1 km', tags: ['Jhol momo', 'Rs 300'], hue: '#e6399b', emoji: '🍲', rating: '4.7' },
    ],
    plan: 'Momo night · Saturday, 7 pm',
  },
  {
    chip: '🌄 Sunrise view', ask: 'Sunrise view near Pokhara', where: 'Lakeside',
    answer: 'For sunrise over Machhapuchhre and Annapurna, go to Sarangkot. Leave Lakeside by 5:15. Pumdikot is quieter, Australian Camp needs a short hike.',
    places: [
      { name: 'Sarangkot Viewpoint', area: '25 min drive', tags: ['Best sunrise', 'Leave 5:15'], hue: '#f5a300', emoji: '🌄' },
      { name: 'Pumdikot', area: '30 min drive', tags: ['Quiet', 'Lake view'], hue: '#3b5bdb', emoji: '🏔️' },
      { name: 'Australian Camp', area: '1 h + short hike', tags: ['Stay overnight', 'Mountains'], hue: '#0a8f78', emoji: '⛺' },
    ],
    plan: 'Sunrise at Sarangkot · Sunday, 5:15 am',
  },
  {
    chip: '☕ Café to work', ask: 'Quiet café to work in Patan', where: 'Patan',
    answer: 'Two calm cafés near Patan Durbar Square with Wi-Fi and plugs. Courtyard Coffee is the quietest in the morning.',
    places: [
      { name: 'Courtyard Coffee', area: 'Mangal Bazar · 200 m', tags: ['Wi-Fi', 'Quiet'], hue: '#7a5af8', emoji: '☕', rating: '4.6' },
      { name: 'Jhamsikhel Bean House', area: 'Jhamsikhel · 1.4 km', tags: ['Plugs', 'Garden'], hue: '#0ea5e9', emoji: '🌿', rating: '4.4' },
      { name: 'Kumbheshwor Tea Room', area: 'Kumbheshwor · 700 m', tags: ['Open 7 am', 'Rs 150'], hue: '#22c55e', emoji: '🫖', rating: '4.5' },
    ],
    plan: 'Work day in Patan · Tuesday, 9 am',
  },
  {
    chip: '🧺 नेपालीमा सोध्नुहोस्', ask: 'साथीहरूसँग पिकनिक जाने ठाउँ?', where: 'काठमाडौं', np: true,
    answer: 'काठमाडौं नजिक साथीहरूसँग पिकनिक जान गोदावरी राम्रो छ: हरियाली, छहारी र ठूलो चौर। अलि टाढा जाने भए ककनी र धुलिखेल पनि राम्रा छन्।',
    places: [
      { name: 'गोदावरी', area: '४५ मिनेट', tags: ['हरियाली', 'ठूलो चौर'], hue: '#0a8f78', emoji: '🌳' },
      { name: 'ककनी', area: '१ घण्टा ३० मिनेट', tags: ['हिमाल दृश्य', 'चिसो हावा'], hue: '#3b5bdb', emoji: '🏞️' },
      { name: 'धुलिखेल', area: '१ घण्टा', tags: ['सूर्योदय', 'होटल नजिक'], hue: '#f5a300', emoji: '🌅' },
    ],
    plan: 'पिकनिक · शनिबार, बिहान ८ बजे',
  },
];

const STEPS = (where: string, np?: boolean) =>
  np ? ['प्रश्न बुझ्दै', `${where} नजिक Google Maps मा खोज्दै`, 'रेटिङ, दूरी र खुल्ने समय हेर्दै', 'सबैभन्दा राम्रा ३ छान्दै']
    : ['Reading your question', `Searching Google Maps near ${where}`, 'Checking ratings, prices and hours', 'Picking the best 3'];

type Stage = { typed: number; sent: boolean; step: number; words: number; cards: number; plan: 0 | 1 | 2 };
const START: Stage = { typed: 0, sent: false, step: -1, words: 0, cards: 0, plan: 0 };

export function ExploreDemo() {
  const ref = useRef<HTMLDivElement>(null);
  const seen = useInView(ref, { amount: 0.35 });
  const [k, setK] = useState(0);
  const [run, setRun] = useState(0);
  const [s, setS] = useState<Stage>(START);
  const sc = SCENARIOS[k];
  const askChars = [...sc.ask];
  const words = sc.answer.split(' ');

  useEffect(() => setS(START), [k, run]);

  // One small step at a time: type the question, send, think, answer word by word, show places, plan it.
  useEffect(() => {
    if (!seen) return;
    let next: Partial<Stage> | null = null, wait = 0;
    if (s.typed < askChars.length) { next = { typed: s.typed + 1 }; wait = s.typed === 0 ? 700 : 38; }
    else if (!s.sent) { next = { sent: true }; wait = 450; }
    else if (s.step < 4) { next = { step: s.step + 1 }; wait = s.step < 0 ? 350 : 700; }
    else if (s.words < words.length) { next = { words: s.words + 1 }; wait = s.words === 0 ? 250 : 55; }
    else if (s.cards < sc.places.length) { next = { cards: s.cards + 1 }; wait = s.cards === 0 ? 400 : 260; }
    else if (s.plan === 0) { next = { plan: 1 }; wait = 900; }
    else if (s.plan === 1) { next = { plan: 2 }; wait = 1700; }
    else { const t = setTimeout(() => setK((k + 1) % SCENARIOS.length), 5200); return () => clearTimeout(t); }
    const t = setTimeout(() => setS((o) => ({ ...o, ...next })), wait);
    return () => clearTimeout(t);
  }, [s, seen, askChars.length, words.length, sc.places.length, k]);

  const steps = STEPS(sc.where, sc.np);
  const pick = (i: number) => { setK(i); setRun((r) => r + 1); };
  const thinking = s.sent && s.step < 4;

  return (
    <section className="dark exDemo" id="ask" ref={ref}>
      <div className="wrap exDemoGrid">
        <div className="exDemoText">
          <p className="kicker"><Spark size={16} /> Explore</p>
          <h2 className="title">Ask anything.<br />Go together.</h2>
          <p className="sub">Jhamgat reads what you mean, searches Google Maps, checks ratings, prices and hours, and gives you the best few. One more tap and your friends are invited.</p>
          <div className="exChips" role="tablist" aria-label="Example questions">
            {SCENARIOS.map((x, i) => (
              <button key={i} role="tab" aria-selected={i === k} className={`exChip ${i === k ? 'on' : ''} ${x.np ? 'np' : ''}`} onClick={() => pick(i)}>{x.chip}</button>
            ))}
          </div>
          <p className="exNote">Example answers. In the app, places come live from Google Maps.</p>
        </div>

        <div className="exPhoneWrap">
          <div className="exOrbit" aria-hidden />
          <Phone>
            <div className="exScreen">
              <div className="appbar">
                <span style={{ fontSize: 18 }}>‹</span>
                <span className="exAi"><Spark size={15} /></span>
                <div><b>Ask Jhamgat</b><small>{thinking ? 'Thinking…' : 'Places, plans, ideas'}</small></div>
              </div>
              <div className={`exChat ${sc.np ? 'np' : ''}`}>
                <AnimatePresence mode="popLayout">
                  {s.sent && (
                    <motion.div key={`q${k}${run}`} className="bub me" initial={{ opacity: 0, y: 14, scale: 0.96 }} animate={{ opacity: 1, y: 0, scale: 1 }} transition={{ duration: 0.35, ease }}>
                      {sc.ask}
                    </motion.div>
                  )}
                  {s.sent && s.step >= 0 && s.step < 4 && (
                    <motion.div key={`t${k}${run}`} className="exThink" initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0, height: 0, marginTop: -8 }} transition={{ duration: 0.3 }}>
                      {steps.map((t, i) => (
                        <div key={i} className={i < s.step ? 'done' : i === s.step ? 'now' : 'todo'}>
                          <i>{i < s.step ? '✓' : ''}</i>{t}
                        </div>
                      ))}
                    </motion.div>
                  )}
                  {s.words > 0 && (
                    <motion.div key={`a${k}${run}`} className="bub them exAnswer" initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.3 }}>
                      {words.slice(0, s.words).join(' ')}
                    </motion.div>
                  )}
                  {s.cards > 0 && (
                    <motion.div key={`c${k}${run}`} className="exCards" initial={{ opacity: 0 }} animate={{ opacity: 1 }}>
                      {sc.places.slice(0, s.cards).map((p, i) => (
                        <motion.div key={p.name} className="exPlace" initial={{ opacity: 0, x: 40, rotate: 3 }} animate={{ opacity: 1, x: 0, rotate: 0 }} transition={{ duration: 0.5, ease }}>
                          <div className="pic" style={{ background: `linear-gradient(150deg, ${p.hue}, ${p.hue}99)` }}><span>{p.emoji}</span>{i === 0 && <em>{sc.np ? 'उत्तम' : 'Top pick'}</em>}</div>
                          <b>{p.name}</b>
                          <small>{p.rating && <><span className="star">★</span> {p.rating} · </>}{p.area}</small>
                          <div className="tg">{p.tags.map((t) => <span key={t}>{t}</span>)}</div>
                        </motion.div>
                      ))}
                    </motion.div>
                  )}
                  {s.plan > 0 && (
                    <motion.div key={`p${k}${run}`} initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} transition={{ duration: 0.4, ease }}>
                      <AnimatePresence mode="wait">
                        {s.plan === 1 ? (
                          <motion.div key="btn" className="exPlanBtn" exit={{ opacity: 0, scale: 0.9 }} animate={{ scale: [1, 1.04, 1] }} transition={{ duration: 0.8, repeat: Infinity }}>
                            👥 {sc.np ? 'साथीहरूसँग योजना बनाउनुहोस्' : 'Plan with friends'}
                          </motion.div>
                        ) : (
                          <motion.div key="card" className="exOuting" initial={{ opacity: 0, scale: 0.92 }} animate={{ opacity: 1, scale: 1 }} transition={{ duration: 0.45, ease }}>
                            <div className="top">{sc.np ? 'योजना बन्यो' : 'Outing created'} <span>✓</span></div>
                            <b>{sc.plan}</b>
                            <div className="who">
                              {['teej-didi', 'trekker', 'kite-kid', 'dhaka-topi-dai'].map((a) => <img key={a} src={`/avatars/${a}.webp`} alt="" />)}
                              <span>{sc.np ? 'आशा, मिलन, रिया आमन्त्रित' : 'Asha, Milan, Riya invited'}</span>
                            </div>
                          </motion.div>
                        )}
                      </AnimatePresence>
                    </motion.div>
                  )}
                </AnimatePresence>
              </div>
              <div className="composer">
                <span className="exAi sm"><Spark size={14} /></span>
                <div className={`field ${sc.np ? 'np' : ''}`} style={{ color: !s.sent && s.typed ? '#111827' : undefined }}>
                  {!s.sent && s.typed ? <>{askChars.slice(0, s.typed).join('')}<i className="caret dark" /></> : (sc.np ? 'जे पनि सोध्नुहोस्…' : 'Ask anything…')}
                </div>
                <div className="send">➤</div>
              </div>
            </div>
          </Phone>
        </div>
      </div>
    </section>
  );
}

/* ------------------------------------------------------------------ 3. the way you talk, all over Nepal */

const TOWNS = ['Kathmandu', 'Pokhara', 'Chitwan', 'Lumbini', 'Bhaktapur', 'Patan', 'Dharan', 'Ilam', 'Biratnagar', 'Bandipur', 'Nagarkot', 'Mustang', 'Janakpur', 'Butwal', 'Dhulikhel', 'Bardiya'];

export function ExploreNepal() {
  const ref = useRef<HTMLElement>(null);
  const { scrollYProgress } = useScroll({ target: ref, offset: ['start end', 'end start'] });
  const y = useTransform(scrollYProgress, [0, 1], ['-8%', '8%']);
  const x1 = useTransform(scrollYProgress, [0, 1], ['0%', '-30%']);
  const x2 = useTransform(scrollYProgress, [0, 1], ['-30%', '0%']);
  const lines = [
    { t: 'Cheap hotel near Lakeside with parking?', l: 'English' },
    { t: 'Thamel tira ramro khaja khane thau?', l: 'Romanized' },
    { t: 'चितवनमा परिवारसँग बस्ने राम्रो होटल?', l: 'नेपाली', np: true },
  ];
  return (
    <section className="exNepal" ref={ref}>
      <motion.div className="exNepalBg" style={{ y }} />
      <div className="exNepalShade" />
      <div className="wrap center exNepalIn">
        <motion.h2 className="title" initial={{ opacity: 0, y: 30 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 1, ease }}>
          Ask the way you talk.
        </motion.h2>
        <p className="sub">English, Nepali or Romanized. Jhamgat gets it.</p>
        <div className="exLines">
          {lines.map((l, i) => (
            <motion.div key={i} className="exLine" initial={{ opacity: 0, x: i % 2 ? 60 : -60 }} whileInView={{ opacity: 1, x: 0 }} viewport={{ once: true, margin: '-40px' }} transition={{ duration: 0.8, ease, delay: 0.15 * i }}>
              <span className={l.np ? 'np' : undefined}>{l.t}</span><em className={l.np ? 'np' : undefined}>{l.l}</em>
            </motion.div>
          ))}
        </div>
        <div className="exFacts">
          {[['Live from Google Maps', 'Real places, ratings and opening hours'], ['Near you or anywhere', 'From Thamel to Mustang'], ['One tap to plan', 'Turn any place into an outing with friends'], ['Free', 'Part of Jhamgat, no extra app']].map(([a, b], i) => (
            <motion.div key={a} initial={{ opacity: 0, y: 24 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true }} transition={{ duration: 0.7, ease, delay: 0.08 * i }}>
              <b>{a}</b><span>{b}</span>
            </motion.div>
          ))}
        </div>
      </div>
      <div className="exTowns" aria-hidden>
        <motion.div style={{ x: x1 }}>{[...TOWNS, ...TOWNS].map((t, i) => <span key={i}>{t}</span>)}</motion.div>
        <motion.div style={{ x: x2 }}>{[...TOWNS.slice(8), ...TOWNS, ...TOWNS.slice(0, 8)].map((t, i) => <span key={i}>{t}</span>)}</motion.div>
      </div>
    </section>
  );
}
