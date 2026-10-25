import type { Metadata, Viewport } from 'next';
import { Fredoka, Plus_Jakarta_Sans, Mukta } from 'next/font/google';
import { getContent } from '../lib/content';
import './globals.css';

const display = Fredoka({ subsets: ['latin'], weight: ['600', '700'], variable: '--font-display' });
const body = Plus_Jakarta_Sans({ subsets: ['latin'], weight: ['400', '500', '600', '700', '800'], variable: '--font-body' });
const np = Mukta({ subsets: ['devanagari', 'latin'], weight: ['500', '700'], variable: '--font-np' });

export const revalidate = 30;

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

export const viewport: Viewport = { themeColor: '#03110e', width: 'device-width', initialScale: 1 };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en" className={`${display.variable} ${body.variable} ${np.variable}`}>
      <body>
        <div className="sky" aria-hidden>
          <div className="blob a" />
          <div className="blob b" />
          <div className="blob c" />
        </div>
        <div className="grain" aria-hidden />
        {children}
      </body>
    </html>
  );
}
