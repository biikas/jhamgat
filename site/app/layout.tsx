import type { Metadata, Viewport } from 'next';
import { Inter, Mukta } from 'next/font/google';
import { getContent } from '../lib/content';
import './globals.css';

const sans = Inter({ subsets: ['latin'], variable: '--font-sans', display: 'swap' });
const np = Mukta({ subsets: ['devanagari', 'latin'], weight: ['500', '600', '700'], variable: '--font-np' });

// Rendered per request from the database (cached 15 s in lib/content), so a fresh deploy never shows an empty page.
export const dynamic = 'force-dynamic';

export async function generateMetadata(): Promise<Metadata> {
  const seo = (await getContent()).seo ?? {};
  const title = seo.title || 'Jhamgat: Split bills, plan with friends, track your money';
  const description = seo.description || 'The Nepali social money app. Free on Android.';
  return {
    metadataBase: new URL('https://jhamgat.com'),
    title,
    description,
    applicationName: 'Jhamgat',
    keywords: ['Jhamgat', 'split bills Nepal', 'expense sharing', 'Nepali app', 'eSewa', 'Khalti', 'Bikram Sambat', 'money manager'],
    openGraph: { title, description, url: 'https://jhamgat.com', siteName: 'Jhamgat', type: 'website', images: ['/brand/app-icon.png'] },
    twitter: { card: 'summary', title, description, images: ['/brand/app-icon.png'] },
    other: { 'google-play-app': 'app-id=np.jhamgat.app' },
  };
}

export const viewport: Viewport = { themeColor: '#000000', width: 'device-width', initialScale: 1 };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={`${sans.variable} ${np.variable}`}>
      <body>{children}</body>
    </html>
  );
}
