"""Original, soothing ad-style score for the My Money film (synthesized; no samples, no licences).

84 BPM in D: Dmaj9 - A(add9)/C# - Bm7 - Gmaj7. Warm pads, a soft piano arpeggio, round bass, a light
kick and shaker that enter after the intro and fall away for the end card, all through a room reverb.
"""
import numpy as np

SR = 44100
BPM = 84
BEAT = 60 / BPM
BAR = 4 * BEAT
rng = np.random.default_rng(11)

CHORDS = [  # (bass root, pad notes, arpeggio notes) as MIDI numbers
    (38, [57, 61, 64, 66], [69, 73, 76, 78, 81]),   # Dmaj9
    (37, [57, 61, 64, 69], [69, 71, 73, 76, 81]),   # A/C# add9
    (35, [54, 57, 62, 66], [66, 69, 74, 78, 81]),   # Bm7
    (31, [55, 59, 62, 66], [67, 71, 74, 78, 79]),   # Gmaj7
]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def tone(f, dur, harmonics=((1, 1.0), (2, 0.35), (3, 0.12)), detune=0.0):
    t = np.arange(int(dur * SR)) / SR
    s = np.zeros_like(t)
    for h, a in harmonics:
        s += a * np.sin(2 * np.pi * f * h * t)
        if detune:
            s += a * 0.6 * np.sin(2 * np.pi * f * h * (1 + detune) * t + 1.3)
            s += a * 0.6 * np.sin(2 * np.pi * f * h * (1 - detune) * t + 2.1)
    return s


def add(buf, sig, t0, gain=1.0, pan=0.0):
    i = int(t0 * SR)
    if i >= buf.shape[1]:
        return
    sig = sig[: buf.shape[1] - i]
    buf[0, i:i + len(sig)] += sig * gain * np.sqrt((1 - pan) / 2) * 1.414
    buf[1, i:i + len(sig)] += sig * gain * np.sqrt((1 + pan) / 2) * 1.414


def reverb(x, seconds=2.6, mix=0.32):
    """Convolution with a decaying-noise impulse (different per side for width)."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    size = 1 << int(np.ceil(np.log2(x.shape[1] + n)))
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-t * 3.2)
        ir = np.convolve(ir, np.ones(24) / 24, mode="same")  # soften the tail
        ir /= np.sqrt(np.sum(ir ** 2))
        wet = np.fft.irfft(np.fft.rfft(x[ch], size) * np.fft.rfft(ir, size), size)[: x.shape[1]]
        out[ch] = (1 - mix) * x[ch] + mix * wet
    return out


def score(total, drums_from=8.0, drums_until=None):
    n = int((total + 3) * SR)
    pads = np.zeros((2, n))
    keys = np.zeros((2, n))
    low = np.zeros((2, n))
    drums = np.zeros((2, n))
    drums_until = drums_until or total - 8.5
    bars = int(np.ceil(total / BAR)) + 1
    for b in range(bars):
        t0 = b * BAR
        root, pad, arp = CHORDS[b % 4]
        # pad: slow swell, overlapping into the next bar
        for m in pad:
            s = tone(hz(m), BAR + 1.6, harmonics=((1, 1.0), (2, 0.22)), detune=0.0025)
            tt = np.arange(len(s)) / SR
            env = np.minimum(1, tt / 1.1) * np.clip((BAR + 1.6 - tt) / 1.6, 0, 1)
            add(pads, s * env, t0, 0.028, pan=(m % 3 - 1) * 0.35)
        # piano: gentle eighth-note arpeggio, up and down, humanised
        order = [0, 2, 1, 3, 2, 4, 3, 1]
        for k, idx in enumerate(order):
            if b == 0 and k < 2:
                continue
            m = arp[idx]
            dur = 1.6
            s = tone(hz(m), dur, harmonics=((1, 1.0), (2, 0.45), (3, 0.18), (4, 0.08)))
            tt = np.arange(len(s)) / SR
            env = np.minimum(1, tt / 0.006) * np.exp(-tt * 2.6)
            vel = 0.75 + 0.25 * rng.random() - (0.15 if k % 2 else 0)
            add(keys, s * env, t0 + k * BEAT / 2 + rng.normal(0, 0.006), 0.05 * vel, pan=-0.25 + 0.5 * (idx / 4))
        # bass: soft root on 1 and a lighter fifth on 3
        for beat, m, g in ((0, root, 0.11), (2, root + 7, 0.07)):
            s = tone(hz(m), BEAT * 2, harmonics=((1, 1.0), (2, 0.25)))
            tt = np.arange(len(s)) / SR
            env = np.minimum(1, tt / 0.02) * np.exp(-tt * 1.4)
            add(low, s * env, t0 + beat * BEAT, g)
        # drums only in the middle of the film
        if drums_from <= t0 < drums_until:
            for beat in (0, 2):
                kt = np.arange(int(0.32 * SR)) / SR
                f = 50 + 70 * np.exp(-kt * 28)
                kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-kt * 9)
                add(drums, kick, t0 + beat * BEAT, 0.16)
            for k in range(8):
                st = np.arange(int(0.09 * SR)) / SR
                noise = rng.standard_normal(len(st))
                noise = noise - np.convolve(noise, np.ones(6) / 6, mode="same")  # crude high-pass
                add(drums, noise * np.exp(-st * 55), t0 + k * BEAT / 2, 0.018 * (1.3 if k % 2 else 0.8), pan=0.4)
    # final chord rings out
    end = total - 3.2
    for m in [50] + CHORDS[0][1] + [74, 78, 81]:
        s = tone(hz(m), 4.5, detune=0.002)
        tt = np.arange(len(s)) / SR
        add(pads, s * np.minimum(1, tt / 0.03) * np.exp(-tt * 0.9), end, 0.03)
    mix = reverb(pads + keys, 2.8, 0.38) + reverb(low + drums, 1.2, 0.12)
    # gentle fade in / out
    t = np.arange(n) / SR
    mix *= np.clip(t / 2.5, 0, 1) * np.clip((total + 0.8 - t) / 2.5, 0, 1)
    return mix
