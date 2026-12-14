# Original score + sound design for the Jhamgat 60 s film. Pure numpy synthesis (no samples, no licences).
# 120 BPM, D minor (Dm - Bb - F - C). Writes build/music.wav (44.1 kHz stereo, 24-bit via ffmpeg).
import numpy as np, os, subprocess, random
SR = 44100; DUR = 60.0; N = int(SR * DUR)
BEAT = 0.5; BAR = 2.0
ROOT = os.path.dirname(os.path.abspath(__file__)); B = ROOT + '/build/'
rng = np.random.default_rng(11)

def mtof(m): return 440.0 * 2 ** ((m - 69) / 12)
def env_adsr(n, a, d, s, r, sus_len):
    a, d, r = int(a * SR), int(d * SR), int(r * SR); sl = max(0, int(sus_len * SR) - a - d)
    e = np.concatenate([np.linspace(0, 1, max(a, 1)), np.linspace(1, s, max(d, 1)), np.full(sl, s), np.linspace(s, 0, max(r, 1))])
    return e[:n] if len(e) >= n else np.pad(e, (0, n - len(e)))
def exp_env(n, tau): return np.exp(-np.arange(n) / (tau * SR))

class Bus:
    def __init__(s): s.L = np.zeros(N + SR * 4); s.R = np.zeros(N + SR * 4)
    def add(s, t, sig, gain=1.0, pan=0.0):
        i = int(t * SR)
        if i < 0: sig = sig[-i:]; i = 0
        n = len(sig); gl = gain * np.cos((pan + 1) * np.pi / 4); gr = gain * np.sin((pan + 1) * np.pi / 4)
        s.L[i:i + n] += sig * gl * 1.414; s.R[i:i + n] += sig * gr * 1.414
    def add_st(s, t, l, r, gain=1.0):
        i = int(t * SR); n = len(l); s.L[i:i + n] += l * gain; s.R[i:i + n] += r * gain

def lowpass(x, fc):
    """One-pole-ish lowpass via FFT brickwall-smooth (fine for offline)."""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / np.sqrt(1 + (f / fc) ** 4); return np.fft.irfft(X, len(x))
def highpass(x, fc):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / np.sqrt(1 + (fc / np.maximum(f, 1)) ** 4); return np.fft.irfft(X, len(x))
def svf_sweep(x, f0, f1, q=0.7):
    """Time-varying state-variable lowpass (for filter sweeps)."""
    y = np.zeros_like(x); low = band = 0.0
    fc = np.geomspace(f0, f1, len(x))
    F = 2 * np.sin(np.pi * np.minimum(fc, SR / 6) / SR); Q = 1 / q
    for i in range(len(x)):
        low += F[i] * band; high = x[i] - low - Q * band; band += F[i] * high; y[i] = low
    return y

# ------------------------------------------------------------------ instruments
def kick(gain=1.0, punch=1.0):
    n = int(0.5 * SR); t = np.arange(n) / SR
    f = 45 + 110 * np.exp(-t * 32) * punch
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * exp_env(n, 0.22)
    click = rng.normal(0, 1, n) * exp_env(n, 0.003) * 0.35
    return np.tanh((body + click) * 1.6) * gain

def clap():
    n = int(0.45 * SR); x = np.zeros(n); nz = rng.normal(0, 1, n)
    for k, d in enumerate([0, 0.011, 0.022, 0.034]):
        i = int(d * SR); x[i:] += nz[: n - i] * exp_env(n - i, 0.012 if k < 3 else 0.14)
    x = highpass(lowpass(x, 6500), 900)
    return x * 0.55

def hat(open_=False, g=1.0):
    n = int((0.35 if open_ else 0.06) * SR); nz = rng.normal(0, 1, n)
    x = highpass(nz, 7500) * exp_env(n, 0.09 if open_ else 0.014)
    return x * 0.22 * g

def madal(high=False):
    """Nepali madal-like hand drum: pitched membrane with a fast pitch drop."""
    n = int(0.4 * SR); t = np.arange(n) / SR
    if high:
        f = 340 + 120 * np.exp(-t * 60); e = exp_env(n, 0.06); slap = highpass(rng.normal(0, 1, n), 2500) * exp_env(n, 0.008) * 0.4
    else:
        f = 105 + 70 * np.exp(-t * 18); e = exp_env(n, 0.18); slap = highpass(rng.normal(0, 1, n), 1500) * exp_env(n, 0.005) * 0.25
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * e + 0.3 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR) * e * 0.5 + slap
    return x * 0.5

def saw(f, n, detune=0.0, ph=0.0):
    t = np.arange(n) / SR; fr = f * (1 + detune)
    return 2 * ((t * fr + ph) % 1.0) - 1

def supersaw(freqs, dur, cutoff=3200, gain=0.12, a=0.005, r=0.18):
    n = int((dur + r) * SR); L = np.zeros(n); R = np.zeros(n)
    for f in freqs:
        for k, dt in enumerate([-0.011, -0.005, 0.0, 0.006, 0.012]):
            s = saw(f, n, dt, rng.random())
            p = (k - 2) / 2.2
            L += s * (1 - p) * 0.5; R += s * (1 + p) * 0.5
    e = env_adsr(n, a, 0.12, 0.55, r, dur)
    L = lowpass(L * e, cutoff); R = lowpass(R * e, cutoff)
    return L * gain / len(freqs), R * gain / len(freqs)

def pluck(f, dur=0.35, gain=0.2, bright=5000):
    n = int((dur + 0.4) * SR)
    s = saw(f, n, 0.0) * 0.6 + saw(f, n, 0.007) * 0.4 + 0.3 * np.sin(2 * np.pi * f * 2 * np.arange(n) / SR)
    e = exp_env(n, 0.22) * np.minimum(1, np.arange(n) / (0.003 * SR))
    return lowpass(s * e, bright) * gain

def bell(f, dur=1.2, gain=0.18):
    n = int(dur * SR); t = np.arange(n) / SR
    x = (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.76 * t) * exp_env(n, 0.15) + 0.25 * np.sin(2 * np.pi * f * 5.4 * t) * exp_env(n, 0.05))
    return x * exp_env(n, dur / 3) * gain

def bass_note(m, dur, gain=0.42):
    f = mtof(m); n = int((dur + 0.05) * SR); t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t) + 0.35 * lowpass(saw(f, n), 900)
    e = env_adsr(n, 0.004, 0.08, 0.8, 0.05, dur)
    return np.tanh(x * e * 1.5) * gain

def noise_riser(dur, f0=300, f1=9000, gain=0.25):
    n = int(dur * SR); nz = rng.normal(0, 1, n)
    x = svf_sweep(nz, f0, f1, 1.4) * np.linspace(0, 1, n) ** 2
    return x * gain

def whoosh(dur=0.45, gain=0.35, up=True):
    n = int(dur * SR); nz = rng.normal(0, 1, n)
    f0, f1 = (500, 6000) if up else (6000, 400)
    x = svf_sweep(nz, f0, f1, 2.0)
    e = np.sin(np.linspace(0, np.pi, n)) ** 1.5
    return x * e * gain

def impact(gain=1.0):
    n = int(2.5 * SR); t = np.arange(n) / SR
    sub = np.sin(2 * np.pi * np.cumsum(30 + 60 * np.exp(-t * 6)) / SR) * exp_env(n, 0.7)
    nz = lowpass(rng.normal(0, 1, n), 2500) * exp_env(n, 0.25) * 0.6
    crash = highpass(rng.normal(0, 1, n), 4000) * exp_env(n, 0.9) * 0.18
    return np.tanh((sub * 1.2 + nz + crash) * 1.3) * gain

def ping(g=0.16):
    a = bell(1568, 0.5, g) ; b = bell(2093, 0.5, g * 0.8)
    out = np.zeros(int(0.7 * SR)); out[:len(a)] += a; d = int(0.07 * SR); out[d:d + len(b)] += b
    return out

def buzz(dur=0.32):
    n = int(dur * SR); t = np.arange(n) / SR
    x = np.sign(np.sin(2 * np.pi * 160 * t)) * (0.5 + 0.5 * np.sin(2 * np.pi * 28 * t))
    return lowpass(x * env_adsr(n, 0.01, 0.02, 1, 0.05, dur), 900) * 0.22

def tick(g=0.25):
    n = int(0.03 * SR); return highpass(rng.normal(0, 1, n), 3000) * exp_env(n, 0.004) * g

def pop(g=0.3):
    n = int(0.12 * SR); t = np.arange(n) / SR
    return np.sin(2 * np.pi * np.cumsum(900 - 500 * t / 0.12) / SR) * exp_env(n, 0.03) * g

# ------------------------------------------------------------------ arrangement
dry, rev, drums, bassb = Bus(), Bus(), Bus(), Bus()
CH = [[62, 65, 69, 74], [58, 62, 65, 70], [60, 65, 69, 72], [60, 64, 67, 72]]   # Dm Bb F C
ROOTS = [38, 34, 41, 36]
def chord_at(t): return int(((t - 6.0) // BAR) % 4)

# --- hook 0-6
dry.add(0.25, buzz(), 0.9); dry.add(0.62, buzz(), 0.9)
pad_n = int(5.4 * SR); tt = np.arange(pad_n) / SR
drone = (np.sin(2 * np.pi * mtof(38) * tt) + 0.5 * lowpass(saw(mtof(50), pad_n) + saw(mtof(53), pad_n, 0.003), 600)) * np.linspace(0, 1, pad_n) ** 1.5
dry.add(0.2, drone * 0.18)
# tense pulse 1.0-5.3 (bass eighths, accelerating hats)
for k in range(int((5.3 - 1.0) / 0.25)):
    t0 = 1.0 + k * 0.25
    bassb.add(t0, bass_note(26 if (k // 8) % 2 == 0 else 27, 0.2, 0.30 * (0.5 + 0.5 * (t0 - 1) / 4.3)))
    drums.add(t0, tick(0.12 + 0.12 * (t0 - 1) / 4.3), pan=0.3 if k % 2 else -0.3)
times = []; t_ = 1.0; gap = 0.5
for i in range(22):
    times.append(t_); t_ += gap; gap = max(0.12, gap * 0.82)
pr = random.Random(5)
for i, tp in enumerate(times):
    if tp < 5.3: rev.add(tp, ping(0.13), pan=pr.uniform(-0.8, 0.8))
dry.add(3.0, noise_riser(2.3, 200, 8000, 0.22))
dry.add(4.1, impact(0.35))           # "Sound familiar?"
dry.add(5.25, whoosh(0.5, 0.4, up=False))
# --- groove sections
def groove(t0, t1, kick_on=True, clap_on=True, hats=1, mad=False, lead=False, stabs=True, bass=True, arp=False, lp=None, energy=1.0):
    t = t0
    while t < t1 - 1e-6:
        b = int(round((t - 6.0) / BEAT)); beat_in_bar = b % 4
        if kick_on: drums.add(t, kick(0.95 * energy))
        if clap_on and beat_in_bar in (1, 3): rev.add(t, clap(), 0.8 * energy)
        if hats >= 1: drums.add(t + BEAT / 2, hat(False, 1.0), pan=0.25)
        if hats >= 2:
            drums.add(t + BEAT / 4, hat(False, 0.5), pan=-0.25); drums.add(t + 3 * BEAT / 4, hat(False, 0.5), pan=-0.25)
        if hats >= 1 and beat_in_bar == 3: drums.add(t + BEAT / 2, hat(True, 0.7), pan=0.2)
        ci = chord_at(t)
        if bass:
            for off in (0.25,):   # offbeat pumping bass + root on the 1
                bassb.add(t + off, bass_note(ROOTS[ci] + 12, 0.2, 0.36))
            if beat_in_bar == 0: bassb.add(t, bass_note(ROOTS[ci], 0.22, 0.4))
        if mad:
            pat = {0: [(0, 0), (0.375, 1)], 1: [(0.25, 1)], 2: [(0, 0), (0.25, 1), (0.375, 1)], 3: [(0.125, 1), (0.25, 0)]}
            for off, hi in pat[beat_in_bar]: drums.add(t + off, madal(bool(hi)), 0.7, pan=-0.35 if hi else 0.15)
        if stabs and beat_in_bar in (0, 2):
            # syncopated stabs: 1, (1-and-a), 3-and
            for off, ln in ([(0.0, 0.18), (0.375, 0.12)] if beat_in_bar == 0 else [(0.25, 0.18)]):
                l, r = supersaw([mtof(m) for m in CH[ci]], ln, cutoff=(lp or 3600), gain=0.33 * energy)
                rev.add_st(t + off, l, r, 0.6); dry.add_st(t + off, l, r, 0.6)
        if arp:
            for k in range(4):
                m = CH[ci][(b * 4 + k) % 4] + 12
                rev.add(t + k * BEAT / 4, pluck(mtof(m), 0.1, 0.07, lp or 3500), pan=0.4 if k % 2 else -0.4)
        t += BEAT
    if lead:
        mel = [(0, 74, .5), (0.5, 72, .25), (0.75, 69, .75), (1.5, 67, .5), (2, 69, .5), (2.5, 72, .5), (3, 74, 1.0),
               (4, 74, .5), (4.5, 72, .25), (4.75, 70, .75), (5.5, 69, .5), (6, 70, .5), (6.5, 74, .5), (7, 77, 1.0),
               (8, 77, .5), (8.5, 76, .25), (8.75, 72, .75), (9.5, 69, .5), (10, 72, .5), (10.5, 76, .5), (11, 77, 1.0),
               (12, 76, .5), (12.5, 72, .5), (13, 67, .5), (13.5, 72, .5), (14, 76, 1.0), (15, 74, 1.0)]
        k0 = int(np.ceil((t0 - 6.0) / 8.0))   # phrase starts every 4 bars (8 s)
        p0 = 6.0 + k0 * 8.0 if 6.0 + k0 * 8.0 >= t0 - 1e-6 else t0
        base = t0 - ((t0 - 6.0) % 8.0)
        for start in np.arange(base, t1, 8.0):
            for bt, m, ln in mel:
                tt = start + bt * BEAT
                if t0 <= tt < t1:
                    rev.add(tt, pluck(mtof(m + (12 if energy > 1.05 else 0)), ln * BEAT, 0.16), 0.9, pan=0.1)

# Drop 1
dry.add(6.0, impact(1.0)); drums.add(6.0, kick(1.1, 1.3))
groove(6.0, 10.0, hats=1, stabs=True)
groove(10.0, 15.0, hats=2, mad=True)
groove(15.0, 25.0, hats=2, mad=True, lead=True)
groove(25.0, 35.0, hats=2, mad=True, lead=True)
groove(35.0, 43.0, hats=2, mad=True, lead=True, energy=1.12)
groove(43.0, 47.0, kick_on=False, clap_on=False, hats=1, stabs=False, arp=True, lp=2200)
groove(47.0, 48.0, kick_on=True, clap_on=True, hats=2, stabs=False, arp=True, lp=4000)
dry.add(47.0, noise_riser(1.0, 400, 9000, 0.2))
groove(48.0, 51.0, hats=2, mad=True, lead=True)
# offline: filtered, sparse
groove(51.0, 54.0, kick_on=True, clap_on=False, hats=0, stabs=True, bass=True, lp=900, energy=0.7)
drums.add(52.4, noise_riser(1.6, 200, 10000, 0.3))
for k in range(16):   # snare roll into the second drop
    rev.add(53.0 + k * 0.0625, clap() * (0.2 + 0.8 * k / 16), 0.5)
# Drop 2 + finale words
dry.add(54.0, impact(0.8)); drums.add(54.0, kick(1.1, 1.3))
groove(54.0, 56.5, hats=2, mad=True, energy=1.15)
# Final hit + logo sting
dry.add(56.5, impact(1.0)); drums.add(56.5, kick(1.2, 1.4))
l, r = supersaw([mtof(m) for m in [50, 62, 65, 69, 74]], 2.2, cutoff=4200, gain=0.5, a=0.004, r=1.2)
rev.add_st(56.5, l, r, 0.9); dry.add_st(56.5, l, r, 0.6)
bassb.add(56.5, bass_note(26, 2.4, 0.5))
for k, m in enumerate([74, 77, 81, 86]):
    rev.add(57.0 + k * 0.125, bell(mtof(m), 2.0, 0.12), pan=-0.4 + k * 0.27)
rev.add(58.0, bell(mtof(86), 2.0, 0.07))

# --- transitions & UI sound design
for tc in [10.0, 15.0, 21.0, 25.0, 32.0, 35.0, 43.0, 48.0, 51.0]:
    dry.add(tc - 0.3, whoosh(0.42, 0.28), pan=0.0)
for tp in [10.55, 10.6, 11.55, 12.25]: dry.add(tp, pop(0.22), pan=0.2)
for tp in [15.35, 22.3, 29.3]: dry.add(tp, tick(0.35))
for k in range(16): dry.add(25.1 + k * 0.05, tick(0.12))
for tp in [25.95, 26.4, 29.7]: drums.add(tp, kick(0.5, 0.5))
for tp in [36.0, 37.5, 39.0, 40.5]: dry.add(tp - 0.2, whoosh(0.25, 0.22))
for tp in [43.45, 44.1, 44.55, 45.2, 45.6]: rev.add(tp, pluck(mtof(81), 0.08, 0.06))

# ------------------------------------------------------------------ mix
def reverb(L, R, decay=2.2, mix=1.0):
    n = int(decay * SR); t = np.arange(n) / SR
    irL = rng.normal(0, 1, n) * np.exp(-t * 6.9 / decay); irR = rng.normal(0, 1, n) * np.exp(-t * 6.9 / decay)
    irL = lowpass(irL, 7000); irR = lowpass(irR, 7000)
    irL[: int(0.015 * SR)] = 0; irR[: int(0.021 * SR)] = 0
    M = len(L) + n
    fl = np.fft.irfft(np.fft.rfft(L, M) * np.fft.rfft(irL, M), M)[: len(L)]
    fr = np.fft.irfft(np.fft.rfft(R, M) * np.fft.rfft(irR, M), M)[: len(R)]
    s = 0.12 / np.sqrt(n / SR); return fl * s * mix, fr * s * mix

# sidechain envelope from kick times on the drum bus (duck bass + chords)
duck = np.ones(len(dry.L))
kick_times = []
t = 6.0
while t < 56.5:
    if not (43.0 <= t < 47.0): kick_times.append(t)
    t += BEAT
dk = 1 - 0.55 * np.exp(-np.arange(int(0.25 * SR)) / (0.06 * SR))
for kt in kick_times:
    i = int(kt * SR); duck[i:i + len(dk)] = np.minimum(duck[i:i + len(dk)], dk)

rl, rr = reverb(rev.L, rev.R, 2.4)
L = drums.L + (bassb.L + dry.L) * duck + (rev.L * 0.75 + rl) * duck
R = drums.R + (bassb.R + dry.R) * duck + (rev.R * 0.75 + rr) * duck
# offline section: lowpass the whole mix 51-54 for the "signal lost" feel
i0, i1 = int(51.0 * SR), int(52.6 * SR); xf = int(0.3 * SR)
for X in (L, R):
    seg = X[i0:i1 + xf].copy(); fl = lowpass(seg, 1200) * 0.9
    w = np.ones(len(seg)); w[-xf:] = np.linspace(1, 0, xf)
    X[i0:i1 + xf] = fl * w + seg * (1 - w)
L = highpass(L[:N], 28); R = highpass(R[:N], 28)
# fade tail
f = int(1.0 * SR); L[-f:] *= np.linspace(1, 0, f) ** 2; R[-f:] *= np.linspace(1, 0, f) ** 2
pk = max(np.abs(L).max(), np.abs(R).max())
L, R = np.tanh(L / pk * 1.6) / np.tanh(1.6), np.tanh(R / pk * 1.6) / np.tanh(1.6)
st = (np.stack([L, R], 1) * 0.89 * 32767).astype(np.int16)
os.makedirs(B, exist_ok=True)
import wave
with wave.open(B + 'music_raw.wav', 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(st.tobytes())
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', B + 'music_raw.wav', '-af', 'loudnorm=I=-14:TP=-1.0:LRA=9', '-ar', '44100', B + 'music.wav'], check=True)
print('ok')
