"""Original soundtrack + sound design for the Jhamgat launch film (all synthesized, no samples).

108 BPM, D major, I-V-vi-IV. Intro: pad + shimmer. Problem: filtered, half-time, tense.
Drop at "Plan together": full groove. Outro: pad + plucks + final chime.
"""
import wave

import numpy as np

from timeline import BAR, BEAT, DURATION, EV, MUSIC_END, S

SR = 44100
N = int(SR * (DURATION + 0.5))
rng = np.random.default_rng(7)
L = np.zeros(N)
R = np.zeros(N)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def add(sig, t0, gain=1.0, pan=0.0):
    i = int(t0 * SR)
    if i >= N:
        return
    sig = sig[: N - i]
    lg = gain * np.sqrt((1 - pan) / 2) * np.sqrt(2)
    rg = gain * np.sqrt((1 + pan) / 2) * np.sqrt(2)
    L[i:i + len(sig)] += sig * lg
    R[i:i + len(sig)] += sig * rg


def tt(d):
    return np.arange(int(d * SR)) / SR


def env_adsr(n, a, d, s, r, sr=SR):
    a, d, r = int(a * sr), int(d * sr), int(r * sr)
    e = np.full(n, s)
    if a:
        e[:a] = np.linspace(0, 1, a)
    if d:
        e[a:a + d] = np.linspace(1, s, min(d, max(0, n - a)))[: len(e[a:a + d])]
    if r and n > r:
        e[-r:] *= np.linspace(1, 0, r)
    return e


def lowpass(x, cutoff):
    """FFT brick-ish lowpass with a soft knee (fine for short sounds)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (f / cutoff) ** 4)
    return np.fft.irfft(X, len(x))


def highpass(x, cutoff):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (cutoff / np.maximum(f, 1)) ** 4)
    return np.fft.irfft(X, len(x))


# ------------------------------------------------------------------ instruments

def pad_note(m, dur, bright=1.0):
    t = tt(dur)
    f = hz(m)
    sig = np.zeros_like(t)
    for k, amp in enumerate([1, 0.5, 0.28, 0.16, 0.09, 0.05][: max(2, int(6 * bright))], start=1):
        for det in (-0.07, 0.0, 0.07):  # chorus
            sig += amp * np.sin(2 * np.pi * f * k * (1 + det / 100 * k) * t + rng.uniform(0, 6.28))
    vib = 1 + 0.002 * np.sin(2 * np.pi * 5 * t)
    return sig * vib * env_adsr(len(t), 0.35, 0.4, 0.8, 0.6) / 6


def pluck(m, dur=0.5):
    t = tt(dur)
    f = hz(m)
    sig = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)
    return sig * np.exp(-t / 0.16) * np.minimum(1, t / 0.004)


def bass(m, dur):
    t = tt(dur)
    f = hz(m)
    sig = np.tanh(1.6 * (np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * 2 * f * t)))
    return sig * np.exp(-t / 0.28) * np.minimum(1, t / 0.006)


def kick():
    t = tt(0.45)
    f = 45 + 95 * np.exp(-t / 0.045)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t / 0.22) + 0.15 * rng.standard_normal(len(t)) * np.exp(-t / 0.004)


def clap():
    t = tt(0.3)
    n = highpass(rng.standard_normal(len(t)), 900)
    e = np.zeros_like(t)
    for d in (0, 0.011, 0.022):
        e += np.where(t >= d, np.exp(-(t - d) / (0.01 if d < 0.02 else 0.12)), 0)
    return n * e * 0.5


def hat(open_=False):
    t = tt(0.25 if open_ else 0.06)
    n = highpass(rng.standard_normal(len(t)), 7000)
    return n * np.exp(-t / (0.09 if open_ else 0.018))


def whoosh(dur=0.55, up=True):
    t = tt(dur)
    n = rng.standard_normal(len(t))
    bright, dark = highpass(n, 2500), lowpass(n, 900)
    p = t / dur
    mix = p if up else 1 - p
    sig = (bright * mix + dark * (1 - mix))
    e = np.sin(np.pi * np.clip(p, 0, 1)) ** 2
    return sig * e * 0.35


def riser(dur):
    t = tt(dur)
    p = t / dur
    n = highpass(rng.standard_normal(len(t)), 1500) * p ** 2 * 0.25
    f = 220 + 900 * p ** 2
    tone = np.sin(2 * np.pi * np.cumsum(f) / SR) * p ** 3 * 0.12
    return n + tone


def impact():
    t = tt(1.6)
    f = 38 + 60 * np.exp(-t / 0.08)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.5)
    splash = highpass(rng.standard_normal(len(t)), 3000) * np.exp(-t / 0.35) * 0.25
    return boom + splash


def bell(m, dur=1.6, amp=1.0):
    t = tt(dur)
    f = hz(m)
    sig = (np.sin(2 * np.pi * f * t) * np.exp(-t / 0.7) + 0.45 * np.sin(2 * np.pi * 2.76 * f * t) * np.exp(-t / 0.35)
           + 0.2 * np.sin(2 * np.pi * 5.4 * f * t) * np.exp(-t / 0.18))
    return sig * np.minimum(1, t / 0.002) * amp


def pop():
    t = tt(0.12)
    f = 480 + 520 * (t / 0.12)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.035) * np.minimum(1, t / 0.002)


def tap():
    t = tt(0.05)
    return (np.sin(2 * np.pi * 1800 * t) * 0.6 + highpass(rng.standard_normal(len(t)), 4000) * 0.4) * np.exp(-t / 0.01)


def chime(start, notes=(74, 78, 81, 86), gap=0.075, amp=0.5):
    for i, m in enumerate(notes):
        add(bell(m, 2.2, amp), start + i * gap, pan=-0.3 + 0.2 * i)


# ------------------------------------------------------------------ music

PROG = [  # D, A, Bm, G (voicings) + bass roots
    ([62, 66, 69, 74], 38),
    ([61, 64, 69, 73], 45),
    ([62, 66, 71, 74], 47),
    ([62, 67, 71, 74], 43),
]
n_bars = int(round(MUSIC_END / BAR))
drop, problem0, outro0 = S["plan"][0], S["problem"][0], S["outro"][0]

for b in range(n_bars):
    t0 = b * BAR
    chord, root = PROG[b % 4]
    in_problem = problem0 <= t0 < drop
    is_outro = t0 >= outro0
    bright = 0.45 if in_problem else 1.0
    pad_gain = 0.55 if t0 >= drop and not is_outro else 0.7
    for m in chord:
        add(pad_note(m, BAR + 0.7, bright), t0, pad_gain * 0.9, pan=(m % 5 - 2) * 0.15)
    if t0 >= drop or is_outro:
        # Plucked arpeggio, 8ths, with a dotted-8th echo.
        pattern = [0, 1, 2, 3, 2, 1, 2, 3]
        for i in range(8):
            m = chord[pattern[i]] + 12
            s = pluck(m)
            g = 0.32 if not is_outro else 0.26
            add(s, t0 + i * BEAT / 2, g, pan=-0.35 if i % 2 else 0.35)
            add(s, t0 + i * BEAT / 2 + 0.75 * BEAT, g * 0.28, pan=0.35 if i % 2 else -0.35)
    if drop <= t0 < outro0:
        for i in range(8):  # bass on 8ths, accent the offbeats
            add(bass(root, BEAT / 2), t0 + i * BEAT / 2, 0.32 if i % 2 else 0.22)
        for beat in range(4):
            add(kick(), t0 + beat * BEAT, 0.72)
            if beat in (1, 3):
                add(clap(), t0 + beat * BEAT, 0.42, pan=0.05)
            add(hat(), t0 + beat * BEAT + BEAT / 2, 0.16, pan=0.3)
            add(hat(), t0 + beat * BEAT + BEAT / 4, 0.06, pan=-0.2)
            add(hat(), t0 + beat * BEAT + 3 * BEAT / 4, 0.06, pan=-0.2)
        if b % 4 == 3:
            add(hat(True), t0 + 3.5 * BEAT, 0.12, pan=0.4)
    elif in_problem:
        add(kick(), t0, 0.55)
        add(kick(), t0 + 2.5 * BEAT, 0.35)
        add(bass(root - 12 + 12, BAR * 0.9), t0, 0.25)

# Sidechain "pump" on the music bus during the groove (before adding sound effects).
tv = np.arange(N) / SR
pump = np.ones(N)
grooving = (tv >= drop) & (tv < outro0)
since = (tv - drop) % BEAT
pump[grooving] = 1 - 0.32 * np.exp(-since[grooving] / 0.11)
L *= pump
R *= pump

# ------------------------------------------------------------------ sound design

add(riser(0.9), 0.0, 0.5)
add(impact(), EV["logo_hit"], 0.7)
chime(EV["logo_hit"] + 0.02, (86, 90, 93), 0.05, 0.25)
add(whoosh(0.5, True), EV["wordmark"] - 0.25, 0.6, pan=-0.2)
chime(EV["tagline"], (81, 86), 0.09, 0.3)
add(whoosh(0.7, False), S["problem"][0] - 0.35, 0.55)
for t in (EV["problem_l1"], EV["problem_l2"]):
    add(whoosh(0.35, True), t - 0.1, 0.35)
for i, t in enumerate(EV["bubbles"]):
    add(pop(), t, 0.55, pan=-0.5 if i % 2 == 0 else 0.5)
add(riser(bars := 1.6), drop - 1.6, 0.8)
add(impact(), drop, 0.55)
add(whoosh(0.6, True), drop - 0.15, 0.5)
for name in ("bill", "pay", "confirm", "paid", "live", "chat", "community"):
    add(whoosh(0.45, True), S[name][0] - 0.25, 0.4, pan=0.6)  # screen slides in from the right
for t in (EV["plan_tap"], EV["bill_tap"], EV["pay_tap"], EV["confirm_tap"]):
    add(tap(), t, 0.55)
for t in (EV["plan_callout"], EV["bill_callout"], EV["paid_callout"], EV["chat_callout"], EV["community_callout"]):
    add(pop(), t, 0.4)
add(whoosh(0.4, True), EV["bill_switch"] - 0.15, 0.35, pan=0.5)
add(whoosh(0.4, True), EV["pay_switch"] - 0.15, 0.35, pan=0.5)
chime(EV["pay_confetti"], (74, 78, 81, 86, 90), 0.06, 0.45)
chime(EV["confirm_pill"], (81, 86), 0.08, 0.35)
add(bell(81, 1.4, 0.45), EV["live_drop"] + 0.05, pan=0.2)
add(bell(88, 1.4, 0.4), EV["live_drop"] + 0.2, pan=0.2)
add(pop(), EV["chat_switch"], 0.35)
for i, t in enumerate(EV["community_plus"]):
    add(pop() * 0.6, t, 0.4, pan=-0.4 + 0.2 * i)
add(whoosh(0.8, False), S["outro"][0] - 0.3, 0.55)
add(impact() * 0.6, EV["outro_logo"], 0.5)
for i, t in enumerate(EV["outro_rows"]):
    add(pop(), t, 0.3, pan=-0.3 + 0.2 * i)
chime(EV["outro_badge"], (74, 78, 81, 86, 90, 93), 0.08, 0.5)

# ------------------------------------------------------------------ master

fade = np.ones(N)
end = int((DURATION + 0.3) * SR)
fade[end:] = 0
fl = int(1.0 * SR)
fade[end - fl:end] = np.linspace(1, 0, fl)
L *= fade
R *= fade
peak = max(np.abs(L).max(), np.abs(R).max())
L, R = L / peak * 1.4, R / peak * 1.4
L, R = np.tanh(L), np.tanh(R)  # soft limiter
peak = max(np.abs(L).max(), np.abs(R).max())
L, R = L / peak * 0.89, R / peak * 0.89  # about -1 dBFS

out = np.empty(2 * N, dtype=np.int16)
out[0::2] = (L * 32767).astype(np.int16)
out[1::2] = (R * 32767).astype(np.int16)
with wave.open("soundtrack.wav", "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(out.tobytes())
print("soundtrack.wav", round(N / SR, 2), "s")
