"""Original, soothing Nepali folk-style score (synthesized in code; no samples, no licences).

Lilting 6/8 (jhyaure-like) in D major pentatonic: a tanpura drone, a breathy bansuri melody with vibrato
and meend (glides), soft madal strokes (dhin / ta), santoor sparkle and a warm low pad, in a gentle hall.
Structure: drone + santoor intro, flute enters, madal joins, a quiet breathing break mid-way, and a slow
ending on a held flute note over the drone.
"""
import numpy as np

SR = 44100
EIGHTH = 60 / (68 * 3)  # dotted-quarter = 68 BPM
BAR = 6 * EIGHTH          # 6/8 bar ~ 1.76 s
rng = np.random.default_rng(23)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def add(buf, sig, t0, gain=1.0, pan=0.0):
    i = int(t0 * SR)
    if i >= buf.shape[1] or i < 0:
        return
    sig = sig[: buf.shape[1] - i]
    buf[0, i:i + len(sig)] += sig * gain * np.sqrt((1 - pan) / 2) * 1.414
    buf[1, i:i + len(sig)] += sig * gain * np.sqrt((1 + pan) / 2) * 1.414


def onepole_fast(x, cutoff):
    """Moving-average low-pass: plenty for colouring noise (breath, slaps, reverb tails)."""
    k = max(1, int(SR / (2 * np.pi * cutoff)))
    return np.convolve(x, np.ones(k) / k, mode="same")


# ---------------------------------------------------------------- instruments

def tanpura(dur, root=50):
    """Drone of Pa-Sa-Sa-Sa (A2 D3 D3 D2) plucked in a slow cycle, rich harmonics with gentle beating."""
    n = int(dur * SR)
    out = np.zeros(n)
    t = np.arange(n) / SR
    cycle = 2 * BAR
    notes = [root + 7 - 12, root, root, root - 12]
    for c0 in np.arange(0, dur, cycle):
        for j, m in enumerate(notes):
            st = c0 + j * cycle / 4
            i = int(st * SR)
            if i >= n:
                continue
            L = min(n - i, int(4.5 * SR))
            tt = t[:L]
            f = hz(m)
            s = np.zeros(L)
            for h in range(1, 12):
                # jawari: upper harmonics bloom slightly after the pluck
                amp = (0.9 ** h) * (1 + 0.8 * (h > 3) * (1 - np.exp(-tt * 3)))
                s += amp * np.sin(2 * np.pi * f * h * (1 + 0.0007 * h) * tt)
            env = np.minimum(1, tt / 0.01) * np.exp(-tt * 0.55)
            out[i:i + L] += s * env * 0.03
    return out


def bansuri(m, dur, glide_from=None, vib=1.0):
    """Bamboo flute: soft attack, breath noise, delayed vibrato, optional meend from the previous note."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = np.full(n, hz(m))
    if glide_from is not None:
        g = min(0.12, dur * 0.35)
        k = np.clip(t / g, 0, 1)
        k = k * k * (3 - 2 * k)
        f = hz(glide_from) * (1 - k) + hz(m) * k
    vib_depth = 0.006 * vib * np.clip((t - 0.25) / 0.4, 0, 1)
    f = f * (1 + vib_depth * np.sin(2 * np.pi * 5.2 * t))
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = onepole_fast(rng.standard_normal(n), 2500) * 0.6
    breath = breath * (0.35 + 0.65 * np.exp(-t * 6))  # chiff at the start, a little air throughout
    env = np.minimum(1, t / 0.07) * np.clip((dur - t) / 0.12, 0, 1)
    return (s * 0.9 + breath * 0.25) * env


def madal_dhin(dur=0.5):
    t = np.arange(int(dur * SR)) / SR
    f = 72 + 55 * np.exp(-t * 22)  # big head, pitch drops as it is pressed
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 7)
    thump = onepole_fast(rng.standard_normal(len(t)), 400) * np.exp(-t * 60) * 0.8
    return body + thump


def madal_ta(dur=0.18, bright=1.0):
    t = np.arange(int(dur * SR)) / SR
    ring = np.sin(2 * np.pi * 410 * t) * np.exp(-t * 32) + 0.5 * np.sin(2 * np.pi * 690 * t) * np.exp(-t * 45)
    slap = rng.standard_normal(len(t))
    slap = (slap - onepole_fast(slap, 1500)) * np.exp(-t * 70)
    return (ring * 0.7 + slap * 0.5 * bright)


def santoor(m, dur=1.4):
    t = np.arange(int(dur * SR)) / SR
    f = hz(m)
    s = sum(a * np.sin(2 * np.pi * f * h * (1 + 0.0015 * h) * t + h) for h, a in ((1, 1), (2, 0.5), (3, 0.3), (4, 0.15)))
    s += 0.5 * np.sin(2 * np.pi * f * 1.003 * t)  # paired strings, slight chorus
    return s * np.minimum(1, t / 0.003) * np.exp(-t * 3.2)


def pad(m_list, dur):
    t = np.arange(int(dur * SR)) / SR
    s = sum(np.sin(2 * np.pi * hz(m) * t) + 0.5 * np.sin(2 * np.pi * hz(m) * 1.004 * t) for m in m_list)
    return s * np.minimum(1, t / 1.5) * np.clip((dur - t) / 1.5, 0, 1)


def hall(x, seconds=3.2, mix=0.35):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    size = 1 << int(np.ceil(np.log2(x.shape[1] + n)))
    for ch in range(2):
        ir = onepole_fast(rng.standard_normal(n), 5000) * np.exp(-t * 2.4)
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = np.fft.irfft(np.fft.rfft(x[ch], size) * np.fft.rfft(ir, size), size)[: x.shape[1]]
        out[ch] = (1 - mix) * x[ch] + mix * wet
    return out


# ---------------------------------------------------------------- composition (eighth-note durations)

D4, E4, Fs4, G4, A4, B4 = 62, 64, 66, 67, 69, 71
D5, E5, Fs5, A5, B5 = 74, 76, 78, 81, 83
REST = None

PHRASES = {
    "A": [(A4, 3), (B4, 1), (A4, 1), (Fs4, 1), (E4, 2), (Fs4, 1), (A4, 3)],
    "B": [(D5, 3), (B4, 1), (A4, 1), (B4, 1), (A4, 5), (REST, 1)],
    "C": [(Fs5, 2), (E5, 1), (D5, 2), (B4, 1), (D5, 2), (B4, 1), (A4, 3)],
    "D": [(B4, 1), (A4, 1), (Fs4, 1), (E4, 1), (Fs4, 2), (D4, 5), (REST, 1)],
    "E": [(A5, 3), (Fs5, 1), (E5, 1), (D5, 1), (E5, 2), (D5, 1), (B4, 3)],
    "F": [(A4, 2), (B4, 1), (D5, 3), (E5, 2), (Fs5, 1), (E5, 3)],
}
# bars of flute per section; "-" = flute rests for a bar (santoor answers)
FORM = ["-", "-", "-", "-",            # intro: drone + santoor
        "A", "B", "A", "D",            # first verse
        "C", "B", "C", "D",
        "-", "-",                       # breath
        "E", "F", "E", "D",
        "A", "B", "C", "D",
        "-", "-",
        "C", "B", "E", "D",
        "F", "B", "A", "D",
        "-", "-",
        "A", "B", "C", "D",
        "E", "F", "E", "D",
        "-", "-",
        "C", "B", "A", "D",
        "E", "F", "C", "D"]

CHORD_OF = {"A": [50, 57, 62], "B": [47, 54, 59], "C": [55, 59, 62], "D": [50, 57, 62], "E": [47, 54, 62], "F": [55, 62, 66], "-": [50, 57, 62]}


def score(total):
    n = int((total + 4) * SR)
    flute = np.zeros((2, n))
    perc = np.zeros((2, n))
    keys = np.zeros((2, n))
    low = np.zeros((2, n))
    bars = int(np.ceil(total / BAR))
    end_t = total - 6.0  # the last bars belong to the ending
    form = []
    i = 0
    while len(form) * 2 < bars:  # each phrase spans two 6/8 bars
        form.append(FORM[i % len(FORM)])
        i += 1
    prev = None
    for k, name in enumerate(form):
        t0 = k * 2 * BAR
        if t0 >= end_t:
            break
        # warm pad under every phrase
        add(low, pad(CHORD_OF[name], 2 * BAR + 1.5), t0, 0.007)
        if name == "-":
            # santoor answers: a gentle broken chord
            for j, m in enumerate([D5, A4, Fs4, A4, D5, E5, Fs5, E5, D5, A4, B4, A4]):
                add(keys, santoor(m), t0 + j * EIGHTH + rng.normal(0, 0.004), 0.05 * (1.0 if j % 3 == 0 else 0.7), pan=0.3)
            prev = None
        else:
            pos = 0
            for m, d in PHRASES[name]:
                if m is not None:
                    add(flute, bansuri(m, d * EIGHTH + 0.04, glide_from=prev if prev and abs(prev - m) <= 4 else None,
                                       vib=1.2 if d >= 3 else 0.6), t0 + pos * EIGHTH, 0.17, pan=-0.12)
                    prev = m
                pos += d
            # santoor sparkles on the off-beats, very soft
            for j in (1, 4, 7, 10):
                add(keys, santoor(CHORD_OF[name][-1] + 12), t0 + j * EIGHTH, 0.022, pan=0.35)
        # madal from the first verse, resting during the breaths and the ending
        if k >= 2 and name != "-":
            for bar in range(2):
                b0 = t0 + bar * BAR
                add(perc, madal_dhin(), b0, 0.26, pan=-0.05)
                add(perc, madal_ta(), b0 + 2 * EIGHTH, 0.09, pan=0.15)
                add(perc, madal_ta(bright=0.6), b0 + 3 * EIGHTH, 0.05, pan=0.15)
                add(perc, madal_dhin(0.3), b0 + 3 * EIGHTH, 0.09, pan=-0.05)
                add(perc, madal_ta(), b0 + 5 * EIGHTH, 0.08, pan=0.15)
                add(perc, madal_ta(0.1, bright=0.3), b0 + 4 * EIGHTH, 0.025, pan=0.2)  # ghost
    # ending: a long, falling flute line over the drone
    e0 = max(0.0, end_t)
    prev = None
    for m, d in [(A4, 3), (Fs4, 2), (E4, 1), (D4, 12)]:
        add(flute, bansuri(m, d * EIGHTH + 0.05, glide_from=prev, vib=1.3), e0, 0.17, pan=-0.12)
        prev = m
        e0 += d * EIGHTH
    drone = tanpura(total + 3)
    add(low, drone, 0, 1.0)
    mix = hall(flute + keys, 3.4, 0.38) + hall(perc, 1.4, 0.18) + hall(low, 2.5, 0.25)
    t = np.arange(n) / SR
    mix *= np.clip(t / 3.0, 0, 1) * np.clip((total + 1.0 - t) / 3.0, 0, 1)
    return mix
