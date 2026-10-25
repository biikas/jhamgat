'use client';

import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useState, type ReactNode } from 'react';

const av = (k: string) => `/avatars/${k}.png`;

/** A phone frame with a glass reflection. */
export function Phone({ children }: { children: ReactNode }) {
  return (
    <div className="phone">
      <div className="screen">{children}</div>
      <div className="glare" />
    </div>
  );
}

function AppBar({ title, sub, avatar }: { title: string; sub: string; avatar: string }) {
  return (
    <div className="appbar">
      <span style={{ fontSize: 18, color: '#111827' }}>←</span>
      <img className="av" src={avatar} alt="" />
      <div>
        <b>{title}</b>
        <small>{sub}</small>
      </div>
    </div>
  );
}

function Composer({ text }: { text?: string }) {
  return (
    <div className="composer">
      <span style={{ width: 30, height: 30, borderRadius: '50%', background: '#0a8f78', color: '#fff', display: 'grid', placeItems: 'center', fontSize: 18 }}>+</span>
      <div className="field" style={text ? { color: '#111827' } : undefined}>{text ?? 'Message Friday Friends'}</div>
      <div className="send">➤</div>
    </div>
  );
}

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
  { t: 'msg', who: 'milan', text: "I'm in! 🙌" },
  { t: 'msg', who: 'me', text: 'Booked Bhojan Griha for 7 ✨' },
  { t: 'seen' },
  { t: 'bill' },
  { t: 'paid', i: 1 },
  { t: 'msg', who: 'asha', text: 'Paid my 600 via eSewa ✅' },
  { t: 'paid', i: 2 },
];
const PEOPLE = { asha: { name: 'Asha', color: '#e6399b', av: av('teej-didi') }, milan: { name: 'Milan', color: '#ff8a3d', av: av('trekker') } };

/** The hero's phone: a group chat that plans momo night, splits the bill and gets paid, on a loop. */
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
              <motion.div key={'b' + i} className="billCard" initial={{ opacity: 0, scale: 0.6, rotate: -6, y: 30 }} animate={{ opacity: 1, scale: 1, rotate: 0, y: 0 }} transition={{ type: 'spring', stiffness: 260, damping: 18 }}>
                <div className="top"><span>🧾 Bill · paid by you</span><span>{paid.size === 2 ? 'Settled 🎉' : `${2 - paid.size} to pay`}</span></div>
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
            <motion.div key="typing" className="typing" initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
              <i /><i /><i />
            </motion.div>
          )}
        </AnimatePresence>
      </div>
      <Composer />
    </>
  );
}

function Bubble({ e, seen }: { e: Extract<Ev, { t: 'msg' }>; seen: boolean }) {
  const me = e.who === 'me';
  const p = e.who === 'me' ? null : PEOPLE[e.who];
  return (
    <motion.div
      layout
      className={`bub ${me ? 'me' : 'them'}`}
      initial={{ opacity: 0, y: 16, scale: 0.9, x: me ? 20 : -20 }}
      animate={{ opacity: 1, y: 0, scale: 1, x: 0 }}
      transition={{ type: 'spring', stiffness: 380, damping: 26 }}
    >
      {p && <div className="who" style={{ color: p.color }}>{p.name}</div>}
      {e.text}
      <div className="meta">
        7:{me ? '02' : '01'} PM {me && <span className="ticks" style={{ color: seen ? '#7360f2' : '#9aa3b2' }}>✓✓</span>}
      </div>
    </motion.div>
  );
}

/* ------------------------------------------------------------------ the four "how it works" screens */

export function ScreenChat() {
  return (
    <>
      <AppBar title="Pokhara Weekend" sub="Milan is typing…" avatar={av('machhapuchhre')} />
      <div className="chatBody">
        <div className="bub them"><div className="who" style={{ color: '#e6399b' }}>Asha</div>Lakeside on 6 Nov? 🏞️<div className="meta">6:40 PM</div></div>
        <div className="bub me">Yes! Who's driving? 🚗<div className="meta">6:41 PM <span className="ticks">✓✓</span></div></div>
        <div className="billCard" style={{ borderLeftColor: '#7a5af8' }}>
          <div className="top" style={{ color: '#5b3fd6' }}><span>📅 Plan · by Asha</span><span>4 going</span></div>
          <div className="mid"><span>Pokhara Weekend</span></div>
          <div style={{ padding: '4px 12px 10px', fontSize: 11.5, color: '#6b7280' }}>Fri 6 – Sun 8 Nov · Lakeside</div>
          <div className="split"><span className="paid">Going ✓</span><span>Maybe</span><span>Not going</span></div>
        </div>
        <div className="typing"><i /><i /><i /></div>
      </div>
      <Composer />
    </>
  );
}

export function ScreenBill() {
  return (
    <>
      <div className="appbar" style={{ justifyContent: 'space-between' }}><b>New bill</b><span style={{ color: '#0a8f78', fontWeight: 800 }}>Save</span></div>
      <div style={{ padding: 16 }}>
        <div style={{ fontSize: 11, fontWeight: 800, color: '#6b7280', letterSpacing: '.08em' }}>AMOUNT</div>
        <div style={{ fontSize: 40, fontWeight: 900, letterSpacing: '-.03em' }}>NPR 4,800</div>
        <div style={{ marginTop: 10, padding: 12, borderRadius: 14, background: '#fff', boxShadow: '0 2px 8px rgba(0,0,0,.06)' }}>🍽️ Dinner at Lakeside · paid by <b>you</b></div>
        <div style={{ display: 'flex', gap: 6, margin: '14px 0 8px' }}>
          {['Equal', 'Exact', 'Shares'].map((t, i) => (
            <span key={t} style={{ flex: 1, textAlign: 'center', padding: '8px 0', borderRadius: 12, fontWeight: 800, fontSize: 12, background: i === 0 ? '#0a8f78' : '#eef0f6', color: i === 0 ? '#fff' : '#3a4255' }}>{t}</span>
          ))}
        </div>
        {[['dhaka-topi-dai', 'You'], ['teej-didi', 'Asha'], ['trekker', 'Milan'], ['kite-kid', 'Riya']].map(([k, n]) => (
          <div key={k} style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '8px 4px', borderBottom: '1px solid #eef0f5' }}>
            <img src={av(k)} alt="" style={{ width: 32, height: 32, borderRadius: '50%' }} />
            <b style={{ fontSize: 13 }}>{n}</b>
            <span style={{ marginLeft: 'auto', fontWeight: 800 }}>NPR 1,200</span>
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
        <div style={{ fontSize: 12, color: '#6b7280', fontWeight: 700 }}>Your share of Dinner at Lakeside</div>
        <div style={{ fontSize: 38, fontWeight: 900 }}>NPR 1,200</div>
        <div style={{ margin: '14px auto', width: 170, height: 170, borderRadius: 18, background: '#fff', padding: 14, boxShadow: '0 6px 20px rgba(0,0,0,.1)' }} dangerouslySetInnerHTML={{ __html: qr ?? '' }} />
        <div style={{ display: 'flex', justifyContent: 'center', gap: 8 }}>
          {['eSewa', 'Khalti', 'Fonepay'].map((p) => (
            <span key={p} style={{ padding: '6px 10px', borderRadius: 10, background: '#eefaf5', color: '#05603a', fontWeight: 800, fontSize: 11.5 }}>{p}</span>
          ))}
        </div>
        <div style={{ marginTop: 16, padding: '13px 0', borderRadius: 16, background: '#0a8f78', color: '#fff', fontWeight: 900 }}>I've paid ✓</div>
        <div style={{ marginTop: 10, fontSize: 11.5, color: '#6b7280' }}>Bikash confirms when it arrives. Nothing is guessed.</div>
      </div>
    </>
  );
}

export function ScreenMoney() {
  const segs = [['#ff6b3d', 38], ['#0ba5ec', 22], ['#e6399b', 18], ['#7a5af8', 12], ['#12b76a', 10]] as const;
  let acc = 0;
  return (
    <div style={{ height: '100%', background: 'linear-gradient(160deg,#1e2f86,#3b5bdb)', color: '#fff', padding: '56px 16px 16px' }}>
      <div style={{ fontWeight: 800, display: 'flex', gap: 8, alignItems: 'center' }}>My Money <span style={{ fontSize: 10, padding: '3px 8px', borderRadius: 10, background: 'rgba(255,255,255,.16)' }}>🔒 Only you</span></div>
      <div style={{ fontSize: 12, opacity: .75, marginTop: 14 }}>Money in your accounts</div>
      <div style={{ fontSize: 34, fontWeight: 900, letterSpacing: '-.02em' }}>NPR 48,250</div>
      <div style={{ display: 'flex', gap: 6, marginTop: 10 }}>
        {[['💵', 'Cash', '6,250'], ['🏦', 'Nabil', '32,000'], ['📱', 'eSewa', '10,000']].map(([i, n, v]) => (
          <div key={n} style={{ flex: 1, padding: 8, borderRadius: 12, background: 'rgba(255,255,255,.13)', fontSize: 10.5 }}>{i} {n}<b style={{ display: 'block', fontSize: 12.5 }}>{v}</b></div>
        ))}
      </div>
      <div style={{ marginTop: 18, padding: 14, borderRadius: 18, background: 'rgba(255,255,255,.1)', display: 'flex', gap: 14, alignItems: 'center' }}>
        <svg width="96" height="96" viewBox="0 0 42 42">
          {segs.map(([c, p]) => {
            const el = <circle key={c} cx="21" cy="21" r="15.9" fill="none" stroke={c} strokeWidth="6" strokeDasharray={`${p} ${100 - p}`} strokeDashoffset={25 - acc} />;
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
      <div style={{ marginTop: 12, fontSize: 11, opacity: .8 }}>Kartik 2083 · budget 72% used · on track ✓</div>
      <div style={{ marginTop: 6, height: 8, borderRadius: 4, background: 'rgba(255,255,255,.15)', overflow: 'hidden' }}><div style={{ width: '72%', height: '100%', background: '#8beac4' }} /></div>
    </div>
  );
}
