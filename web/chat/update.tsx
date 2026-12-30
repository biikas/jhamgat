import { useEffect, useState } from 'react';
import { Download, RefreshCw, Sparkles, X } from 'lucide-react';
import { desktop } from './format';

/**
 * Jhamgat Desktop updates. "Update available": a card the person can put off with Later. "Update required" (below
 * the minimum set in Admin → System): covers the app until it's updated. Downloading and installing happen in the
 * app; Jhamgat restarts on the new version.
 */
type UpdateState = {
  current: string;
  latest: string;
  available: boolean;
  required: boolean;
  message: string;
  phase: 'idle' | 'downloading' | 'installing' | 'manual' | 'error';
  progress: number;
  error: string;
};

export function Updates() {
  const [s, setS] = useState<UpdateState>();
  const [later, setLater] = useState(() => sessionStorage.getItem('jw-update-later') || '');
  useEffect(() => {
    if (!desktop) return;
    const on = (e: Event) => setS((e as CustomEvent).detail);
    addEventListener('app-update', on);
    fetch('/bff/update/state', { method: 'POST' })
      .then((r) => r.json())
      .then((x) => x?.current && setS(x))
      .catch(() => {});
    return () => removeEventListener('app-update', on);
  }, []);
  if (!s || !s.available) return null;
  const working = s.phase === 'downloading' || s.phase === 'installing';
  if (!s.required && later === s.latest && !working) return null;
  const install = () => fetch('/bff/update/install', { method: 'POST' }).catch(() => {});
  const body = (
    <>
      <span className="update-icon">{s.required ? <RefreshCw /> : <Sparkles />}</span>
      <h2>{s.required ? 'Update Jhamgat to keep going' : 'A new Jhamgat is here'}</h2>
      <p className="update-ver">
        {s.current} → <b>{s.latest}</b>
      </p>
      {s.message && <p className="update-notes">{s.message}</p>}
      {s.required && !s.message && <p className="update-notes">This version can’t be used any more. Updating takes a minute; your chats stay as they are.</p>}
      {working ? (
        <div className="update-progress" role="progressbar" aria-valuenow={s.progress} aria-valuemin={0} aria-valuemax={100}>
          <span style={{ width: (s.phase === 'installing' ? 100 : s.progress) + '%' }} />
          <small>{s.phase === 'installing' ? 'Installing… Jhamgat will restart' : 'Downloading… ' + s.progress + '%'}</small>
        </div>
      ) : (
        <>
          {s.error && <p className="notice">{s.error}</p>}
          <div className="update-actions">
            {!s.required && (
              <button
                onClick={() => {
                  sessionStorage.setItem('jw-update-later', s.latest);
                  setLater(s.latest);
                }}
              >
                Later
              </button>
            )}
            <button className="primary" onClick={install}>
              <Download /> {s.phase === 'error' ? 'Try again' : 'Update now'}
            </button>
          </div>
        </>
      )}
    </>
  );
  return s.required ? (
    <div className="update-wall" role="alertdialog" aria-label="Update required">
      <div className="update-card">{body}</div>
    </div>
  ) : (
    <div className="update-card floating" role="dialog" aria-label="Update available">
      {!working && (
        <button
          className="update-close"
          aria-label="Later"
          onClick={() => {
            sessionStorage.setItem('jw-update-later', s.latest);
            setLater(s.latest);
          }}
        >
          <X />
        </button>
      )}
      {body}
    </div>
  );
}
