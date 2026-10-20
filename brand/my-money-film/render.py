"""My Money explainer film: 1920x1080 @30fps, real app screens in a phone, narrated (macOS `say`).

Run: python3 render.py   ->  build/My-Money-explainer.mp4
Inputs: shots/*.png (1080x2400 screen captures), script.py (scenes + narration), build/voice/*.wav.
"""
import json
import math
import os
import re
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from script import SCENES  # noqa: E402
from captions_ne import CAPTIONS  # noqa: E402

sys.path.insert(0, os.path.join(HERE, "..", "launch-film", "nepali-ad"))
import deva  # noqa: E402  (HarfBuzz-shaped Devanagari text images)

W, H, FPS = 1920, 1080, 30
BRAND = os.path.join(HERE, "..")
F_DISPLAY = f"{BRAND}/fonts/Fredoka-JhamgatWordmark.ttf"
AVENIR = "/System/Library/Fonts/Avenir Next.ttc"
SHOTS = os.path.join(HERE, "shots")
BUILD = os.path.join(HERE, "build")
LEAD, TAIL = 0.45, 0.75  # silence before / after each scene's narration

INDIGO = (59, 91, 219)
INDIGO_DEEP = (30, 47, 134)
INK = (17, 24, 39)
INK2 = (91, 100, 117)
BG_TOP = (240, 243, 255)
BG_BOT = (250, 251, 255)
TEAL = (10, 143, 120)
ACCENTS = [(59, 91, 219), (18, 183, 106), (255, 107, 61), (122, 90, 248), (230, 57, 155), (11, 165, 236)]

_fonts = {}


def font(kind, size):
    key = (kind, size)
    if key not in _fonts:
        if kind == "display":
            _fonts[key] = ImageFont.truetype(F_DISPLAY, size)
        else:
            idx = {"bold": 0, "demi": 2, "medium": 5, "regular": 7, "italic": 4}[kind]
            _fonts[key] = ImageFont.truetype(AVENIR, size, index=idx)
    return _fonts[key]


def ease(x):
    x = max(0.0, min(1.0, x))
    return 1 - (1 - x) ** 3


# ---------------------------------------------------------------- timeline

def read_time(ne, en):
    """Comfortable reading time for one bilingual caption."""
    return max(3.0, 1.6 + 0.058 * len(en))


durations = {sid: sum(read_time(*c) for c in CAPTIONS[sid]) for sid in CAPTIONS}
timeline = []  # (scene, start, end, captions_start)
t = 0.0
for sc in SCENES:
    d = durations[sc[0]] + LEAD + TAIL
    if sc[0] == "outro":
        d += 1.5
    timeline.append((sc, t, t + d, t + LEAD))
    t += d
TOTAL = t
NFRAMES = int(TOTAL * FPS)

# ---------------------------------------------------------------- static layers

def background():
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array(BG_TOP), np.array(BG_BOT)
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype(np.uint8))
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((-260, 560, 520, 1340), fill=(59, 91, 219, 18))
    d.ellipse((1480, -300, 2260, 480), fill=(122, 90, 248, 16))
    d.ellipse((1240, 760, 1640, 1160), fill=(18, 183, 106, 12))
    # brand corner
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((54, 54), Image.LANCZOS)
    img.paste(logo, (64, 48), logo)
    d.text((132, 50), "Jhamgat", font=font("display", 34), fill=INK)
    d.rounded_rectangle((300, 56, 470, 96), radius=20, fill=(59, 91, 219, 255))
    d.text((385, 76), "My Money", font=font("bold", 21), fill="white", anchor="mm")
    return img


BG = background()

SCREEN_H = 880
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 13
PHONE_W, PHONE_H = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
PHONE_X = 330
PHONE_Y = (H - PHONE_H) // 2 + 20

_phone_cache = {}


def phone(shot):
    """Phone body with the screen inside, plus its soft shadow (RGBA, padded)."""
    if shot in _phone_cache:
        return _phone_cache[shot]
    pad = 60
    img = Image.new("RGBA", (PHONE_W + 2 * pad, PHONE_H + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 18, pad + PHONE_W, pad + PHONE_H + 18), radius=62, fill=(30, 40, 90, 70))
    sh = sh.filter(ImageFilter.GaussianBlur(26))
    img.alpha_composite(sh)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((pad, pad, pad + PHONE_W, pad + PHONE_H), radius=60, fill=(22, 24, 32, 255))
    scr = Image.open(os.path.join(SHOTS, shot + ".png")).convert("RGB").resize((SCREEN_W, SCREEN_H), Image.LANCZOS)
    mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN_W, SCREEN_H), radius=48, fill=255)
    img.paste(scr, (pad + BEZEL, pad + BEZEL), mask)
    _phone_cache[shot] = (img, pad)
    return _phone_cache[shot]


def wrap(text, f, width):
    words, lines, cur = text.split(), [], ""
    for w in words:
        test = (cur + " " + w).strip()
        if f.getlength(test) <= width:
            cur = test
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


RIGHT_X = 960
RIGHT_W = 860


def text_layer(sc, idx):
    """Kicker, title and bullets for a scene, as separate RGBA pieces with their y positions."""
    sid, kicker, title, bullets, _, _ = sc
    color = ACCENTS[idx % len(ACCENTS)]
    pieces = []
    k = Image.new("RGBA", (RIGHT_W, 50), (0, 0, 0, 0))
    kd = ImageDraw.Draw(k)
    kd.rounded_rectangle((0, 6, 14, 20), radius=4, fill=color)
    kd.text((26, 0), " ".join(kicker), font=font("bold", 22), fill=color)
    pieces.append((k, 180))
    tf = font("display", 76 if len(title) < 22 else 62)
    tl = wrap(title, tf, RIGHT_W)
    th = len(tl) * (tf.size + 10) + 10
    timg = Image.new("RGBA", (RIGHT_W, th), (0, 0, 0, 0))
    td = ImageDraw.Draw(timg)
    for i, line in enumerate(tl):
        td.text((0, i * (tf.size + 10)), line, font=tf, fill=INK)
    pieces.append((timg, 228))
    y = 228 + th + 34
    if sid == "how":
        dg = diagram()
        pieces.append((dg, y))
        y += dg.size[1] + 28
    bf = font("demi", 34 if sid != "how" else 29)
    for b in bullets:
        lines = wrap(b, bf, RIGHT_W - 60)
        bh = len(lines) * (bf.size + 12)
        bi = Image.new("RGBA", (RIGHT_W, bh + 8), (0, 0, 0, 0))
        bd = ImageDraw.Draw(bi)
        bd.ellipse((2, bf.size * 0.38, 22, bf.size * 0.38 + 20), fill=color)
        bd.ellipse((8, bf.size * 0.38 + 6, 16, bf.size * 0.38 + 14), fill="white")
        for i, line in enumerate(lines):
            bd.text((44, i * (bf.size + 12)), line, font=bf, fill=(46, 54, 71))
        pieces.append((bi, y))
        y += bh + (22 if sid != "how" else 14)
    return pieces


def diagram():
    """Accounts -> append-only journal -> balances & reports; group bills link in once."""
    img = Image.new("RGBA", (RIGHT_W, 250), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    boxes = [("Your accounts", "cash · bank · wallet", (59, 91, 219)),
             ("Journal", "signed entries, never edited", (122, 90, 248)),
             ("Balances & reports", "always recalculated", (18, 183, 106))]
    bw, bh, gap = 268, 120, 28
    for i, (t1, t2, c) in enumerate(boxes):
        x = i * (bw + gap)
        d.rounded_rectangle((x, 0, x + bw, bh), radius=22, fill=c + (32,), outline=c + (255,), width=3)
        d.text((x + bw / 2, 42), t1, font=font("bold", 25), fill=INK, anchor="mm")
        d.text((x + bw / 2, 82), t2, font=font("medium", 17), fill=INK2, anchor="mm")
        if i < 2:
            ax = x + bw + 3
            d.line((ax, bh / 2, ax + gap - 12, bh / 2), fill=INK2, width=4)
            d.polygon([(ax + gap - 13, bh / 2 - 8), (ax + gap - 3, bh / 2), (ax + gap - 13, bh / 2 + 8)], fill=INK2)
    x = bw + gap - 20
    bw = bw + 40
    d.rounded_rectangle((x, 160, x + bw, 236), radius=18, fill=(255, 107, 61, 30), outline=(255, 107, 61, 255), width=3)
    d.text((x + bw / 2, 198), "Group bills · linked once", font=font("bold", 21), fill=INK, anchor="mm")
    d.line((x + bw / 2, 160, x + bw / 2, bh + 8), fill=(255, 107, 61), width=4)
    d.polygon([(x + bw / 2 - 9, bh + 18), (x + bw / 2, bh + 4), (x + bw / 2 + 9, bh + 18)], fill=(255, 107, 61))
    return img


def caption_img(ne, en):
    """Nepali line (large) with the English line underneath, on a soft dark card."""
    nimg = deva.text_img(ne, 40, fill=(255, 255, 255))
    if nimg.width > RIGHT_W - 44:
        k = (RIGHT_W - 44) / nimg.width
        nimg = nimg.resize((int(nimg.width * k), int(nimg.height * k)), Image.LANCZOS)
    ef = font("medium", 25)
    elines = wrap(en, ef, RIGHT_W - 44)[:2]
    h = 18 + nimg.height + 6 + len(elines) * 34 + 16
    img = Image.new("RGBA", (RIGHT_W, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, RIGHT_W, h), radius=24, fill=(17, 24, 39, 220))
    img.alpha_composite(nimg.convert("RGBA"), (22, 14))
    for i, line in enumerate(elines):
        d.text((22, 18 + nimg.height + 6 + i * 34), line, font=ef, fill=(203, 213, 245))
    return img


# ---------------------------------------------------------------- per-scene caches

scene_cache = {}


def scene_assets(i):
    if i not in scene_cache:
        sc, start, end, vstart = timeline[i]
        subs, acc = [], 0.0
        for ne, en in CAPTIONS[sc[0]]:
            dur = read_time(ne, en)
            subs.append((vstart + acc, vstart + acc + dur, caption_img(ne, en)))
            acc += dur
        scene_cache[i] = {"text": text_layer(sc, i), "subs": subs}
        for k in list(scene_cache):
            if k < i - 1:
                del scene_cache[k]
    return scene_cache[i]


def paste_alpha(base, layer, xy, alpha):
    if alpha <= 0:
        return
    if alpha < 1:
        layer = layer.copy()
        a = layer.getchannel("A").point(lambda v: int(v * alpha))
        layer.putalpha(a)
    base.alpha_composite(layer, (int(xy[0]), int(xy[1])))


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(timeline) if s[1] <= t + 1e-9)
    sc, start, end, vstart = timeline[i]
    local = t - start
    img = BG.copy().convert("RGBA")
    shots = sc[5]

    if sc[0] == "outro":
        return outro(img, local, end - start)

    # phone: shots spread across the scene, crossfading
    seg = (end - start) / len(shots)
    k = min(len(shots) - 1, int(local / seg))
    float_y = math.sin(t * 1.3) * 5
    enter = ease(local / 0.6) if i == 0 else 1.0
    cur, pad = phone(shots[k])
    x, y = PHONE_X - pad, PHONE_Y - pad + float_y + (1 - enter) * 60
    into = local - k * seg
    prev = shots[k - 1] if k > 0 else (timeline[i - 1][0][5][-1] if i > 0 else None)
    fade = ease(into / 0.45)
    if prev is not None and fade < 1:
        pimg, _ = phone(prev)
        paste_alpha(img, pimg, (x, y), 1.0)
        paste_alpha(img, cur, (x, y - (1 - fade) * 0), fade)
    else:
        paste_alpha(img, cur, (x, y), enter)

    # text: kicker, title, bullets stagger in; scene fades out at the end
    assets = scene_assets(i)
    out = 1 - ease((local - (end - start - 0.35)) / 0.35)
    for j, (piece, py) in enumerate(assets["text"]):
        a = ease((local - 0.12 - j * 0.16) / 0.45) * out
        paste_alpha(img, piece, (RIGHT_X + (1 - a) * 40, py), a)

    # subtitles
    for s0, s1, simg in assets["subs"]:
        if s0 - 0.1 <= t <= s1 + 0.15:
            a = min(ease((t - s0 + 0.1) / 0.25), 1 - ease((t - s1) / 0.2)) if t > s1 else ease((t - s0 + 0.1) / 0.25)
            paste_alpha(img, simg, (RIGHT_X, H - 70 - simg.size[1]), a)

    # progress
    d = ImageDraw.Draw(img)
    steps = len(timeline) - 1
    for s in range(steps):
        cx = RIGHT_X + s * 26
        d.ellipse((cx, 120, cx + 12, 132), fill=INDIGO if s <= i else (205, 212, 235))
    return img.convert("RGB")


def outro(img, local, dur):
    d = ImageDraw.Draw(img)
    a = ease(local / 0.8)
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((200, 200), Image.LANCZOS)
    paste_alpha(img, logo, (W / 2 - 100, 170 + (1 - a) * 30), a)
    for j, (txt, f, c, y) in enumerate([
        ("My Money", font("display", 110), INK, 470),
        ("Know what you have, what you owe, and what's coming back.", font("medium", 40), INK2, 580),
        ("Update Jhamgat on Google Play", font("bold", 40), INDIGO, 760),
        ("Only you can see it  ·  Nepali calendar  ·  Works with your group bills", font("medium", 30), INK2, 830),
    ]):
        aa = ease((local - 0.3 - j * 0.35) / 0.6)
        layer = Image.new("RGBA", (W, f.size + 40), (0, 0, 0, 0))
        ImageDraw.Draw(layer).text((W / 2, 10), txt, font=f, fill=c, anchor="mt")
        paste_alpha(img, layer, (0, y + (1 - aa) * 20), aa)
    ne = deva.text_img("कति छ, कति तिर्नु छ, कति आउँदैछ: सबै थाहा पाउनुहोस्।", 44, fill=INK2)
    na = ease((local - 0.9) / 0.6)
    layer = Image.new("RGBA", (W, ne.height + 10), (0, 0, 0, 0))
    layer.alpha_composite(ne.convert("RGBA"), ((W - ne.width) // 2, 0))
    paste_alpha(img, layer, (0, 660 + (1 - na) * 20), na)
    fade = 1 - ease((local - (dur - 0.8)) / 0.8)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (255, 255, 255, 255)), img, fade)
    return img.convert("RGB")


# ---------------------------------------------------------------- audio

def audio(path):
    """Soothing Nepali folk-style score (music_ne.py), levelled to -17 LUFS. No voice-over."""
    import music_ne
    score = music_ne.score(TOTAL)
    peak = max(np.max(np.abs(score)), 1e-9)
    st = (score / peak * 0.9).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(music_ne.SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-17:TP=-1.5:LRA=11", "-ar", "44100", path],
                   check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    wav = os.path.join(BUILD, "soundtrack.wav")
    audio(wav)
    out = os.path.join(BUILD, "My-Money-explainer.mp4")
    if os.environ.get("AUDIO_ONLY"):
        print("wrote", wav)
        return
    only = os.environ.get("FRAMES")  # e.g. FRAMES=1500 to render a preview still at that frame
    if only:
        frame(int(only)).save(os.path.join(BUILD, f"still_{only}.png"))
        return
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                          "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium", "-crf", "19",
                          "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", "-shortest", "-movflags", "+faststart", out],
                         stdin=subprocess.PIPE)
    for n in range(NFRAMES):
        p.stdin.write(frame(n).tobytes())
        if n % 300 == 0:
            print(f"{n}/{NFRAMES}", flush=True)
    p.stdin.close()
    p.wait()
    print("wrote", out, f"{TOTAL:.1f}s")


if __name__ == "__main__":
    main()
