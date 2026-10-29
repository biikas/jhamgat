'use client';

import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useState, type ReactNode } from 'react';

const av = (k: string) => `/avatars/${k}.webp`;
const C = { teal: '#0a8f78', ink: '#111827', grey: '#6b7280', line: '#eef0f5' };

/** The device. Screens inside are drawn from the app's real layouts. */
export function Phone({ children }: { children: ReactNode }) {
  return (
    <div className="phone">
      <div className="screen">{children}</div>
    </div>
  );
}

function AppBar({ title, sub, avatar }: { title: string; sub?: string; avatar?: string }) {
  return (
    <div className="appbar">
      <span style={{ fontSize: 18 }}>‹</span>
      {avatar && <img loading="lazy" decoding="async" className="av" src={avatar} alt="" />}
      <div>
        <b>{title}</b>
        {sub && <small>{sub}</small>}
      </div>
    </div>
  );
}

function Composer({ text }: { text?: string }) {
  return (
    <div className="composer">
      <span style={{ width: 30, height: 30, borderRadius: '50%', background: C.teal, color: '#fff', display: 'grid', placeItems: 'center', fontSize: 18 }}>+</span>
      <div className="field">{text ?? 'Message'}</div>
      <div className="send">➤</div>
    </div>
  );
}

/* ------------------------------------------------------------------ the hero's live chat */

type Ev =
  | { t: 'msg'; who: 'me' | 'asha' | 'milan'; text: string }
  | { t: 'typing'; who: 'asha' | 'milan' }
  | { t: 'bill' }
  | { t: 'paid'; i: number }
  | { t: 'seen' };

const SCRIPT: Ev[] = [
  { t: 'typing', who: 'asha' },
  { t: 'msg', who: 'asha', text: 'Momo tonight? 🥟' },
  { t: 'typing', who: 'milan' },
  { t: 'msg', who: 'milan', text: "I'm in!" },
  { t: 'msg', who: 'me', text: 'Booked Bhojan Griha for 7' },
  { t: 'seen' },
  { t: 'bill' },
  { t: 'paid', i: 1 },
  { t: 'msg', who: 'asha', text: 'Paid my 600 via eSewa ✅' },
  { t: 'paid', i: 2 },
];
const PEOPLE = { asha: { name: 'Asha', color: '#e6399b' }, milan: { name: 'Milan', color: '#ff6b3d' } };

/** A group plans momo night, splits the bill and gets paid, on a loop. */
export function LiveChat() {
  const [step, setStep] = useState(0);
  useEffect(() => {
    const ev = SCRIPT[step];
    const wait = step >= SCRIPT.length ? 4200 : ev.t === 'typing' ? 1300 : ev.t === 'bill' ? 1900 : 1500;
    const id = setTimeout(() => setStep((s) => (s >= SCRIPT.length ? 0 : s + 1)), wait);
    return () => clearTimeout(id);
  }, [step]);
  const shown = SCRIPT.slice(0, step + 1);
  const typing = SCRIPT[step]?.t === 'typing' ? (SCRIPT[step] as { who: 'asha' | 'milan' }).who : null;
  const paid = new Set(shown.filter((e) => e.t === 'paid').map((e) => (e as { i: number }).i));
  const seen = shown.some((e) => e.t === 'seen');
  const items = shown.filter((e) => e.t === 'msg' || e.t === 'bill');
  return (
    <>
      <AppBar title="Friday Friends" sub={typing ? `${PEOPLE[typing].name} is typing…` : '4 members · 3 online'} avatar={av('momo')} />
      <div className="chatBody">
        <AnimatePresence initial={false}>
          {items.map((e, i) =>
            e.t === 'bill' ? (
              <motion.div key={'b' + i} className="card" initial={{ opacity: 0, y: 24, scale: 0.92 }} animate={{ opacity: 1, y: 0, scale: 1 }} transition={{ type: 'spring', stiffness: 260, damping: 22 }}>
                <div className="top"><span>Bill · paid by you</span><span>{paid.size === 2 ? 'Settled' : `${2 - paid.size} to pay`}</span></div>
                <div className="mid"><span>Momo night</span><span>NPR 1,800</span></div>
                <div className="split">
                  <span className="paid">You 600</span>
                  <span className={paid.has(1) ? 'paid' : ''}>Asha 600</span>
                  <span className={paid.has(2) ? 'paid' : ''}>Milan 600</span>
                </div>
              </motion.div>
            ) : (
              <Bubble key={'m' + i} e={e as Extract<Ev, { t: 'msg' }>} seen={seen} />
            ),
          )}
          {typing && (
            <motion.div key="typing" className="typing" initial={{ opacity: 0, y: 8 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
              <i /><i /><i />
            </motion.div>
          )}
        </AnimatePresence>
      </div>
      <Composer text="Message Friday Friends" />
    </>
  );
}

function Bubble({ e, seen }: { e: Extract<Ev, { t: 'msg' }>; seen: boolean }) {
  const p = e.who === 'me' ? null : PEOPLE[e.who];
  return (
    <motion.div layout className={`bub ${p ? 'them' : 'me'}`} initial={{ opacity: 0, y: 14, scale: 0.94 }} animate={{ opacity: 1, y: 0, scale: 1 }} transition={{ type: 'spring', stiffness: 380, damping: 28 }}>
      {p && <div className="who" style={{ color: p.color }}>{p.name}</div>}
      {e.text}
      <div className="meta2">7:0{p ? 1 : 2} PM {!p && <span className="ticks" style={{ color: seen ? '#7360f2' : '#9aa3b2' }}>✓✓</span>}</div>
    </motion.div>
  );
}

/* ------------------------------------------------------------------ one screen per feature */

export function ScreenChat() {
  return (
    <>
      <AppBar title="Asha Rai" sub="typing…" avatar={av('teej-didi')} />
      <div className="chatBody">
        <div className="bub them">Did you reach Lakeside?<div className="meta2">6:40 PM</div></div>
        <div className="bub me">Just now! Boat at 7 🛶<div className="meta2">6:41 PM <span className="ticks" style={{ color: '#7360f2' }}>✓✓</span></div></div>
        <div className="bub them">Save me a seat<div className="meta2">6:41 PM</div></div>
        <div className="bub me">Done ✨<div className="meta2">6:42 PM <span className="ticks" style={{ color: '#9aa3b2' }}>✓✓</span></div></div>
        <div className="typing"><i /><i /><i /></div>
      </div>
      <Composer text="Message Asha Rai" />
    </>
  );
}

export function ScreenPlan() {
  return (
    <>
      <AppBar title="Pokhara Weekend" sub="4 members · 2 online" avatar={av('machhapuchhre')} />
      <div className="chatBody">
        <div className="card" style={{ borderLeftColor: '#7a5af8', width: '92%' }}>
          <div className="top" style={{ color: '#5b3fd6' }}><span>Plan · by Asha</span><span>4 going</span></div>
          <div className="mid"><span>Pokhara Weekend</span></div>
          <div style={{ padding: '4px 12px 4px', fontSize: 11.5, color: C.grey }}>Fri 6 – Sun 8 Nov · Lakeside</div>
          <div style={{ padding: '0 12px', fontSize: 11.5, color: C.grey }}>Budget about NPR 8,000 each</div>
          <div className="split"><span className="paid">Going ✓</span><span>Maybe</span><span>Not going</span></div>
        </div>
        <div style={{ display: 'flex', padding: '4px 6px' }}>
          {['teej-didi', 'trekker', 'kite-kid', 'dhaka-topi-dai'].map((k, i) => (
            <img loading="lazy" decoding="async" key={k} src={av(k)} alt="" style={{ width: 30, height: 30, borderRadius: '50%', marginLeft: i ? -8 : 0, border: '2px solid #eef3f1' }} />
          ))}
          <span style={{ marginLeft: 8, fontSize: 11.5, color: C.grey, alignSelf: 'center' }}>Asha, Milan, Riya and you</span>
        </div>
      </div>
      <Composer text="Message Pokhara Weekend" />
    </>
  );
}

export function ScreenBill() {
  return (
    <>
      <div className="appbar" style={{ justifyContent: 'space-between' }}><b>New bill</b><span style={{ color: C.teal, fontWeight: 700 }}>Save</span></div>
      <div style={{ padding: 16 }}>
        <div style={{ fontSize: 11, fontWeight: 700, color: C.grey, letterSpacing: '.06em' }}>AMOUNT</div>
        <div style={{ fontSize: 40, fontWeight: 800, letterSpacing: '-.04em' }}>NPR 4,800</div>
        <div style={{ marginTop: 10, padding: 12, borderRadius: 14, background: '#fff', boxShadow: '0 1px 3px rgba(0,0,0,.06)' }}>Dinner at Lakeside · paid by <b>you</b></div>
        <div style={{ display: 'flex', gap: 6, margin: '14px 0 8px' }}>
          {['Equal', 'Exact', 'Shares'].map((t, i) => (
            <span key={t} style={{ flex: 1, textAlign: 'center', padding: '8px 0', borderRadius: 12, fontWeight: 700, fontSize: 12, background: i === 0 ? C.teal : '#eef0f6', color: i === 0 ? '#fff' : '#3a4255' }}>{t}</span>
          ))}
        </div>
        {[['dhaka-topi-dai', 'You'], ['teej-didi', 'Asha'], ['trekker', 'Milan'], ['kite-kid', 'Riya']].map(([k, n]) => (
          <div key={k} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '9px 2px', borderBottom: `1px solid ${C.line}` }}>
            <img loading="lazy" decoding="async" src={av(k)} alt="" style={{ width: 32, height: 32, borderRadius: '50%' }} />
            <b style={{ fontSize: 13 }}>{n}</b>
            <span style={{ marginLeft: 'auto', fontWeight: 700 }}>NPR 1,200</span>
          </div>
        ))}
      </div>
    </>
  );
}

export function ScreenPay({ qr }: { qr?: string }) {
  return (
    <>
      <div className="appbar"><b>Pay Bikash</b></div>
      <div style={{ padding: 16, textAlign: 'center' }}>
        <div style={{ fontSize: 12, color: C.grey, fontWeight: 600 }}>Your share of Dinner at Lakeside</div>
        <div style={{ fontSize: 38, fontWeight: 800, letterSpacing: '-.03em' }}>NPR 1,200</div>
        <div className="qrBox" style={{ margin: '14px auto', width: 168, height: 168, borderRadius: 18, background: '#fff', padding: 14, boxShadow: '0 4px 16px rgba(0,0,0,.08)' }} dangerouslySetInnerHTML={{ __html: qr ?? '' }} />
        <div style={{ display: 'flex', justifyContent: 'center', gap: 8 }}>
          {['eSewa', 'Khalti', 'Fonepay'].map((p) => <span key={p} style={{ padding: '6px 10px', borderRadius: 10, background: '#eefaf5', color: '#05603a', fontWeight: 700, fontSize: 11.5 }}>{p}</span>)}
        </div>
        <div style={{ marginTop: 16, padding: '13px 0', borderRadius: 16, background: C.teal, color: '#fff', fontWeight: 800 }}>I've paid</div>
        <div style={{ marginTop: 10, fontSize: 11.5, color: C.grey }}>Bikash confirms when it arrives. Nothing is guessed.</div>
      </div>
    </>
  );
}

export function ScreenMoney() {
  const segs = [['#ff6b3d', 38], ['#0ba5ec', 22], ['#e6399b', 18], ['#7a5af8', 12], ['#12b76a', 10]] as const;
  let acc = 0;
  return (
    <div style={{ height: '100%', background: 'linear-gradient(170deg,#1e2f86,#3b5bdb)', color: '#fff', padding: '58px 16px 16px' }}>
      <div style={{ fontWeight: 700, display: 'flex', gap: 8, alignItems: 'center' }}>My Money <span style={{ fontSize: 10, padding: '3px 8px', borderRadius: 10, background: 'rgba(255,255,255,.16)' }}>Only you</span></div>
      <div style={{ fontSize: 12, opacity: 0.75, marginTop: 14 }}>Money in your accounts</div>
      <div style={{ fontSize: 34, fontWeight: 800, letterSpacing: '-.03em' }}>NPR 48,250</div>
      <div style={{ display: 'flex', gap: 6, marginTop: 10 }}>
        {[['Cash', '6,250'], ['Nabil Bank', '32,000'], ['eSewa', '10,000']].map(([n, v]) => (
          <div key={n} style={{ flex: 1, padding: 8, borderRadius: 12, background: 'rgba(255,255,255,.13)', fontSize: 10.5 }}>{n}<b style={{ display: 'block', fontSize: 12.5 }}>{v}</b></div>
        ))}
      </div>
      <div style={{ marginTop: 18, padding: 14, borderRadius: 18, background: 'rgba(255,255,255,.1)', display: 'flex', gap: 14, alignItems: 'center' }}>
        <svg width="96" height="96" viewBox="0 0 42 42" style={{ transform: 'rotate(-90deg)' }}>
          {segs.map(([c, p]) => {
            const el = <circle key={c} cx="21" cy="21" r="15.9" fill="none" stroke={c} strokeWidth="6" strokeDasharray={`${p} ${100 - p}`} strokeDashoffset={-acc} />;
            acc += p;
            return el;
          })}
        </svg>
        <div style={{ fontSize: 11, lineHeight: 1.8 }}>
          {['Food 38%', 'Transport 22%', 'Shopping 18%', 'Rent 12%', 'Health 10%'].map((t, i) => (
            <div key={t}><span style={{ display: 'inline-block', width: 8, height: 8, borderRadius: 2, background: segs[i][0], marginRight: 6 }} />{t}</div>
          ))}
        </div>
      </div>
      <div style={{ marginTop: 12, fontSize: 11, opacity: 0.8 }}>Kartik 2083 · budget 72% used · on track</div>
      <div style={{ marginTop: 6, height: 8, borderRadius: 4, background: 'rgba(255,255,255,.15)', overflow: 'hidden' }}><div style={{ width: '72%', height: '100%', background: '#8beac4' }} /></div>
    </div>
  );
}

export function ScreenFeed() {
  return (
    <>
      <div className="appbar"><img loading="lazy" decoding="async" className="av" src={av('dhaka-topi-dai')} alt="" /><div><small style={{ color: C.grey }}>Good evening</small><b>Bikash</b></div></div>
      <div style={{ padding: 10, display: 'grid', gap: 10, alignContent: 'start', background: '#eef3f1', height: 'calc(100% - 96px)' }}>
        <div style={{ background: '#fff', borderRadius: 18, padding: 12, border: '1px solid #c9eee2' }}>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}><img loading="lazy" decoding="async" src="/brand/app-icon.webp" alt="" style={{ width: 30, height: 30, borderRadius: '50%' }} /><b>Jhamgat</b><span style={{ color: '#1d9bf0' }}>✔</span><span style={{ fontSize: 10.5, color: C.grey, marginLeft: 'auto' }}>Everyone</span></div>
          <div style={{ marginTop: 8, fontWeight: 700, fontSize: 15 }}>Hello World! New Beginnings</div>
          <div style={{ marginTop: 8, display: 'flex', gap: 16, fontSize: 11.5, color: C.grey }}><span>♥ 12</span><span>Comment</span></div>
        </div>
        <div style={{ background: '#fff', borderRadius: 18, padding: 12 }}>
          <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}><img loading="lazy" decoding="async" src={av('teej-didi')} alt="" style={{ width: 30, height: 30, borderRadius: '50%' }} /><b>Asha Rai</b><span style={{ fontSize: 10.5, color: C.grey, marginLeft: 'auto' }}>Contacts</span></div>
          <div style={{ marginTop: 8 }}>Best sekuwa near Boudha. Who's in for Saturday?</div>
          <div style={{ marginTop: 8, padding: '8px 10px', borderRadius: 12, background: '#fdf0f7', fontSize: 11.5, display: 'flex', gap: 14 }}><b style={{ color: '#7360f2' }}>23 views</b><b style={{ color: '#e6399b' }}>♥ 8 supports</b></div>
        </div>
      </div>
    </>
  );
}

export function ScreenCall() {
  return (
    <div style={{ height: '100%', background: 'linear-gradient(180deg,#0a8f78,#06372f 55%,#041f1b)', color: '#fff', textAlign: 'center', paddingTop: 90 }}>
      <div style={{ fontSize: 11, opacity: 0.7 }}>Jhamgat voice call · encrypted</div>
      <div style={{ position: 'relative', width: 140, height: 140, margin: '60px auto 22px' }}>
        <span style={{ position: 'absolute', inset: -18, borderRadius: '50%', border: '1px solid rgba(255,255,255,.25)' }} />
        <span style={{ position: 'absolute', inset: -36, borderRadius: '50%', border: '1px solid rgba(255,255,255,.12)' }} />
        <img loading="lazy" decoding="async" src={av('teej-didi')} alt="" style={{ width: 140, height: 140, borderRadius: '50%' }} />
      </div>
      <div style={{ fontSize: 26, fontWeight: 800 }}>Asha Rai</div>
      <div style={{ opacity: 0.8, marginTop: 4 }}>02:14</div>
      <div style={{ position: 'absolute', left: 0, right: 0, bottom: 60, display: 'flex', justifyContent: 'center', gap: 28 }}>
        {['#ffffff26', '#e5174b', '#ffffff26'].map((b, k) => (
          <span key={k} style={{ width: 62, height: 62, borderRadius: '50%', background: b, display: 'grid', placeItems: 'center' }}>
            <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#fff" strokeWidth="2" strokeLinecap="round">
              {k === 0 ? <path d="M4 10v4h4l5 4V6L8 10zM16 9a4 4 0 0 1 0 6" /> : k === 1 ? <path d="M3 14c5-5 13-5 18 0l-3 3-3-2v-2a10 10 0 0 0-6 0v2l-3 2z" /> : <path d="M12 3a3 3 0 0 1 3 3v5a3 3 0 0 1-6 0V6a3 3 0 0 1 3-3zM6 11a6 6 0 0 0 12 0M12 17v4" />}
            </svg>
          </span>
        ))}
      </div>
    </div>
  );
}

export function ScreenCalendar() {
  const spend: Record<number, string> = { 3: '−450', 6: '−1.2k', 9: '−300', 12: '+25k', 15: '−800', 17: '−2.1k', 21: '−600', 24: '−350' };
  return (
    <>
      <div className="appbar" style={{ justifyContent: 'space-between' }}><b className="np" style={{ fontSize: 16 }}>कार्तिक २०८३</b><span style={{ fontSize: 11.5, color: C.grey }}>Oct – Nov 2026</span></div>
      <div style={{ padding: 12 }}>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 5, fontSize: 10, color: C.grey, textAlign: 'center', marginBottom: 6 }}>
          {['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((d, i) => <span key={i}>{d}</span>)}
        </div>
        {/* 1 Kartik 2083 is a Sunday (18 Oct 2026); 30 days. */}
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 5 }}>
          {Array.from({ length: 30 }, (_, i) => i + 1).map((d) => (
            <div key={d} style={{ aspectRatio: '1', borderRadius: 9, background: d === 8 ? C.teal : '#fff', color: d === 8 ? '#fff' : C.ink, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', fontSize: 11.5, fontWeight: 700 }}>
              {d}
              {spend[d] && <span style={{ fontSize: 8, color: d === 8 ? '#fff' : spend[d].startsWith('+') ? '#12b76a' : '#e5174b' }}>{spend[d]}</span>}
            </div>
          ))}
        </div>
        <div style={{ marginTop: 12, padding: 12, borderRadius: 14, background: '#fff', display: 'flex', justifyContent: 'space-between', fontSize: 12 }}>
          <span>Income <b style={{ color: '#12b76a' }}>NPR 25,000</b></span><span>Spent <b style={{ color: '#e5174b' }}>NPR 6,300</b></span>
        </div>
      </div>
    </>
  );
}

export function ScreenAvatars() {
  const keys = ['dhaka-topi-dai', 'teej-didi', 'sherpa-dai', 'red-panda', 'momo', 'kumari', 'rhino', 'chiya', 'lakhe', 'danfe', 'gurkha', 'nepal-flag'];
  return (
    <>
      <div className="appbar"><b>Your profile picture</b></div>
      <div style={{ padding: 14, textAlign: 'center' }}>
        <img loading="lazy" decoding="async" src={av('dhaka-topi-dai')} alt="" style={{ width: 96, height: 96, borderRadius: '50%', margin: '4px auto 10px', boxShadow: '0 0 0 4px #fff, 0 0 0 7px #0a8f78' }} />
        <b>Pick a photo or an avatar</b>
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(4,1fr)', gap: 10, marginTop: 16 }}>
          {keys.map((k, i) => <img loading="lazy" decoding="async" key={k} src={av(k)} alt="" style={{ width: '100%', borderRadius: '50%', outline: i === 0 ? '3px solid #e6399b' : 'none', outlineOffset: 2 }} />)}
        </div>
      </div>
    </>
  );
}

/** Which screen shows a feature (the admin panel's "icon" names). */
export function screenFor(icon: string, qr?: string): ReactNode {
  switch (icon) {
    case 'chat': return <ScreenChat />;
    case 'split': return <ScreenBill />;
    case 'pay': return <ScreenPay qr={qr} />;
    case 'money': return <ScreenMoney />;
    case 'calendar': return <ScreenCalendar />;
    case 'feed': return <ScreenFeed />;
    case 'plan': return <ScreenPlan />;
    case 'avatar': return <ScreenAvatars />;
    case 'call': return <ScreenCall />;
    default: return <ScreenChat />;
  }
}
