'use client';
import { useEffect, useState } from 'react';
import Login from '@/components/Login';
import Messenger from '@/components/Messenger';
import { api } from '@/components/net';

export default function Home() {
  const [me, setMe] = useState<any>(undefined);
  useEffect(() => {
    api('/api/me').then(setMe).catch(() => setMe(null));
  }, []);
  if (me === undefined) return <div className="splash"><div className="spinner" /></div>;
  if (me === null) return <Login onLinked={() => api('/api/me').then(setMe).catch(() => setMe(null))} />;
  return <Messenger me={me} onLoggedOut={() => setMe(null)} />;
}
