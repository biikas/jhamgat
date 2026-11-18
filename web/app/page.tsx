import { cookies } from 'next/headers';
import { redirect } from 'next/navigation';
import Login from '@/components/Login';
import { SESSION_COOKIE } from '@/lib/backend';

export const dynamic = 'force-dynamic';

/** Linked browsers go straight to the app; everyone else sees the QR code. */
export default async function Home() {
  if ((await cookies()).get(SESSION_COOKIE)?.value) redirect('/app');
  return <Login />;
}
