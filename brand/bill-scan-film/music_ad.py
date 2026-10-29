"""Upbeat ad track for the bill scan ad (synthesized here; no samples, no licences).

120 BPM in A minor, Am - F - C - G. Bar 1 is a filtered pluck hook with a riser; the beat drops at 2 s
(four-on-the-floor kick, claps on 2 and 4, 16th hats, side-chained bass, pluck arpeggio, warm pad), a short
break with a riser before the end card, then one big hit and a ring-out under the logo.
"""
import numpy as np

SR = 44100
BPM = 120
BEAT = 60 / BPM
BAR = 4 * BEAT
rng = np.random.default_rng(7)

CHORDS = [  # (bass root, chord tones) as MIDI
    (45, [57, 60, 64, 69]),   # Am
    (41, [53, 57, 60, 65]),   # F
    (48, [55, 60, 64, 67]),   # C
    (43, [55, 59, 62, 67]),   # G
]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def env(n, a, d, sustain=0.0, r=None):
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4)) * (sustain + (1 - sustain) * np.exp(-t / d))
    if r:
        k = int(r * SR)
        if k < n:
            e[-k:] *= np.linspace(1, 0, k)
    return e


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):  # short buffers only
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def kick():
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 45 + 110 * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.16)
    click = rng.standard_normal(n) * np.exp(-t / 0.002) * 0.25
    return np.tanh(1.8 * (body + click)) * 0.95


def clap():
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    noise = noise - lowpass(noise, 900)  # high-pass
    e = np.zeros(n)
    for off in (0, 0.009, 0.018):
        k = int(off * SR)
        e[k:] += np.exp(-(t[: n - k]) / (0.012 if off < 0.018 else 0.09))
    return noise * e * 0.42


def hat(open_=False):
    n = int((0.16 if open_ else 0.045) * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    noise = noise - lowpass(noise, 6500)
    return noise * np.exp(-t / (0.05 if open_ else 0.012)) * 0.16


def saw(f, n, harmonics=10):
    t = np.arange(n) / SR
    s = np.zeros(n)
    for h in range(1, harmonics + 1):
        s += np.sin(2 * np.pi * f * h * t) / h
    return s


def pluck(m, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = hz(m)
    s = np.sign(np.sin(2 * np.pi * f * t)) * 0.35 + np.sin(2 * np.pi * 2 * f * t) * 0.3 + np.sin(2 * np.pi * f * t) * 0.5
    return s * env(n, 0.003, 0.11) * 0.2


def pad(notes, dur):
    n = int(dur * SR)
    s = np.zeros(n)
    for m in notes:
        for det in (-0.08, 0.08):
            s += saw(hz(m + det), n, 6) * 0.05
    return s * env(n, 0.25, 9, 0.8, r=0.3)


def place(buf, sound, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= buf.shape[1]:
        return
    j = min(buf.shape[1], i + len(sound))
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    buf[0, i:j] += sound[: j - i] * gain * l * 1.41
    buf[1, i:j] += sound[: j - i] * gain * r * 1.41


def score(total, drop=2.0, break_at=None, hit_at=None):
    """total seconds; the beat drops at `drop`, stops for a riser at `break_at`, big hit at `hit_at`."""
    n = int((total + 2) * SR)
    drums = np.zeros((2, n))
    bass = np.zeros((2, n))
    music = np.zeros((2, n))
    fx = np.zeros((2, n))
    K, C, HH, OH = kick(), clap(), hat(), hat(True)
    break_at = break_at or total - 4.5
    hit_at = hit_at or break_at + 1.0
    nbeats = int(total / BEAT) + 2
    kick_times = []
    for b in range(nbeats):
        t = b * BEAT
        chord = CHORDS[int(t / BAR) % 4]
        full = drop <= t < break_at
        # pluck arpeggio in 16ths everywhere except the break and the end
        if t < break_at or t >= hit_at:
            for s16 in range(4):
                tt = t + s16 * BEAT / 4
                if tt >= total:
                    break
                note = chord[1][(b * 4 + s16) % 4] + (12 if s16 == 3 else 0)
                g = 0.55 if t < drop else (0.9 if t < break_at else 0.5)
                place(music, pluck(note, 0.22), tt, g, pan=0.35 if s16 % 2 else -0.35)
        if full:
            place(drums, K, t, 1.0)
            kick_times.append(t)
            if b % 2 == 1:
                place(drums, C, t, 0.9)
            for s16 in range(4):
                place(drums, OH if s16 == 2 else HH, t + s16 * BEAT / 4, 0.8 if s16 == 2 else 0.55, pan=0.25)
            # bass: offbeat eighths on the root
            root = chord[0]
            place(bass, np.tanh(2 * saw(hz(root), int(BEAT / 2 * SR), 6)) * env(int(BEAT / 2 * SR), 0.004, 0.15, 0.4) * 0.32,
                  t + BEAT / 2)
            place(bass, np.sin(2 * np.pi * hz(root - 12) * np.arange(int(BEAT * SR)) / SR) * env(int(BEAT * SR), 0.004, 0.2, 0.3) * 0.35, t)
        if b % 4 == 0 and (t < break_at or t >= hit_at) and t < total:
            place(music, pad(chord[1], BAR), t, 0.9 if full else 0.6)
    # riser into the drop and into the hit
    for r_end, length in ((drop, drop), (hit_at, hit_at - break_at)):
        k = int(length * SR)
        tt = np.arange(k) / SR
        noise = rng.standard_normal(k)
        sweep = np.linspace(0, 1, k) ** 2
        hp = noise - lowpass(noise, 300 + 6000 * (1 - sweep.mean()))
        place(fx, hp * sweep * 0.22, r_end - length)
        place(fx, np.sin(2 * np.pi * np.cumsum(200 + 900 * sweep) / SR) * sweep * 0.06, r_end - length)
    # impacts: the drop and the end card
    for t, g in ((drop, 0.9), (hit_at, 1.2)):
        k = int(1.8 * SR)
        tt = np.arange(k) / SR
        boom = np.sin(2 * np.pi * np.cumsum(38 + 80 * np.exp(-tt / 0.06)) / SR) * np.exp(-tt / 0.5)
        place(fx, np.tanh(2 * boom) * 0.8 * g, t)
        place(fx, rng.standard_normal(k) * np.exp(-tt / 0.25) * 0.08 * g, t)
    # side-chain: the bass and music duck under each kick
    duck = np.ones(n)
    k = int(0.22 * SR)
    curve = 1 - 0.6 * np.exp(-np.arange(k) / SR / 0.06)
    for t in kick_times:
        i = int(t * SR)
        j = min(n, i + k)
        duck[i:j] = np.minimum(duck[i:j], curve[: j - i])
    mix = drums + (bass + music * 0.85) * duck + fx
    # little room for the music bus
    d = int(0.09 * SR)
    room = np.zeros_like(mix)
    room[:, d:] = mix[:, :-d] * 0.12
    mix = mix + room
    end = int(total * SR)
    mix = mix[:, :end]
    f = np.ones(end)
    f[-int(0.8 * SR):] = np.linspace(1, 0, int(0.8 * SR))
    return np.tanh(mix * 1.1) * f
