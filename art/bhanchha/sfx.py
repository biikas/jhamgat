import numpy as np, wave, sys
SR = 44100
out = sys.argv[1]
def env(n, a=0.005, d=0.2, shape=4.0):
    t = np.arange(n) / SR
    e = np.minimum(1, t / max(a, 1e-4)) * np.exp(-t / d * shape / 4)
    return e
def tone(f, dur, harm=(1, .5, .25), a=0.005, d=0.3, detune=0.0):
    n = int(SR * dur); t = np.arange(n) / SR
    s = sum(h * np.sin(2 * np.pi * f * (k + 1) * t * (1 + detune * k)) for k, h in enumerate(harm))
    return s * env(n, a, d)
def noise(dur, lp=0.2, a=0.002, d=0.05):
    n = int(SR * dur); x = np.random.randn(n)
    y = np.zeros(n); acc = 0
    for i in range(n): acc += lp * (x[i] - acc); y[i] = acc
    return y * env(n, a, d)
def sweep(f0, f1, dur, d=0.2, harm=(1, .3)):
    n = int(SR * dur); t = np.arange(n) / SR
    f = f0 * (f1 / f0) ** (t / dur); ph = 2 * np.pi * np.cumsum(f) / SR
    return sum(h * np.sin(ph * (k + 1)) for k, h in enumerate(harm)) * env(n, 0.003, d)
def mix(*parts):
    n = max(len(p) + int(o * SR) for o, p in parts); y = np.zeros(n)
    for o, p in parts: i = int(o * SR); y[i:i + len(p)] += p
    return y
def save(name, y, gain=0.8):
    y = y / (np.max(np.abs(y)) + 1e-9) * gain
    fade = min(len(y), 400); y[-fade:] *= np.linspace(1, 0, fade)
    w = wave.open(f'{out}/{name}.wav', 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((y * 32767).astype(np.int16).tobytes()); w.close()
np.random.seed(1)
save('chop', mix((0, noise(0.07, 0.5, 0.001, 0.025)), (0, tone(180, 0.08, (1, .4), 0.001, 0.03))), 0.7)
save('pick', sweep(420, 900, 0.09, 0.06, (1, .2)), 0.55)
save('drop', mix((0, sweep(300, 140, 0.1, 0.06, (1, .3))), (0, noise(0.05, 0.3, 0.001, 0.02) * 0.4)), 0.6)
save('order', mix((0, tone(1318, 0.7, (1, .35, .12), 0.002, 0.45)), (0.12, tone(1760, 0.8, (1, .3, .1), 0.002, 0.5))), 0.5)
save('serve', mix((0, tone(1046, 0.25, (1, .3), 0.002, 0.15)), (0.08, tone(1318, 0.25, (1, .3), 0.002, 0.15)), (0.16, tone(1568, 0.6, (1, .4, .2), 0.002, 0.4)), (0.0, noise(0.25, 0.9, 0.001, 0.08) * 0.15)), 0.6)
save('done', mix((0, tone(880, 0.35, (1, .3), 0.002, 0.2)), (0.1, tone(1175, 0.5, (1, .3), 0.002, 0.3))), 0.5)
save('wrong', mix((0, tone(220, 0.16, (1, .6, .4), 0.003, 0.1)), (0.13, tone(180, 0.22, (1, .6, .4), 0.003, 0.14))), 0.45)
save('alarm', mix(*[(i * 0.16, tone(1400, 0.1, (1, .5), 0.002, 0.08)) for i in range(3)]), 0.45)
save('steam', noise(0.5, 0.6, 0.05, 0.6) * np.linspace(1, 0.3, int(SR * 0.5)), 0.3)
save('tick', tone(1000, 0.08, (1, .2), 0.001, 0.05), 0.5)
save('go', mix((0, tone(784, 0.2, (1, .4), 0.002, 0.15)), (0.12, tone(1046, 0.5, (1, .4, .2), 0.002, 0.35))), 0.6)
save('end', mix((0, sweep(1800, 1200, 0.25, 0.3, (1, .2))), (0.3, sweep(1800, 900, 0.6, 0.5, (1, .2)))), 0.5)
save('pour', noise(0.4, 0.35, 0.03, 0.3), 0.35)
save('miss', mix((0, tone(392, 0.2, (1, .5), 0.003, 0.15)), (0.18, tone(330, 0.2, (1, .5), 0.003, 0.15)), (0.36, tone(262, 0.4, (1, .5), 0.003, 0.3))), 0.45)
