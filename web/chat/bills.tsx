import { useEffect, useMemo, useRef, useState } from 'react';
import QRCode from 'qrcode';
import {
  ArrowDownLeft,
  ArrowLeft,
  ArrowUpRight,
  BellRing,
  Check,
  CheckCircle2,
  Clock3,
  Copy,
  ImagePlus,
  Plus,
  Receipt,
  ScreenShare,
  Wallet,
  X,
} from 'lucide-react';
import { amount, api, file, Person } from './api';
import { Avatar } from './thread';
import { Panel } from './panels';
import { toast } from './menu';

/**
 * Bills in a chat, the same bills and payments as the phone app: add a bill and split it, see who owes what, pay
 * your share (the payer's QR or wallet details, then "I paid" with a screenshot), and confirm money you received.
 */

type Position = { share: number; confirmed: number; pending: number; outstanding: number; available: number; state: string };
type BillRow = {
  id: number;
  title: string;
  total: number;
  expenseDate: string;
  status: string;
  payer: Person;
  myRole: 'PAYER' | 'PARTICIPANT' | 'VIEWER';
  me?: Position;
  state?: string;
  summaryLine?: string;
};
type MoneyView = {
  owe: number;
  owed: number;
  oweTo: { user: Person; amount: number }[];
  owedBy: { user: Person; amount: number }[];
  groupSpending: number;
  expenses: BillRow[];
};
type Claim = {
  id: number;
  kind: string;
  sender: Person;
  recipient: Person;
  amount: number;
  status: string;
  method?: string;
  createdAt: string;
};
type Bill = {
  id: number;
  groupId: number;
  title: string;
  category?: string;
  merchant?: string;
  note?: string;
  expenseDate: string;
  total: number;
  payer: Person;
  author: Person;
  status: string;
  splitMode: string;
  receiptFileId?: number;
  myRole: string;
  isAuthor: boolean;
  shares: { user: Person; amount: number; isPayer: boolean; isMe: boolean }[];
  me?: Position;
  claims: Claim[];
  timeline: { at: string; type: string; text: string; note?: string }[];
  actions: string[];
};
type Destination = {
  id: number;
  providerLabel: string;
  recipientName: string;
  accountIdentifier?: string;
  qrPayload?: string;
  qrFileId?: number;
  sourceLabel?: string;
};
type PayContext = {
  title: string;
  recipient: Person;
  recipientFirstName: string;
  position: Position;
  destination?: Destination;
  otherDestinations?: Destination[];
  reference: string;
  live: boolean;
};
type Member = { user: Person; isMe: boolean };

const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : Math.random().toString(36).slice(2) + Date.now());
const toMinor = (s: string) => Math.round(parseFloat(s.replace(/,/g, '')) * 100);
const STATE: Record<string, [string, string]> = {
  UNPAID: ['To pay', 'due'],
  PARTLY_PAID: ['Part paid', 'due'],
  PENDING: ['Waiting to be confirmed', 'wait'],
  SETTLED: ['Settled', 'ok'],
  OVERPAID: ['Overpaid', 'wait'],
};
const CATEGORIES: [string, string][] = [
  ['FOOD', '🍽️ Food & drink'],
  ['TICKETS', '🎟️ Tickets'],
  ['TRANSPORT', '🚕 Transport'],
  ['STAY', '🏨 Stay'],
  ['SHOPPING', '🛍️ Shopping'],
  ['OTHER', '🧾 Other'],
];

function chip(state?: string) {
  const [label, tone] = STATE[state || ''] || [state ? state.replace(/_/g, ' ').toLowerCase() : '', ''];
  return label ? <span className={'bill-chip ' + tone}>{label}</span> : null;
}

async function upload(f: File, purpose: 'RECEIPT' | 'PROOF') {
  if (!/^image\/(jpeg|png|webp)$/.test(f.type) || f.size > 8 * 1024 * 1024) throw Error('Choose a JPG, PNG or WebP photo under 8 MB.');
  const form = new FormData();
  form.append('file', f);
  form.append('purpose', purpose);
  return (await api<{ id: number }>('/files', form)).id;
}

/** One frame of a screen or window the person picks, as a photo (payment screenshots straight from a banking site). */
export async function captureScreenshot(): Promise<File | undefined> {
  let stream: MediaStream | undefined;
  try {
    stream = await navigator.mediaDevices.getDisplayMedia({ video: true, audio: false });
    const video = document.createElement('video');
    video.muted = true;
    video.srcObject = stream;
    await video.play();
    await new Promise((r) => setTimeout(r, 300));
    const scale = Math.min(1, 2560 / Math.max(video.videoWidth, video.videoHeight));
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(video.videoWidth * scale);
    canvas.height = Math.round(video.videoHeight * scale);
    canvas.getContext('2d')!.drawImage(video, 0, 0, canvas.width, canvas.height);
    const blob = await new Promise<Blob | null>((r) => canvas.toBlob(r, 'image/jpeg', 0.9));
    if (!blob) return undefined;
    const stamp = new Date().toISOString().slice(0, 19).replace(/[T:]/g, '-');
    return new File([blob], 'screenshot-' + stamp + '.jpg', { type: 'image/jpeg' });
  } catch (e) {
    if (!/NotAllowed|Permission|AbortError/i.test(String(e))) toast('Couldn’t capture the screen.');
    return undefined;
  } finally {
    stream?.getTracks().forEach((t) => t.stop());
  }
}

export type BillScreen = { at: 'list' } | { at: 'add' } | { at: 'bill'; id: number } | { at: 'pay'; id: number };

/** The bills sheet for one chat. Opens on a bill when given one. */
export function Bills({
  groupId,
  name,
  currency = 'NPR',
  members,
  start,
  close,
}: {
  groupId: number;
  name: string;
  currency?: string;
  members: Member[];
  start?: BillScreen;
  close: () => void;
}) {
  const [screen, go] = useState<BillScreen>(start || { at: 'list' });
  const [money, setMoney] = useState<MoneyView>();
  const [error, setError] = useState('');
  const load = () =>
    api<MoneyView>('/groups/' + groupId + '/money')
      .then((m) => (setMoney(m), setError('')))
      .catch((e) => setError(e.message));
  useEffect(() => {
    load();
  }, [groupId]);
  const back = () => (load(), go({ at: 'list' }));
  const title =
    screen.at === 'add' ? 'Add a bill' : screen.at === 'pay' ? 'Pay your share' : screen.at === 'bill' ? 'Bill' : 'Bills · ' + name;
  return (
    <Panel title={title} close={close}>
      <div className="bills">
        {screen.at !== 'list' && (
          <button className="bill-back" onClick={screen.at === 'pay' ? () => go({ at: 'bill', id: screen.id }) : back}>
            <ArrowLeft /> {screen.at === 'pay' ? 'Back to the bill' : 'All bills'}
          </button>
        )}
        {screen.at === 'list' && <List money={money} error={error} currency={currency} go={go} />}
        {screen.at === 'add' && <AddBill groupId={groupId} currency={currency} members={members} done={(id) => (load(), go({ at: 'bill', id }))} />}
        {screen.at === 'bill' && <BillView id={screen.id} currency={currency} go={go} changed={load} />}
        {screen.at === 'pay' && <Pay id={screen.id} currency={currency} done={() => (load(), go({ at: 'bill', id: screen.id }))} />}
      </div>
    </Panel>
  );
}

function List({ money, error, currency, go }: { money?: MoneyView; error: string; currency: string; go: (s: BillScreen) => void }) {
  if (error) return <p className="notice">{error}</p>;
  if (!money) return <p className="bill-muted">Loading bills…</p>;
  const due = money.expenses.filter((e) => e.me && e.me.available > 0);
  return (
    <>
      <div className="bill-totals">
        <section className="owed">
          <ArrowDownLeft />
          <span>Owed to you</span>
          <strong>{amount(money.owed, currency)}</strong>
          {money.owedBy.slice(0, 3).map((o) => (
            <small key={o.user.id}>
              {o.user.name.split(' ')[0]} · {amount(o.amount, currency)}
            </small>
          ))}
        </section>
        <section className="owe">
          <ArrowUpRight />
          <span>You owe</span>
          <strong>{amount(money.owe, currency)}</strong>
          {money.oweTo.slice(0, 3).map((o) => (
            <small key={o.user.id}>
              {o.user.name.split(' ')[0]} · {amount(o.amount, currency)}
            </small>
          ))}
        </section>
      </div>
      <button className="primary bill-add" onClick={() => go({ at: 'add' })}>
        <Plus /> Add a bill
      </button>
      {!!due.length && (
        <>
          <h3>To pay</h3>
          {due.map((b) => (
            <button key={'due' + b.id} className="bill-row due" onClick={() => go({ at: 'pay', id: b.id })}>
              <Wallet />
              <span>
                <b>{b.title}</b>
                <small>To {b.payer.name.split(' ')[0]}</small>
              </span>
              <span className="push">
                <strong>{amount(b.me!.available, currency)}</strong>
                <u>Pay</u>
              </span>
            </button>
          ))}
        </>
      )}
      <h3>All bills · {amount(money.groupSpending, currency)} spent together</h3>
      {!money.expenses.length && <p className="bill-muted">No bills yet. Add one and Jhamgat splits it for everyone.</p>}
      {money.expenses.map((b) => (
        <button key={b.id} className="bill-row" onClick={() => go({ at: 'bill', id: b.id })}>
          <Receipt />
          <span>
            <b>{b.title}</b>
            <small>{b.summaryLine || 'Paid by ' + b.payer.name}</small>
          </span>
          <span className="push">
            <strong>{amount(b.total, currency)}</strong>
            {b.status !== 'POSTED' ? chip(b.status) : chip(b.state)}
          </span>
        </button>
      ))}
    </>
  );
}

function AddBill({ groupId, currency, members, done }: { groupId: number; currency: string; members: Member[]; done: (id: number) => void }) {
  const me = members.find((m) => m.isMe)?.user;
  const [title, setTitle] = useState(''),
    [total, setTotal] = useState(''),
    [category, setCategory] = useState('FOOD'),
    [date, setDate] = useState(() => new Date().toLocaleDateString('en-CA')),
    [payer, setPayer] = useState<number | undefined>(me?.id),
    [mode, setMode] = useState<'EQUAL' | 'EXACT'>('EQUAL'),
    [who, setWho] = useState<number[]>(() => members.map((m) => m.user.id)),
    [exact, setExact] = useState<Record<number, string>>({}),
    [note, setNote] = useState(''),
    [receipt, setReceipt] = useState<File>(),
    [busy, setBusy] = useState(false),
    [error, setError] = useState(''),
    [duplicate, setDuplicate] = useState(false);
  const request = useRef(uuid());
  useEffect(() => {
    if (payer == null && me) setPayer(me.id);
  }, [me]);
  const totalMinor = toMinor(total) || 0;
  const each = who.length ? totalMinor / who.length : 0;
  const allocated = who.reduce((t, id) => t + (toMinor(exact[id] || '0') || 0), 0);
  const ok = title.trim() && totalMinor > 0 && who.length && payer != null && (mode === 'EQUAL' || allocated === totalMinor);
  async function save(confirmDuplicate = false) {
    setBusy(true);
    setError('');
    try {
      const receiptFileId = receipt ? await upload(receipt, 'RECEIPT') : undefined;
      const r = await api<{ expenseId?: number; id?: number }>('/expenses', {
        clientRequestId: request.current,
        groupId,
        title: title.trim(),
        category,
        note: note.trim() || undefined,
        expenseDate: date,
        totalMinor,
        payerId: payer,
        splitMode: mode,
        shares: who.map((id) => ({ userId: id, amountMinor: mode === 'EXACT' ? toMinor(exact[id] || '0') || 0 : undefined })),
        receiptFileId,
        confirmDuplicate,
      });
      toast('Bill added. Everyone in the split can see their share.');
      done((r.expenseId ?? r.id)!);
    } catch (e) {
      setError((e as Error).message);
      setDuplicate((e as { code?: string }).code === 'POSSIBLE_DUPLICATE');
      setBusy(false);
    }
  }
  return (
    <div className="bill-form">
      <label>
        What was it for?
        <input className="field" autoFocus maxLength={80} placeholder="Dinner at Thamel House" value={title} onChange={(e) => setTitle(e.target.value)} />
      </label>
      <div className="bill-two">
        <label>
          Total ({currency === 'NPR' ? 'Rs' : currency})
          <input className="field big" inputMode="decimal" placeholder="0.00" value={total} onChange={(e) => setTotal(e.target.value.replace(/[^\d.,]/g, ''))} />
        </label>
        <label>
          Date
          <input className="field" type="date" value={date} max={new Date().toLocaleDateString('en-CA')} onChange={(e) => setDate(e.target.value)} />
        </label>
      </div>
      <div className="bill-cats" role="radiogroup" aria-label="Category">
        {CATEGORIES.map(([k, label]) => (
          <button key={k} role="radio" aria-checked={category === k} className={category === k ? 'on' : ''} onClick={() => setCategory(k)}>
            {label}
          </button>
        ))}
      </div>
      <label>
        Paid by
        <select className="field" value={payer ?? ''} onChange={(e) => setPayer(Number(e.target.value))}>
          {members.map((m) => (
            <option key={m.user.id} value={m.user.id}>
              {m.isMe ? 'You' : m.user.name}
            </option>
          ))}
        </select>
      </label>
      <div className="bill-split-head">
        <h3>Split between {who.length}</h3>
        <div className="mx-tabs" role="tablist">
          <button role="tab" className={mode === 'EQUAL' ? 'on' : ''} onClick={() => setMode('EQUAL')}>
            Equally
          </button>
          <button role="tab" className={mode === 'EXACT' ? 'on' : ''} onClick={() => setMode('EXACT')}>
            Exact amounts
          </button>
        </div>
      </div>
      <div className="bill-people">
        {members.map((m) => {
          const on = who.includes(m.user.id);
          return (
            <label key={m.user.id} className={on ? 'on' : ''}>
              <input type="checkbox" checked={on} onChange={(e) => setWho(e.target.checked ? [...who, m.user.id] : who.filter((x) => x !== m.user.id))} />
              <Avatar person={m.user} size={30} />
              <span>{m.isMe ? 'You' : m.user.name}</span>
              {on &&
                (mode === 'EQUAL' ? (
                  <small className="push">{amount(Math.round(each), currency)}</small>
                ) : (
                  <input
                    className="field small push"
                    inputMode="decimal"
                    placeholder="0"
                    aria-label={'Amount for ' + m.user.name}
                    value={exact[m.user.id] || ''}
                    onChange={(e) => setExact({ ...exact, [m.user.id]: e.target.value.replace(/[^\d.,]/g, '') })}
                  />
                ))}
            </label>
          );
        })}
      </div>
      {mode === 'EXACT' && totalMinor > 0 && (
        <p className={'bill-left ' + (allocated === totalMinor ? 'ok' : '')}>
          {allocated === totalMinor ? (
            <>
              <Check /> Adds up to the total
            </>
          ) : allocated < totalMinor ? (
            amount(totalMinor - allocated, currency) + ' left to assign'
          ) : (
            amount(allocated - totalMinor, currency) + ' too much'
          )}
        </p>
      )}
      <label>
        Note (optional)
        <input className="field" maxLength={300} value={note} onChange={(e) => setNote(e.target.value)} />
      </label>
      <label className="photo-input">
        <ImagePlus />
        {receipt ? receipt.name : 'Attach the receipt (optional)'}
        <input type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => setReceipt(e.target.files?.[0])} />
      </label>
      {error && <p className="notice">{error}</p>}
      {duplicate ? (
        <button className="primary wide" disabled={busy} onClick={() => save(true)}>
          It’s a separate bill, add it anyway
        </button>
      ) : null}
      <button className={duplicate ? 'wide bill-secondary' : 'primary wide'} disabled={!ok || busy} onClick={() => (duplicate ? (setDuplicate(false), setError('')) : save())} hidden={duplicate}>
        {busy ? 'Adding…' : totalMinor ? 'Add bill · ' + amount(totalMinor, currency) : 'Add bill'}
      </button>
    </div>
  );
}

function BillView({ id, currency, go, changed }: { id: number; currency: string; go: (s: BillScreen) => void; changed: () => void }) {
  const [bill, setBill] = useState<Bill>();
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);
  const load = () =>
    api<Bill>('/expenses/' + id)
      .then(setBill)
      .catch((e) => setError(e.message));
  useEffect(() => {
    load();
  }, [id]);
  if (error) return <p className="notice">{error}</p>;
  if (!bill) return <p className="bill-muted">Loading…</p>;
  const can = (a: string) => bill.actions.includes(a);
  const run = async (f: () => Promise<unknown>, done: string) => {
    setBusy(true);
    try {
      await f();
      toast(done);
      await load();
      changed();
    } catch (e) {
      toast((e as Error).message);
    } finally {
      setBusy(false);
    }
  };
  const claimAction = async (c: Claim, action: 'confirm' | 'not-received') => {
    const detail = await api<{ lockVersion: number }>('/claims/' + c.id);
    return api('/claims/' + c.id + '/' + action, { lockVersion: detail.lockVersion, note: action === 'not-received' ? 'I can’t see this payment yet.' : undefined });
  };
  const toConfirm = bill.claims.filter((c) => c.status === 'AWAITING_CONFIRMATION' && c.recipient && bill.myRole === 'PAYER');
  const paidBy = (uid: number) =>
    bill.claims.filter((c) => c.sender?.id === uid && c.kind === 'PAYMENT').reduce(
      (t, c) => {
        if (c.status === 'CONFIRMED') t.confirmed += c.amount;
        else if (c.status === 'AWAITING_CONFIRMATION') t.pending += c.amount;
        return t;
      },
      { confirmed: 0, pending: 0 },
    );
  return (
    <div className="bill-view">
      <header className="bill-hero">
        <Receipt />
        <div>
          <h3>{bill.title}</h3>
          <small>
            {new Date(bill.expenseDate).toLocaleDateString([], { day: 'numeric', month: 'short', year: 'numeric' })} · Paid by{' '}
            {bill.myRole === 'PAYER' ? 'you' : bill.payer.name}
            {bill.merchant ? ' · ' + bill.merchant : ''}
          </small>
        </div>
        <strong>{amount(bill.total, currency)}</strong>
      </header>
      {bill.status !== 'POSTED' && <p className="bill-status">{chip(bill.status)}</p>}
      {bill.me && bill.myRole === 'PARTICIPANT' && (
        <div className="bill-mine">
          <span>
            Your share <b>{amount(bill.me.share, currency)}</b>
          </span>
          {chip(bill.me.state)}
          {can('PAY') && (
            <button className="primary" onClick={() => go({ at: 'pay', id })}>
              <Wallet /> Pay {amount(bill.me.available, currency)}
            </button>
          )}
        </div>
      )}
      {!!toConfirm.length && (
        <div className="bill-confirm">
          <h3>Did you get this money?</h3>
          {toConfirm.map((c) => (
            <div key={c.id} className="bill-claim">
              <Avatar person={c.sender} size={32} />
              <span>
                <b>
                  {c.sender.name.split(' ')[0]} says they paid {amount(c.amount, currency)}
                </b>
                <small>
                  {c.method ? c.method.replace('_', ' ').toLowerCase() + ' · ' : ''}
                  {new Date(c.createdAt).toLocaleString([], { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })}
                </small>
              </span>
              <button disabled={busy} onClick={() => run(() => claimAction(c, 'not-received'), 'We’ve told them you can’t see it yet.')}>
                Not received
              </button>
              <button className="primary" disabled={busy} onClick={() => run(() => claimAction(c, 'confirm'), 'Payment confirmed')}>
                <Check /> Got it
              </button>
            </div>
          ))}
        </div>
      )}
      <h3>Who owes what</h3>
      <div className="bill-shares">
        {bill.shares.map((s) => {
          const p = paidBy(s.user.id);
          const left = s.isPayer ? 0 : Math.max(0, s.amount - p.confirmed - p.pending);
          return (
            <div key={s.user.id} className="bill-share">
              <Avatar person={s.user} size={30} />
              <span>
                <b>{s.isMe ? 'You' : s.user.name}</b>
                <small>
                  {s.isPayer
                    ? 'Paid the bill'
                    : left === 0 && p.pending === 0
                      ? 'Settled'
                      : p.pending
                        ? amount(p.pending, currency) + ' waiting to be confirmed'
                        : amount(left, currency) + ' to pay'}
                </small>
              </span>
              <strong className="push">{amount(s.amount, currency)}</strong>
              {s.isPayer || (left === 0 && p.pending === 0) ? (
                <CheckCircle2 className="ok" />
              ) : bill.myRole === 'PAYER' && can('REVIEW_REPAYMENTS') && left > 0 ? (
                <button
                  className="bill-remind"
                  title={'Remind ' + s.user.name.split(' ')[0]}
                  disabled={busy}
                  onClick={() => run(() => api('/expenses/' + id + '/remind', { userId: s.user.id }), 'Reminder sent to ' + s.user.name.split(' ')[0])}
                >
                  <BellRing /> Remind
                </button>
              ) : (
                <Clock3 className="wait" />
              )}
            </div>
          );
        })}
      </div>
      {bill.receiptFileId && (
        <>
          <h3>Receipt</h3>
          <a href={file(bill.receiptFileId)} target="_blank" rel="noreferrer">
            <img className="bill-receipt" src={file(bill.receiptFileId)} alt="Receipt" />
          </a>
        </>
      )}
      {bill.note && <p className="bill-note">{bill.note}</p>}
      {can('APPROVE_AS_PAYER') && (
        <div className="bill-actions">
          <button disabled={busy} onClick={() => run(() => api('/expenses/' + id + '/decline', { reason: 'Not right' }), 'Bill declined')}>
            Decline
          </button>
          <button className="primary" disabled={busy} onClick={() => run(() => api('/expenses/' + id + '/approve', {}), 'Bill approved')}>
            Approve bill
          </button>
        </div>
      )}
      <h3>History</h3>
      <ol className="bill-timeline">
        {bill.timeline.map((t, i) => (
          <li key={i}>
            <span>{t.text}</span>
            <small>{new Date(t.at).toLocaleString([], { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' })}</small>
          </li>
        ))}
      </ol>
      {can('VOID') && (
        <button
          className="bill-void"
          disabled={busy}
          onClick={() => confirm('Cancel this bill for everyone? Shares are removed.') && run(() => api('/expenses/' + id + '/void', { reason: 'Cancelled' }), 'Bill cancelled')}
        >
          Cancel this bill
        </button>
      )}
    </div>
  );
}

function Qr({ text }: { text: string }) {
  const [src, setSrc] = useState('');
  useEffect(() => {
    QRCode.toDataURL(text, { margin: 1, width: 360, errorCorrectionLevel: 'M' })
      .then(setSrc)
      .catch(() => setSrc(''));
  }, [text]);
  return src ? <img className="bill-qr" src={src} alt="Payment QR code" /> : null;
}

function Pay({ id, currency, done }: { id: number; currency: string; done: () => void }) {
  const [ctx, setCtx] = useState<PayContext>();
  const [error, setError] = useState('');
  const [value, setValue] = useState('');
  const [method, setMethod] = useState('QR');
  const [reference, setReference] = useState('');
  const [proof, setProof] = useState<File>();
  const [busy, setBusy] = useState(false);
  const [asked, setAsked] = useState(false);
  const request = useRef(uuid());
  useEffect(() => {
    api<PayContext>('/expenses/' + id + '/pay-context')
      .then((c) => {
        setCtx(c);
        setValue(String(c.position.available / 100));
        setReference(c.reference);
        if (!c.destination) setMethod('CASH');
      })
      .catch((e) => setError(e.message));
  }, [id]);
  const preview = useMemo(() => (proof ? URL.createObjectURL(proof) : ''), [proof]);
  useEffect(() => () => {
    if (preview) URL.revokeObjectURL(preview);
  }, [preview]);
  if (error) return <p className="notice">{error}</p>;
  if (!ctx) return <p className="bill-muted">Loading payment details…</p>;
  const d = ctx.destination;
  const minor = toMinor(value) || 0;
  async function send() {
    setBusy(true);
    try {
      const proofFileId = proof ? await upload(proof, 'PROOF') : undefined;
      await api('/expenses/' + id + '/claims', {
        clientRequestId: request.current,
        amountMinor: minor,
        method,
        reference: reference.trim() || undefined,
        sentAt: new Date().toISOString(),
        proofFileId,
        destinationProfileId: method === 'CASH' ? undefined : d?.id,
        acknowledgeExcess: minor > ctx!.position.available,
      });
      toast(ctx!.recipientFirstName + ' will confirm when they see it.');
      done();
    } catch (e) {
      toast((e as Error).message);
      setBusy(false);
    }
  }
  return (
    <div className="bill-pay">
      <p className="bill-pay-to">
        <Avatar person={ctx.recipient} size={40} />
        <span>
          Pay <b>{ctx.recipient.name}</b> for {ctx.title}
          <small>Your share {amount(ctx.position.share, currency)} · left {amount(ctx.position.available, currency)}</small>
        </span>
      </p>
      {d ? (
        <div className="bill-dest">
          {d.qrFileId ? <img className="bill-qr" src={file(d.qrFileId)} alt="Payment QR code" /> : d.qrPayload ? <Qr text={d.qrPayload} /> : null}
          <div>
            <b>{d.providerLabel}</b>
            <span>{d.recipientName}</span>
            {d.accountIdentifier && (
              <button
                className="bill-copy"
                onClick={() => navigator.clipboard.writeText(d.accountIdentifier!).then(() => toast('Copied'))}
                title="Copy"
              >
                {d.accountIdentifier} <Copy />
              </button>
            )}
            {d.sourceLabel && <small>{d.sourceLabel}</small>}
            <small>Scan with your banking or wallet app, then come back and tell {ctx.recipientFirstName} you paid.</small>
          </div>
        </div>
      ) : (
        <div className="bill-dest none">
          <p>{ctx.recipientFirstName} hasn’t added payment details yet. Pay in cash or another way, or ask them to add a QR.</p>
          <button
            disabled={asked}
            onClick={() =>
              api('/expenses/' + id + '/request-payment-details', {})
                .then(() => (setAsked(true), toast('Asked ' + ctx.recipientFirstName + ' to add payment details')))
                .catch((e) => toast(e.message))
            }
          >
            {asked ? 'Asked' : 'Ask for payment details'}
          </button>
        </div>
      )}
      <div className="bill-two">
        <label>
          Amount you sent
          <input className="field big" inputMode="decimal" value={value} onChange={(e) => setValue(e.target.value.replace(/[^\d.,]/g, ''))} />
        </label>
        <label>
          How
          <select className="field" value={method} onChange={(e) => setMethod(e.target.value)}>
            {d && <option value="QR">QR / wallet</option>}
            <option value="BANK_TRANSFER">Bank transfer</option>
            <option value="WALLET">Wallet</option>
            <option value="CASH">Cash</option>
            <option value="OTHER">Other</option>
          </select>
        </label>
      </div>
      <label>
        Reference (put this in the payment remark)
        <input className="field" maxLength={60} value={reference} onChange={(e) => setReference(e.target.value)} />
      </label>
      <h3>Proof (optional)</h3>
      <div className="bill-proof">
        {preview ? (
          <span className="bill-proof-img">
            <img src={preview} alt="Payment proof" />
            <button aria-label="Remove" onClick={() => setProof(undefined)}>
              <X />
            </button>
          </span>
        ) : (
          <>
            <button onClick={async () => setProof(await captureScreenshot())}>
              <ScreenShare /> Screenshot from my screen
            </button>
            <label className="photo-input">
              <ImagePlus /> Choose a photo
              <input type="file" hidden accept="image/jpeg,image/png,image/webp" onChange={(e) => setProof(e.target.files?.[0])} />
            </label>
          </>
        )}
      </div>
      <button className="primary wide" disabled={busy || minor <= 0} onClick={send}>
        {busy ? 'Sending…' : 'I paid ' + amount(minor, currency)}
      </button>
    </div>
  );
}
