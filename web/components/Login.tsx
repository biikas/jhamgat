'use client';
import { useCallback, useEffect, useRef, useState } from 'react';
import QRCode from 'qrcode';
import { api } from './net';

/** The QR code screen, like WhatsApp Web. A new code every minute; the phone app scans and approves it. */
export default function Login() {
  const onLinked = useCallback(() => { window.location.href = '/app'; }, []);
  const [svg, setSvg] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [expired, setExpired] = useState(false);
  const [linking, setLinking] = useState(false);
  const timers = useRef<number[]>([]);
  const fresh = useRef(0);

  const clear = () => { timers.current.forEach((t) => clearTimeout(t)); timers.current = []; };

  const start = useCallback(async () => {
    clear();
    setExpired(false);
    setError(null);
    setSvg(null);
    const round = ++fresh.current;
    try {
      const r = await api('/bff/link/start', { method: 'POST' });
      if (round !== fresh.current) return;
      setSvg(await QRCode.toString(r.qr, { type: 'svg', errorCorrectionLevel: 'M', margin: 1, color: { dark: '#0f1b2d', light: '#ffffff' } }));
      const until = Date.now() + (r.ttlSeconds || 60) * 1000;
      const poll = async () => {
        if (round !== fresh.current) return;
        try {
          const p = await api('/bff/link/poll', { method: 'POST' });
          if (p.status === 'LINKED') { setLinking(true); onLinked(); return; }
          if (p.status === 'EXPIRED' || Date.now() > until) { setExpired(true); setSvg(null); return; }
        } catch { /* network blip: keep trying */ }
        timers.current.push(window.setTimeout(poll, 2000));
      };
      timers.current.push(window.setTimeout(poll, 2000));
    } catch (e: any) {
      setError(e?.message || 'Couldn\'t get a code. Refresh the page.');
    }
  }, [onLinked]);

  useEffect(() => { start(); return clear; }, [start]);

  return (
    <main className="login">
      <div className="login-top"><img src="/jhamgat-icon.png" alt="Jhamgat" width={48} height={48} /> <b className="brand">Jhamgat</b><span className="web-tag">Web</span></div>
      <section className="login-card">
        <div className="login-text">
          <h1>Use Jhamgat on your computer</h1>
          <ol>
            <li>Open <b>Jhamgat</b> on your phone</li>
            <li>Go to <b>Chats</b>, tap <b>⋮</b> and choose <b>Linked devices</b></li>
            <li>Tap <b>Link a device</b> and point your phone at this screen</li>
          </ol>
          <p className="safety">🔒 This browser logs out by itself after 7 days. Only scan a code you opened yourself, on a computer you trust.</p>
        </div>
        <div className="qr-box">
          {linking ? <div className="qr-msg"><div className="spinner" />Opening your chats…</div>
            : error ? <div className="qr-msg">{error}<button onClick={start}>Try again</button></div>
            : expired ? <button className="qr-reload" onClick={start}>↻<span>Click to get a new code</span></button>
            : svg ? <div className="qr" aria-label="QR code to link this browser" dangerouslySetInnerHTML={{ __html: svg }} />
            : <div className="qr-msg"><div className="spinner" /></div>}
        </div>
      </section>
      <p className="login-foot">Everything in the app works here. Linking devices, changing your number, deleting your account and calls stay on your phone.</p>
    </main>
  );
}
