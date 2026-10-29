export default function NotFound() {
  return (
    <main style={{ minHeight: '100vh', display: 'grid', placeItems: 'center', textAlign: 'center', padding: 24 }}>
      <div>
        <img loading="lazy" decoding="async" src="/avatars/red-panda.webp" alt="" style={{ width: 140, margin: '0 auto 20px', borderRadius: '50%' }} />
        <h1 className="display" style={{ fontSize: 56, margin: 0 }}>Bato bhulnu bhayo?</h1>
        <p style={{ color: 'var(--ink2)' }}>This page doesn't exist. Let's get you home.</p>
        <a className="btn primary" href="/">Go home</a>
      </div>
    </main>
  );
}
