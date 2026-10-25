import QRCode from 'qrcode';
import Icon, { tones } from '../components/Icon';
import { Counter, Reveal, ScrollProgress, Spotlight, Tilt } from '../components/Fx';
import { Faq, HeroSection, HowStory, MoneyVisual, Nav, NewsPhoto, SplitPlayground } from '../components/Sections';
import { avatarKeys, getContent, getNews, type Block } from '../lib/content';

export const revalidate = 30; // admin edits are live within half a minute

const PLAY = 'https://play.google.com/store/apps/details?id=np.jhamgat.app';

export default async function Home() {
  const c = await getContent();
  const hero = { ...DEFAULT_HERO, ...(c.hero ?? {}) };
  const playUrl = hero.playUrl || PLAY;
  const newsCfg: Block = c.news ?? { enabled: true, title: 'Latest from Jhamgat', count: '3' };
  const news = newsCfg.enabled === false ? [] : await getNews(Number(newsCfg.count) || 3);
  const qrSvg = await QRCode.toString(playUrl, { type: 'svg', margin: 0, color: { dark: '#03110e', light: '#ffffff' } });
  const avatars = avatarKeys();
  const half = Math.ceil(avatars.length / 2);
  const features: Block[] = c.features?.items ?? [];
  const steps: Block[] = c.how?.steps ?? [];
  const faq: Block[] = c.faq?.items ?? [];
  const stats: Block[] = c.stats?.enabled === false ? [] : c.stats?.items ?? [];
  const quotes: Block[] = c.testimonials?.enabled ? c.testimonials.items ?? [] : [];
  const money = c.money ?? {};
  const dl = c.download ?? {};
  const foot = c.footer ?? {};
  const ann = c.announcement;

  return (
    <>
      <ScrollProgress />
      <Spotlight />
      {ann?.enabled && ann.text && (
        <div className="announce">{ann.link ? <a href={ann.link}>{ann.text}</a> : ann.text}</div>
      )}
      <Nav cta={hero.cta} playUrl={playUrl} />
      <main>
        <HeroSection h={{ ...hero, playUrl }} qrSvg={qrSvg} />

        {/* Avatars, two rows drifting in opposite directions */}
        <section aria-label="Nepali avatars" style={{ padding: '20px 0 40px' }}>
          <Reveal><p className="np" style={{ textAlign: 'center', color: 'var(--ink2)', margin: '0 0 18px', fontWeight: 700 }}>६६ नेपाली अवतार · 66 Nepali avatars, from Dhaka topi dai to red panda</p></Reveal>
          <div className="marquee"><div className="track">{[...avatars.slice(0, half), ...avatars.slice(0, half)].map((k, i) => <img key={i} src={`/avatars/${k}.png`} alt="" loading="lazy" />)}</div></div>
          <div className="marquee"><div className="track rev">{[...avatars.slice(half), ...avatars.slice(half)].map((k, i) => <img key={i} src={`/avatars/${k}.png`} alt="" loading="lazy" />)}</div></div>
        </section>

        {features.length > 0 && (
          <section className="section" id="features">
            <div className="wrap">
              <Reveal><span className="eyebrow">Features</span></Reveal>
              <Reveal delay={0.05}><h2 className="h2 display">{c.features?.title}</h2></Reveal>
              <Reveal delay={0.1}><p className="lead">{c.features?.subtitle}</p></Reveal>
              <div className="bento">
                {features.map((f, i) => (
                  <Reveal key={i} delay={0.05 * (i % 4)} className={[0, 3, 6, 7].includes(i) ? 'tile wide' : 'tile'}>
                    <Tilt max={6}>
                      <div className="ticon" style={{ background: `${tones[f.icon] ?? '#8beac4'}22`, boxShadow: `0 0 40px -6px ${tones[f.icon] ?? '#8beac4'}66` }}>
                        <Icon name={f.icon} color={tones[f.icon]} />
                      </div>
                      <h3 className="display">{f.title}</h3>
                      <p>{f.text}</p>
                      <TileArt icon={f.icon} />
                    </Tilt>
                  </Reveal>
                ))}
              </div>
            </div>
          </section>
        )}

        {steps.length > 0 && (
          <section className="section" id="how">
            <div className="wrap">
              <Reveal><span className="eyebrow">How it works</span></Reveal>
              <Reveal delay={0.05}><h2 className="h2 display">{c.how?.title}</h2></Reveal>
              <HowStory steps={steps as { title: string; text: string }[]} qr={qrSvg} />
            </div>
          </section>
        )}

        <section className="section" id="split">
          <div className="wrap">
            <Reveal><span className="eyebrow">Split playground</span></Reveal>
            <Reveal delay={0.05}><h2 className="h2 display">No more “kasle kati tirne?”</h2></Reveal>
            <Reveal delay={0.1}><p className="lead">Drag the bill, tap who was there, and watch Jhamgat do the maths, to the paisa.</p></Reveal>
            <SplitPlayground />
          </div>
        </section>

        <section className="section" id="money">
          <div className="wrap">
            <Reveal>
              <div className="moneyCard">
                <div>
                  <span className="eyebrow" style={{ color: '#bac8ff' }}>My Money · Private</span>
                  <h2 className="h2 display">{money.title}</h2>
                  <p className="lead" style={{ color: 'rgba(255,255,255,.8)' }}>{money.text}</p>
                  <ul className="pts">{(money.points ?? []).map((p: Block, i: number) => <li key={i}>{p.text}</li>)}</ul>
                </div>
                <MoneyVisual />
              </div>
            </Reveal>
          </div>
        </section>

        {stats.length > 0 && (
          <section className="section" style={{ paddingTop: 40 }}>
            <div className="wrap stats">
              {stats.map((s, i) => (
                <Reveal key={i} delay={0.08 * i} className="stat">
                  <div className="v display grad"><Counter to={Number(s.value) || 0} suffix={s.suffix} /></div>
                  <div className="l">{s.label}</div>
                </Reveal>
              ))}
            </div>
          </section>
        )}

        {news.length > 0 && (
          <section className="section" id="news">
            <div className="wrap">
              <Reveal><span className="eyebrow">News</span></Reveal>
              <Reveal delay={0.05}><h2 className="h2 display">{newsCfg.title}</h2></Reveal>
              <div className="news">
                {news.map((p, i) => (
                  <Reveal key={p.id} delay={0.08 * i}>
                    <article className="post">
                      <div className="head">
                        <img src="/brand/app-icon.png" alt="" />
                        <div><b>Jhamgat <span className="tick">✔</span></b><div style={{ fontSize: 12.5, color: '#6b7280' }}>{new Date(p.createdAt).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' })} · Everyone</div></div>
                      </div>
                      {p.body && <div className="body np">{p.body}</div>}
                      {p.image && <NewsPhoto id={p.id} />}
                      <div className="foot"><span>♥ {p.supports}</span><span>💬 {p.comments}</span><span style={{ marginLeft: 'auto', color: '#0a8f78' }}>See it in the app →</span></div>
                    </article>
                  </Reveal>
                ))}
              </div>
            </div>
          </section>
        )}

        {quotes.length > 0 && (
          <section className="section">
            <div className="wrap">
              <Reveal><span className="eyebrow">People love it</span></Reveal>
              <div className="news">
                {quotes.map((q, i) => (
                  <Reveal key={i} delay={0.08 * i} className="panel">
                    <p style={{ fontSize: 19, margin: 0 }}>“{q.quote}”</p>
                    <p style={{ color: 'var(--ink2)', marginBottom: 0 }}><b style={{ color: 'var(--ink)' }}>{q.name}</b> · {q.place}</p>
                  </Reveal>
                ))}
              </div>
            </div>
          </section>
        )}

        {faq.length > 0 && (
          <section className="section" id="faq">
            <div className="wrap" style={{ textAlign: 'center' }}>
              <Reveal><span className="eyebrow">FAQ</span></Reveal>
              <Reveal delay={0.05}><h2 className="h2 display">{c.faq?.title}</h2></Reveal>
              <div style={{ textAlign: 'left' }}><Faq items={faq as { q: string; a: string }[]} /></div>
            </div>
          </section>
        )}

        <section className="section" id="download">
          <div className="wrap">
            <Reveal>
              <div className="download">
                <span className="ring" /><span className="ring" style={{ animationDelay: '2s' }} /><span className="ring" style={{ animationDelay: '4s' }} />
                <img src="/brand/symbol.png" alt="" style={{ width: 84, margin: '0 auto 18px', position: 'relative' }} />
                <h2 className="h2 display" style={{ position: 'relative' }}>{dl.title}</h2>
                <p style={{ position: 'relative' }}>{dl.text}</p>
                <div style={{ position: 'relative', display: 'flex', justifyContent: 'center' }}>
                  <a className="btn primary" href={playUrl} target="_blank" rel="noopener" style={{ background: '#fff', color: '#02130f' }}>{hero.cta}</a>
                </div>
              </div>
            </Reveal>
          </div>
        </section>
      </main>

      <footer className="footer">
        <div className="wrap">
          <div className="cols">
            <div style={{ maxWidth: 340 }}>
              <a href="#top" className="brand display" style={{ marginBottom: 12 }}><img src="/brand/symbol.png" alt="" />Jhamgat</a>
              <p>{foot.tagline}</p>
              <p className="np">साथीसँगको हिसाब, अब झमेला बिना। <span className="flag" aria-label="Nepal" /></p>
            </div>
            <div>
              <h4>App</h4>
              <a href="#features">Features</a><a href="#how">How it works</a><a href="#money">My Money</a><a href={playUrl} target="_blank" rel="noopener">Google Play</a>
            </div>
            <div>
              <h4>Legal</h4>
              {foot.privacyUrl && <a href={foot.privacyUrl}>Privacy policy</a>}
              {foot.termsUrl && <a href={foot.termsUrl}>Terms of use</a>}
              {foot.deleteUrl && <a href={foot.deleteUrl}>Delete your account</a>}
            </div>
            <div>
              <h4>Contact</h4>
              {foot.email && <a href={`mailto:${foot.email}`}>{foot.email}</a>}
              {foot.facebook && <a href={foot.facebook} target="_blank" rel="noopener">Facebook</a>}
              {foot.instagram && <a href={foot.instagram} target="_blank" rel="noopener">Instagram</a>}
              {foot.tiktok && <a href={foot.tiktok} target="_blank" rel="noopener">TikTok</a>}
            </div>
          </div>
          <p style={{ marginTop: 40, fontSize: 14, color: 'var(--ink3)' }}>© {new Date().getFullYear()} Jhamgat. Made in Nepal. Jhamgat never moves money or asks for your bank login.</p>
        </div>
      </footer>
    </>
  );
}

const DEFAULT_HERO = {
  badge: 'Made in Nepal 🇳🇵 · Free',
  title: 'Plan together. Split fairly.',
  highlight: 'Know your money.',
  subtitle: 'Jhamgat is the social money app for friends and family: chat, plan, split every bill and keep your own money private.',
  nepali: 'साथीसँगको हिसाब, अब झमेला बिना।',
  cta: 'Get it on Google Play',
  playUrl: PLAY,
  note: 'Android · Nepali calendar · No bank login, ever',
};

/** A small moving illustration in the corner of some feature cards. */
function TileArt({ icon }: { icon: string }) {
  const box: React.CSSProperties = { position: 'absolute', right: 22, top: 22, opacity: 0.95, pointerEvents: 'none' };
  if (icon === 'chat') {
    return (
      <div className="tileArt" style={{ ...box, display: 'grid', gap: 6, justifyItems: 'end' }} aria-hidden>
        <span style={{ padding: '6px 12px', borderRadius: 14, background: '#d5f6ec', color: '#05584a', fontSize: 13, fontWeight: 700, animation: 'drift 6s ease-in-out infinite alternate' }}>Momo tonight? 🥟</span>
        <span style={{ padding: '6px 12px', borderRadius: 14, background: '#fff', color: '#111', fontSize: 13, fontWeight: 700 }}>I'm in! <span style={{ color: '#7360f2' }}>✓✓</span></span>
      </div>
    );
  }
  if (icon === 'money') {
    return (
      <svg className="tileArt" style={box} width="90" height="90" viewBox="0 0 42 42" aria-hidden>
        <circle cx="21" cy="21" r="15.9" fill="none" stroke="#ff8a3d" strokeWidth="6" strokeDasharray="40 60" />
        <circle cx="21" cy="21" r="15.9" fill="none" stroke="#5c7cfa" strokeWidth="6" strokeDasharray="35 65" strokeDashoffset="-40" />
        <circle cx="21" cy="21" r="15.9" fill="none" stroke="#e6399b" strokeWidth="6" strokeDasharray="25 75" strokeDashoffset="-75" />
      </svg>
    );
  }
  if (icon === 'avatar') {
    return (
      <div className="tileArt" style={{ ...box, display: 'flex' }} aria-hidden>
        {['red-panda', 'momo', 'teej-didi', 'sherpa-dai'].map((k, i) => (
          <img key={k} src={`/avatars/${k}.png`} alt="" style={{ width: 44, height: 44, borderRadius: '50%', marginLeft: i ? -12 : 0, border: '2px solid #061c17' }} />
        ))}
      </div>
    );
  }
  return null;
}
