'use client';
import { useEffect, useState } from 'react';
import { Rise } from './Sections';

/**
 * "Jhamgat on your computer": one big button that fits this visitor's computer (Mac with Apple silicon, Intel Mac,
 * Windows), the other downloads underneath, what the desktop and web apps do, and Google Play for phones.
 */
type Os = 'mac' | 'mac-intel' | 'windows' | 'phone' | 'other';
const LABEL: Record<'mac' | 'mac-intel' | 'windows', string> = { mac: 'Mac (Apple silicon)', 'mac-intel': 'Mac (Intel)', windows: 'Windows 10 and 11' };

async function detect(): Promise<Os> {
  const ua = navigator.userAgent;
  if (/Android|iPhone|iPad|iPod/i.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) return 'phone';
  if (/Windows/i.test(ua)) return 'windows';
  if (!/Mac OS X|Macintosh/i.test(ua)) return 'other';
  // Apple silicon or Intel? Chrome and Edge can say; otherwise the graphics chip gives it away.
  try {
    const uad = (navigator as Navigator & { userAgentData?: { getHighEntropyValues: (k: string[]) => Promise<{ architecture?: string }> } }).userAgentData;
    const v = await uad?.getHighEntropyValues(['architecture']);
    if (v?.architecture) return v.architecture === 'arm' ? 'mac' : 'mac-intel';
  } catch {}
  try {
    const gl = document.createElement('canvas').getContext('webgl');
    const ext = gl?.getExtension('WEBGL_debug_renderer_info');
    const gpu = ext && gl ? String(gl.getParameter(ext.UNMASKED_RENDERER_WEBGL)) : '';
    if (/Apple M\d|Apple GPU/i.test(gpu)) return 'mac';
    if (/Intel|AMD|Radeon|NVIDIA/i.test(gpu)) return 'mac-intel';
  } catch {}
  return 'mac';
}

const Apple = () => (
  <svg viewBox="0 0 24 24" width="22" height="22" fill="currentColor" aria-hidden>
    <path d="M16.37 12.6c-.02-2.13 1.74-3.16 1.82-3.21-1-1.45-2.54-1.65-3.08-1.67-1.31-.13-2.56.77-3.23.77-.66 0-1.69-.75-2.78-.73-1.43.02-2.75.83-3.49 2.11-1.49 2.58-.38 6.4 1.07 8.5.71 1.02 1.55 2.17 2.66 2.13 1.07-.04 1.47-.69 2.76-.69s1.65.69 2.78.67c1.15-.02 1.88-1.04 2.58-2.07.81-1.19 1.15-2.34 1.17-2.4-.03-.01-2.24-.86-2.26-3.41ZM14.25 6.34c.59-.71.99-1.7.88-2.69-.85.03-1.88.57-2.49 1.28-.55.63-1.03 1.64-.9 2.61.95.07 1.92-.48 2.51-1.2Z" />
  </svg>
);
const Windows = () => (
  <svg viewBox="0 0 24 24" width="20" height="20" fill="currentColor" aria-hidden>
    <path d="M3 5.1 10.4 4v7.2H3V5.1Zm8.3-1.2L21 2.5v8.7h-9.7V3.9ZM3 12.8h7.4V20L3 18.9v-6.1Zm8.3 0H21v8.7l-9.7-1.4v-7.3Z" />
  </svg>
);

const FEATURES: [string, string, string][] = [
  ['💬', 'All your chats, on a big screen', 'The same chats as your phone, synced. Type with a real keyboard, drag in photos, paste screenshots.'],
  ['🎥', 'HD video calls', 'One-to-one and group video calls with speaker view, reactions and raised hands.'],
  ['🖥️', 'Screen sharing with drawing', 'Share your screen or one window, then draw on it together: pen, highlighter, arrows, boxes and a laser pointer.'],
  ['🎙️', 'Spaces and voice rooms', 'Make a space for your club, office or family, with channels for topics and voice rooms people can drop into.'],
  ['🧾', 'Bills, split and paid', 'Add a bill, split it equally or exactly, pay your share with the payer’s QR, and confirm money you receive.'],
  ['✨', 'GIFs, stickers, status', 'Animated emoji, GIFs, stickers, a status that clears itself, and posts you share only with the people you choose.'],
];

export function DesktopSection({ playUrl }: { playUrl: string }) {
  const [os, setOs] = useState<Os>('other');
  const [version, setVersion] = useState('');
  const [ready, setReady] = useState<string[] | null>(null);
  useEffect(() => {
    detect().then(setOs);
    fetch('/download/latest.json')
      .then((r) => (r.ok ? r.json() : null))
      .then((v) => {
        setVersion(v?.version || '');
        setReady(v?.platforms || []);
      })
      .catch(() => setReady([]));
  }, []);
  const main: 'mac' | 'mac-intel' | 'windows' | null = os === 'mac' || os === 'mac-intel' || os === 'windows' ? os : null;
  const has = (p: string) => !ready || ready.includes(p);
  const others = (['mac', 'mac-intel', 'windows'] as const).filter((p) => p !== main && has(p));
  return (
    <section className="dark desk" id="desktop">
      <div className="wrap">
        <Rise className="center">
          <p className="kicker">Jhamgat for Mac and Windows</p>
          <h2 className="headline" style={{ maxWidth: 900, margin: '0 auto' }}>Your chats, calls and bills. On your computer.</h2>
          <p className="sub" style={{ maxWidth: 680, margin: '18px auto 0' }}>
            Sign in by scanning a QR code with the Jhamgat app on your phone. Everything stays in sync.
          </p>
          <div className="desk-cta">
            {main && has(main) ? (
              <a className="pill big" href={'/download/' + main} download>
                {main === 'windows' ? <Windows /> : <Apple />} Download for {main === 'windows' ? 'Windows' : 'Mac'}
              </a>
            ) : os === 'phone' ? (
              <a className="pill big" href={playUrl} target="_blank" rel="noopener">
                Get Jhamgat on Google Play
              </a>
            ) : (
              <>
                <a className="pill big" href="/download/mac" download>
                  <Apple /> Download for Mac
                </a>
                <a className="pill big ghost" href="/download/windows" download>
                  <Windows /> Download for Windows
                </a>
              </>
            )}
          </div>
          <p className="desk-meta">
            {main && LABEL[main]}
            {version && (main ? ' · ' : '') + 'Version ' + version}
            {main && ' · Free'}
          </p>
          {main && others.length > 0 && (
            <p className="desk-other">
              Also for{' '}
              {others.map((p, i) => (
                <span key={p}>
                  {i > 0 && ' · '}
                  <a href={'/download/' + p} download>
                    {LABEL[p]}
                  </a>
                </span>
              ))}
            </p>
          )}
          {os === 'mac' || os === 'mac-intel' ? (
            <div className="desk-help">
              <p>Open the downloaded file and drag Jhamgat into Applications.</p>
              <details>
                <summary>Mac says it “could not verify Jhamgat”?</summary>
                <ol>
                  <li>Click <b>Done</b> on that message (not Move to Trash).</li>
                  <li>Open <b>System Settings → Privacy &amp; Security</b> and scroll down.</li>
                  <li>Next to “Jhamgat was blocked”, click <b>Open Anyway</b>, enter your Mac password, then click <b>Open</b>.</li>
                </ol>
                <p>You only need to do this once. Updates install without asking again.</p>
              </details>
            </div>
          ) : os === 'windows' ? (
            <p className="desk-help">Run the downloaded file. If Windows shows “Windows protected your PC”, choose More info → Run anyway.</p>
          ) : null}
        </Rise>
        <div className="desk-grid">
          {FEATURES.map(([icon, title, text], i) => (
            <Rise key={title} delay={0.05 * i} className="desk-card">
              <span className="desk-icon">{icon}</span>
              <h3>{title}</h3>
              <p>{text}</p>
            </Rise>
          ))}
        </div>
        <Rise className="desk-web">
          <div>
            <h3>No install? Use Jhamgat in your browser.</h3>
            <p>Open web.jhamgat.com on any computer and scan the QR code with your phone. Calls, screen sharing and bills work there too.</p>
          </div>
          <a className="pill" href="https://web.jhamgat.com" target="_blank" rel="noopener">
            Open Jhamgat Web
          </a>
        </Rise>
        <Rise className="desk-phone">
          <p>On your phone?</p>
          <a href={playUrl} target="_blank" rel="noopener" className="play" aria-label="Get it on Google Play">
            <svg viewBox="0 0 24 24" width="22" height="22" aria-hidden>
              <path fill="#34a853" d="M3.6 2.3 13.4 12 3.6 21.7c-.4-.2-.6-.6-.6-1.1V3.4c0-.5.2-.9.6-1.1Z" />
              <path fill="#fbbc04" d="m16.7 15.3-3.3-3.3 3.3-3.3 3.8 2.2c1.1.6 1.1 1.7 0 2.3l-3.8 2.1Z" />
              <path fill="#4285f4" d="M16.7 15.3 13.4 12l-9.8 9.7c.4.2.9.2 1.4-.1l11.7-6.3Z" />
              <path fill="#ea4335" d="M16.7 8.7 5 2.4c-.5-.3-1-.3-1.4-.1L13.4 12l3.3-3.3Z" />
            </svg>
            <span>
              <small>Get it on</small>
              <b>Google Play</b>
            </span>
          </a>
        </Rise>
      </div>
    </section>
  );
}
