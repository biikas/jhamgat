import QRCode from 'qrcode';
import { AvatarWall, CountUp, DownloadPhone, Faq, FeatureShow, Gallery, HeroSection, MoneyVisual, Nav, NewsPhoto, Rise, ScrollWords, SplitPlayground } from '../components/Sections';
import { DesktopSection } from '../components/Desktop';
import { ExploreDemo, ExploreHero, ExploreNepal } from '../components/Explore';
import { avatarKeys, getContent, getNews, type Block } from '../lib/content';

// Rendered per request from the database (cached 15 s in lib/content), so a fresh deploy never shows an empty page.
export const dynamic = 'force-dynamic';

const PLAY = 'https://play.google.com/store/apps/details?id=np.jhamgat.app';

export default async function Home() {
  const c = await getContent();
  const hero = { ...DEFAULT_HERO, ...(c.hero ?? {}) };
  const playUrl = hero.playUrl || PLAY;
  const newsCfg: Block = c.news ?? { enabled: true, title: 'Latest from Jhamgat', count: '3' };
  const news = newsCfg.enabled === false ? [] : await getNews(Number(newsCfg.count) || 3);
  const qrSvg = await QRCode.toString(playUrl, { type: 'svg', margin: 0, color: { dark: '#000000', light: '#ffffff' } });
  const features = (c.features?.items ?? []) as { icon: string; title: string; text: string }[];
  const faq = (c.faq?.items ?? []) as { q: string; a: string }[];
  const stats: Block[] = c.stats?.enabled === false ? [] : c.stats?.items ?? [];
  const quotes: Block[] = c.testimonials?.enabled ? c.testimonials.items ?? [] : [];
  const nepal: Block[] = c.nepal?.items ?? [];
  const money = c.money ?? {};
  const dl = c.download ?? {};
  const foot = c.footer ?? {};
  const ann = c.announcement;

  return (
    <>
      {ann?.enabled && ann.text && <div className="announce">{ann.text} {ann.link && <a href={ann.link} className="chev">Learn more</a>}</div>}
      <Nav playUrl={playUrl} />
      <main>
        <ExploreHero playUrl={playUrl} />
        <ExploreDemo />
        <ExploreNepal />

        <HeroSection h={{ ...hero, playUrl }} />

        {c.statement?.text && (
          <section className="dark statement">
            <div className="wrap"><ScrollWords text={c.statement.text} /></div>
          </section>
        )}

        {features.length > 0 && <FeatureShow items={features} qr={qrSvg} />}

        <section className="light" id="split">
          <div className="wrap">
            <Rise className="center">
              <p className="kicker">Split</p>
              <h2 className="title">No more “kasle kati tirne?”</h2>
              <p className="sub">Drag the bill. Tap who was there. Done, to the paisa.</p>
            </Rise>
            <SplitPlayground />
          </div>
        </section>

        <section className="dark" id="money">
          <div className="wrap">
            <Rise className="center">
              <p className="kicker">My Money</p>
              <h2 className="title">{money.title}</h2>
              <p className="sub" style={{ maxWidth: 760, marginLeft: 'auto', marginRight: 'auto' }}>{money.text}</p>
            </Rise>
            <div className="moneyGrid">
              <Rise>
                <div style={{ fontSize: 17, color: '#86868b' }}>Money in your accounts</div>
                <div className="bigNum"><CountUp prefix="NPR " to={48250} /></div>
                <div className="facts">{(money.points ?? []).map((p: Block, i: number) => <div key={i}>{p.text}</div>)}</div>
              </Rise>
              <Rise delay={0.1}><MoneyVisual /></Rise>
            </div>
          </div>
        </section>

        {nepal.length > 0 && (
          <section className="light" id="nepal" style={{ paddingBottom: 90 }}>
            <div className="wrap"><Rise><h2 className="title" style={{ maxWidth: 760 }}>{c.nepal?.title}</h2></Rise></div>
            <Gallery>
              {nepal.map((n, i) => (
                <Rise key={i} delay={0.06 * i} className="gCard">
                  <div className="lab">{n.label}</div>
                  <h3 className={n.art === 'language' ? 'np' : undefined}>{n.title}</h3>
                  <div className="art"><Art kind={n.art} /></div>
                </Rise>
              ))}
            </Gallery>
          </section>
        )}

        <section className="dark" id="avatars" style={{ overflow: 'hidden' }}>
          <div className="wrap center">
            <Rise>
              <p className="kicker">Avatars</p>
              <h2 className="title">66 ways to be you.</h2>
              <p className="sub">Drawn for Nepal: people, animals, food and places. Or use your own photo.</p>
            </Rise>
          </div>
          <AvatarWall keys={avatarKeys()} />
        </section>

        {(stats.length > 0 || news.length > 0) && (
          <section className="light" id="news">
            <div className="wrap">
              {stats.length > 0 && (
                <>
                  <Rise className="center"><h2 className="title">The numbers.</h2></Rise>
                  <div className="tiles">
                    {stats.slice(0, 6).map((s, i) => (
                      <Rise key={i} delay={0.06 * i} className={`tile ${i === 1 ? 'ink' : ''}`}>
                        <div className="lab">{s.label}</div>
                        <div className="big"><CountUp to={Number(s.value) || 0} suffix={s.suffix} /></div>
                      </Rise>
                    ))}
                  </div>
                </>
              )}
              {news.length > 0 && (
                <>
                  <Rise className="center" style={{ marginTop: stats.length ? 130 : 0 }}><h2 className="title">{newsCfg.title}</h2></Rise>
                  <div className="news">
                    {news.map((p, i) => (
                      <Rise key={p.id} delay={0.08 * i} className="post">
                        <div className="head">
                          <img loading="lazy" decoding="async" src="/brand/app-icon.webp" alt="" />
                          <div><b>Jhamgat <span className="tick">✔</span></b><small>{new Date(p.createdAt).toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' })}</small></div>
                        </div>
                        {p.body && <div className="txt np">{p.body}</div>}
                        {p.image && <NewsPhoto id={p.id} />}
                        <div className="pf"><span>{p.supports} supports</span><span>{p.comments} comments</span></div>
                      </Rise>
                    ))}
                  </div>
                </>
              )}
              {quotes.length > 0 && (
                <div className="news" style={{ marginTop: 100 }}>
                  {quotes.map((q, i) => (
                    <Rise key={i} delay={0.06 * i} className="tile">
                      <p style={{ color: 'var(--ink)', fontSize: 21, fontWeight: 600, letterSpacing: '-.02em', margin: 0 }}>“{q.quote}”</p>
                      <p style={{ marginTop: 'auto' }}>{q.name} · {q.place}</p>
                    </Rise>
                  ))}
                </div>
              )}
            </div>
          </section>
        )}

        {faq.length > 0 && (
          <section className="light" id="faq" style={{ background: '#fff' }}>
            <div className="wrap">
              <Rise className="center"><h2 className="title">{c.faq?.title}</h2></Rise>
              <Faq items={faq} />
            </div>
          </section>
        )}

        <DesktopSection playUrl={playUrl} />

        <section className="dark dl" id="download">
          <div className="wrap">
            <Rise>
              <h2 className="headline" style={{ maxWidth: 900, margin: '0 auto' }}>{dl.title}</h2>
              <p className="sub" style={{ maxWidth: 640, margin: '18px auto 0' }}>{dl.text}</p>
              <div className="links"><a className="pill" href={playUrl} target="_blank" rel="noopener" style={{ color: '#fff', textDecoration: 'none' }}>Download free</a></div>
              <div className="qr" aria-label="QR code for Google Play" dangerouslySetInnerHTML={{ __html: qrSvg }} />
              <p style={{ color: '#86868b', fontSize: 14, marginTop: 12 }}>Scan with your phone camera</p>
            </Rise>
          </div>
          <DownloadPhone />
        </section>
      </main>

      <footer className="footer">
        <div className="wrap">
          <div className="note">Jhamgat never moves money and never asks for your bank login. Payments happen in your own banking or wallet app; Jhamgat records them and asks the other person to confirm. My Money is visible only to you.</div>
          <div className="cols">
            <div><h4>Explore</h4><a href="#explore">Explore with AI</a><a href="#features">Features</a><a href="#split">Split a bill</a><a href="#money">My Money</a><a href="#nepal">Made for Nepal</a></div>
            <div><h4>Get Jhamgat</h4><a href={playUrl} target="_blank" rel="noopener">Google Play</a><a href="#faq">Questions</a></div>
            <div><h4>Legal</h4>{foot.privacyUrl && <a href={foot.privacyUrl}>Privacy policy</a>}{foot.termsUrl && <a href={foot.termsUrl}>Terms of use</a>}{foot.deleteUrl && <a href={foot.deleteUrl}>Delete your account</a>}</div>
            <div>
              <h4>Contact</h4>
              {foot.email && <a href={`mailto:${foot.email}`}>{foot.email}</a>}
              {foot.facebook && <a href={foot.facebook} target="_blank" rel="noopener">Facebook</a>}
              {foot.instagram && <a href={foot.instagram} target="_blank" rel="noopener">Instagram</a>}
              {foot.tiktok && <a href={foot.tiktok} target="_blank" rel="noopener">TikTok</a>}
            </div>
          </div>
          <div className="bottom"><span>Copyright © {new Date().getFullYear()} Jhamgat. {foot.tagline}</span><span className="np">साथीसँगको हिसाब, अब झमेला बिना।</span></div>
        </div>
      </footer>
    </>
  );
}

const DEFAULT_HERO = {
  title: 'Plan together. Split fairly.',
  highlight: 'Know your money.',
  subtitle: 'The social money app for friends and family.',
  nepali: 'साथीसँगको हिसाब, अब झमेला बिना।',
  cta: 'Get it on Google Play',
  playUrl: PLAY,
  note: 'Android · Nepali calendar · No bank login, ever',
};

/** Illustrations for the "Made for Nepal" cards. */
function Art({ kind }: { kind: string }) {
  if (kind === 'calendar') {
    return (
      <div style={{ width: 280, marginBottom: 30, display: 'grid', gridTemplateColumns: 'repeat(7,1fr)', gap: 6 }}>
        {Array.from({ length: 28 }, (_, i) => i + 1).map((d) => (
          <div key={d} style={{ aspectRatio: '1', borderRadius: 9, display: 'grid', placeItems: 'center', fontSize: 12, fontWeight: 600, background: d === 8 ? '#0a8f78' : '#f5f5f7', color: d === 8 ? '#fff' : '#1d1d1f' }}>{d}</div>
        ))}
      </div>
    );
  }
  if (kind === 'wallets') {
    return (
      <div style={{ display: 'grid', gap: 12, marginBottom: 40, width: 260 }}>
        {[['eSewa', '#60bb46'], ['Khalti', '#5c2d91'], ['Fonepay', '#d6232a'], ['Bank QR', '#1d1d1f']].map(([n, c], i) => (
          <div key={n} style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '14px 16px', borderRadius: 16, background: '#f5f5f7', transform: `translateX(${(i % 2) * 18}px)` }}>
            <span style={{ width: 28, height: 28, borderRadius: 8, background: c }} /><b style={{ fontWeight: 600 }}>{n}</b><span style={{ marginLeft: 'auto', color: '#0a8f78' }}>✓</span>
          </div>
        ))}
      </div>
    );
  }
  if (kind === 'avatars') {
    const ks = ['dhaka-topi-dai', 'red-panda', 'momo', 'teej-didi', 'lakhe', 'sherpa-dai', 'chiya', 'kumari', 'rhino'];
    return (
      <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 84px)', gap: 12, marginBottom: 30 }}>
        {ks.map((k) => <img loading="lazy" decoding="async" key={k} src={`/avatars/${k}.webp`} alt="" style={{ width: 84, height: 84, borderRadius: '50%' }} />)}
      </div>
    );
  }
  if (kind === 'themes') {
    return (
      <div style={{ display: 'flex', gap: 10, marginBottom: 40 }}>
        {[['#f5a300', '#e5174b'], ['#7a2e0e', '#f5a300'], ['#e6399b', '#3b5bdb'], ['#0ea5e9', '#f8fafc']].map(([a, b], i) => (
          <div key={i} style={{ width: 70, height: 140, borderRadius: 18, background: `linear-gradient(160deg, ${a}, ${b})`, transform: `translateY(${i % 2 ? -14 : 0}px)` }} />
        ))}
      </div>
    );
  }
  if (kind === 'stickers') {
    return (
      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, justifyContent: 'center', marginBottom: 40, maxWidth: 300 }}>
        {['हजुर 🙏', 'बबाल! 🔥', 'राम्रो छ 👌', 'खाना खाऊँ? 🍛', 'जय होस् 🎉', 'माफ गर्नुस् 🙇'].map((t) => (
          <span key={t} className="np" style={{ padding: '10px 16px', borderRadius: 22, background: '#f5f5f7', fontSize: 18, fontWeight: 600 }}>{t}</span>
        ))}
      </div>
    );
  }
  return (
    <div style={{ marginBottom: 50, textAlign: 'center' }}>
      <div className="np" style={{ fontSize: 64, fontWeight: 700, letterSpacing: 0 }}>नमस्ते</div>
      <div style={{ fontSize: 34, fontWeight: 700, color: '#86868b', letterSpacing: '-.03em' }}>Hello</div>
    </div>
  );
}
