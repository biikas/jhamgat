"""Jhamgat's first Instagram reel, version 2: slower, Explore first, real Himalaya footage. 49.1 s, 1080x1920 @30fps.

  0.0 -  8.4  Real dawn over Pokhara and the Annapurna range. "Every trip with friends ends with one question."
              The group chat (Asha, Milan, Riya, Nisha: the same people as in the app) fills up. "Kasle kati tiryo?"
  8.4 - 12.5  The drop: real Machhapuchhre glowing gold. Jhamgat. "Friends. Money. Plans."
 12.5 - 37.6  Six chapters, two bars (4.2 s) each, real app screens:
              Explore -> Ask Jhamgat -> plan with friends -> add & split bills -> who owes & settle up -> share moments
 37.6 - 41.8  Real Phewa Lake: "Hisab sapha. Sathi najik."
 41.8 - 49.1  Real Annapurna at sunrise: logo, name, Play button. Song ends on its own chord.

Footage: Pexels (free licence, no attribution needed) - 32791841 Pokhara aerial, 30923404 Machhapuchhre sunset,
35850445 Annapurna sunrise, 19351685 Phewa Lake. Music: "Daydream" (Apple royalty-free jingle, from 9.62 s, no edits).
Text stays inside Instagram's Reels safe area (y 220..1480, x 60..960).

Run: python3 reel2.py            FRAMES=10,300 python3 reel2.py  (stills)
"""
import json
import math
import os
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "explore-campaign"))
import engine as E  # noqa: E402
from engine import W, H, FPS, INK, INK2, ORANGE, CORAL, PINK, BLUE, PURPLE, TEAL, AMBER  # noqa: E402

deva = E.deva
RAW = os.path.join(HERE, "raw")
OLD_RAW = os.path.join(HERE, "..", "launch-film", "nepali-ad", "raw")
BUILD = os.path.join(HERE, "build")
SONG = "/Applications/iMovie.app/Contents/Resources/iLife Sound Effects/Jingles/Daydream.caf"
NAME = "Jhamgat-First-Reel-v2"

BEAT = 0.52245
BAR = 4 * BEAT
M_START = 5.4412                    # a bar line in the piano intro (6 bars before the drums)
REPEAT_FROM, REPEAT_TO = 45.15, 36.79  # at 45.15 s the song plays bars 36.79-45.15 once more (same phrase, bar-aligned)
DROP = 17.98 - M_START              # 12.54: the drums come in
TOTAL = (58.70 - M_START) + (REPEAT_FROM - REPEAT_TO)   # 61.62: the song's own ending


def bar(k):
    return DROP + k * BAR


SAFE_TOP, SAFE_BOTTOM = 220, 1480

# ---- real footage --------------------------------------------------------------------------------------------
# name: (file, source start s, speed, crop centre x (0..1 of the source width), zoom start, zoom end)
CLIPS = {
    "aerial": (os.path.join(RAW, "pokhara_aerial_32791841.mp4"), 2.0, 1.0, 0.47, 1.00, 1.08),
    "fishtail": (os.path.join(RAW, "machapuchare_sunset_30923404.mp4"), 0.0, 0.95, 0.70, 1.00, 1.06),
    "lake": (os.path.join(OLD_RAW, "19351685.mp4"), 3.0, 1.0, 0.42, 1.04, 1.10),
    "annapurna": (os.path.join(RAW, "annapurna_sunrise_35850445.mp4"), 6.0, 1.0, 0.50, 1.00, 1.06),
}


class Footage:
    """Reads one clip as vertical 1080x1920 frames, forward only (the render goes in order)."""

    def __init__(self, key, length):
        path, start, speed, cx, z0, z1 = CLIPS[key]
        self.z0, self.z1, self.n = z0, z1, int(math.ceil(length * FPS)) + 2
        info = json.loads(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                                          "-of", "json", path], capture_output=True, text=True).stdout)["streams"][0]
        sw, sh = info["width"], info["height"]
        # cover 1080x1920 with 12% headroom for the slow push-in
        k = 1920 * 1.12 / sh
        tw, th = int(sw * k) // 2 * 2, int(1920 * 1.12) // 2 * 2
        x0 = int(min(max(0, cx * tw - 1080 * 1.12 / 2), tw - 1080 * 1.12))
        self.w, self.h = int(1080 * 1.12) // 2 * 2, th
        vf = (f"setpts=PTS/{speed},fps={FPS},scale={tw}:{th}:flags=lanczos,crop={self.w}:{self.h}:{x0}:0,"
              f"eq=saturation=1.08:contrast=1.04")
        self.p = subprocess.Popen(["ffmpeg", "-v", "error", "-ss", str(start), "-i", path, "-vf", vf, "-frames:v", str(self.n),
                                   "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
        self.i, self.last = -1, None

    def get(self, local, length):
        want = min(self.n - 1, int(local * FPS))
        while self.i < want:
            buf = self.p.stdout.read(self.w * self.h * 3)
            if len(buf) < self.w * self.h * 3:
                break
            self.last = Image.frombuffer("RGB", (self.w, self.h), buf, "raw", "RGB", 0, 1)
            self.i += 1
        z = self.z0 + (self.z1 - self.z0) * min(1, local / length)
        cw, ch = 1080 * 1.12 / z / 1.12 * 1.12, 1920 * 1.12 / z / 1.12 * 1.12
        cw, ch = self.w / (1.12 * z) * 1.0, self.h / (1.12 * z)
        x0, y0 = (self.w - cw) / 2, (self.h - ch) / 2
        return self.last.resize((W, H), Image.BICUBIC, box=(x0, y0, x0 + cw, y0 + ch)).convert("RGBA")


_foot = {}


def footage(key, local, length):
    if key not in _foot:
        _foot[key] = Footage(key, length)
    return _foot[key].get(local, length)


def shade(img, top=0, bottom=0, color=(10, 6, 20), reach=0.55):
    """Vertical darkening for text: `top`/`bottom` are max alphas at the edges; `reach` = how far down the top one goes."""
    g = np.linspace(0, 1, H)
    a = np.maximum(top * np.clip(1 - g / reach, 0, 1) ** 1.3, bottom * np.clip((g - 0.4) / 0.6, 0, 1) ** 1.2)
    m = Image.fromarray((a[:, None].repeat(W, 1)).astype(np.uint8))
    lay = Image.new("RGBA", (W, H), color + (255,))
    lay.putalpha(m)
    img.alpha_composite(lay)


# ---- text pieces ---------------------------------------------------------------------------------------------
def white_text(text, size, weight="Black", fill=(255, 255, 255), width=W - 160, shadow=0.45):
    f = E.font(weight, size)
    lines = E.wrap(text, f, width)
    lh = int(size * 1.1)
    img = Image.new("RGBA", (W, lh * len(lines) + 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for j, ln in enumerate(lines):
        d.text((W / 2, 14 + j * lh), ln, font=f, fill=fill, anchor="mt")
    if not shadow:
        return img
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh.putalpha(img.getchannel("A").point(lambda v: int(v * shadow)))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(sh.filter(ImageFilter.GaussianBlur(12)))
    out.alpha_composite(img)
    return out


def deva_line(text, size, fill, shadow=True):
    n = deva.text_img(text, size, fill=fill).convert("RGBA")
    lay = Image.new("RGBA", (W, n.height + 30), (0, 0, 0, 0))
    if shadow:
        sh = Image.new("RGBA", n.size, (0, 0, 0, 0))
        sh.putalpha(n.getchannel("A").point(lambda v: int(v * 0.5)))
        lay.alpha_composite(sh.filter(ImageFilter.GaussianBlur(10)), ((W - n.width) // 2, 15))
    lay.alpha_composite(n, ((W - n.width) // 2, 15))
    return lay


def mark_text(size):
    img = Image.new("RGBA", (W, int(size * 1.4)), (0, 0, 0, 0))
    ImageDraw.Draw(img).text((W / 2, img.height / 2), "Jhamgat", font=E.font("mark", size), fill="white", anchor="mm")
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh.putalpha(img.getchannel("A").point(lambda v: int(v * 0.5)))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(sh.filter(ImageFilter.GaussianBlur(16)))
    out.alpha_composite(img)
    return out


def reveal(img, layer, cy, local, start, dur_in=0.7, out_at=None, out_len=0.4, rise=24):
    u = local - start
    if u <= 0:
        return
    a = E.ease(u / dur_in)
    if out_at is not None and local > out_at:
        a *= 1 - E.ease((local - out_at) / out_len)
    if a > 0.01:
        E.paste_center(img, layer, W / 2, cy + (1 - E.ease(u / dur_in)) * rise, a)


LOGO = Image.open(f"{E.BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA")


def logo(size):
    return LOGO.resize((size, size), Image.LANCZOS)


def grain(img, n):
    r = np.random.default_rng(n)
    g = np.kron(r.normal(0, 2.6, (H // 2, W // 2)).astype(np.int16), np.ones((2, 2), np.int16))
    a = np.asarray(img.convert("RGB")).astype(np.int16)
    return Image.fromarray((a + g[..., None]).clip(0, 255).astype(np.uint8))


def zoom(img, z):
    if abs(z - 1) < 0.002:
        return img
    cw, ch = W / z, H / z
    return img.resize((W, H), Image.BICUBIC, box=((W - cw) / 2, (H - ch) / 2, (W + cw) / 2, (H + ch) / 2))


def crossfade(a, b, p):
    p = E.ease(p) if 0 < p < 1 else p
    if p <= 0:
        return a
    if p >= 1:
        return b
    return Image.blend(a.convert("RGBA"), b.convert("RGBA"), p)


# ---- Act 1: dawn over Pokhara, the question -------------------------------------------------------------------
CHAT = [  # the same friends as in the app's Pokhara Trip
    ("Asha", "Hotel ko paisa maile tireko hai", False, (236, 72, 153)),
    ("Milan", "Bus ticket chai maile", False, (47, 107, 255)),
    ("You", "Momo ko hisab chai?", True, None),
    ("Riya", "Pachi garaula ni...", False, (245, 158, 11)),
]
_bub = {}


def bubble(i):
    if i not in _bub:
        who, text, mine, col = CHAT[i]
        f, nf = E.font("SemiBold", 42), E.font("Bold", 27)
        bw = int(f.getlength(text) + 64)
        bh = 88 + (0 if mine else 36)
        img = Image.new("RGBA", (bw + 44, bh + 48), (0, 0, 0, 0))
        sm = Image.new("L", img.size, 0)
        ImageDraw.Draw(sm).rounded_rectangle((22, 30, 22 + bw, 30 + bh), radius=36, fill=110)
        sh = Image.new("RGBA", img.size, (0, 0, 0, 255))
        sh.putalpha(sm.filter(ImageFilter.GaussianBlur(14)))
        img.alpha_composite(sh)
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((22, 22, 22 + bw, 22 + bh), radius=36, fill=(255, 107, 61) if mine else (255, 255, 255))
        y = 22 + 17
        if not mine:
            d.text((54, y), who, font=nf, fill=col)
            y += 37
        d.text((54, y), text, font=f, fill="white" if mine else INK)
        _bub[i] = img
    return _bub[i]


L1 = white_text("Every trip with friends", 76, width=W - 60)
L2 = white_text("ends with one question.", 76, fill=(255, 214, 186), width=W - 60)
L1N = deva_line("साथीहरूसँगको हरेक यात्रा, अन्त्यमा एउटै प्रश्न", 46, (240, 232, 255))
Q = white_text("Kasle kati tiryo?", 104, width=W - 40)
QN = deva_line("कसले कति तिर्यो?", 60, (255, 196, 160))


def act1(t):
    img = footage("aerial", t, DROP)
    # darker as the chat builds, so the bubbles and the question read
    k = E.ease((t - 4.6) / 1.2)
    shade(img, top=int(70 + 110 * k), bottom=int(60 + 120 * k), reach=0.7)
    out1 = 4.6
    reveal(img, L1, 600, t, 0.6, 1.1, out_at=out1, out_len=0.6)
    reveal(img, L2, 700, t, 2.1, 1.1, out_at=out1, out_len=0.6)
    reveal(img, L1N, 805, t, 3.0, 1.0, out_at=out1, out_len=0.6)
    y = 300
    first = bar(-3.5)                     # 5.22 s, then one bubble per 2 beats (about 1 s)
    for i in range(len(CHAT)):
        u = t - (first + i * 2 * BEAT)
        b = bubble(i)
        if u > 0:
            x = W - 90 - b.width if CHAT[i][2] else 60
            a = E.ease(u / 0.6) * (1 - E.ease((t - (DROP - 0.7)) / 0.6))
            E.paste(img, b, (x, y + (1 - E.ease(u / 0.6)) * 30), a)
        y += b.height - 12
    reveal(img, Q, 1080, t, bar(-1.5), 0.9, out_at=DROP - 0.7, out_len=0.6)
    reveal(img, QN, 1200, t, bar(-1.5) + 2 * BEAT, 0.9, out_at=DROP - 0.7, out_len=0.6)
    u = t - (DROP - 0.55)
    if u > 0:  # a breath of dark before the drop
        img.alpha_composite(Image.new("RGBA", (W, H), (4, 2, 10, int(160 * E.ease(u / 0.55)))))
    return img


# ---- Act 2: Machhapuchhre in gold, Jhamgat -----------------------------------------------------------------
WORD = mark_text(156)
TAG = white_text("Friends. Money. Plans.", 66, "ExtraBold")
TAGN = deva_line("साथी, पैसा र प्लान, एउटै एपमा", 50, (255, 226, 200))
ACT2_END = bar(2)


def act2(t):
    u = t - DROP
    img = footage("fishtail", u, ACT2_END - DROP)
    shade(img, top=0, bottom=200)
    if u < 0.6:  # warm bloom on the drop
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 214, 170, int(170 * (1 - E.ease(u / 0.6))))))
    gm = Image.new("L", (560, 560), 0)
    ImageDraw.Draw(gm).ellipse((110, 110, 450, 450), fill=110)
    glow = Image.new("RGBA", gm.size, (255, 200, 150, 255))
    glow.putalpha(gm.filter(ImageFilter.GaussianBlur(60)))
    E.paste_center(img, glow, W / 2, 900, min(1, u * 2))
    E.paste_center(img, logo(230), W / 2, 900, min(1, u * 3), 0.82 + 0.18 * E.back(u / 0.8))
    reveal(img, WORD, 1120, u, 0.35, 0.8, rise=18)
    reveal(img, TAG, 1260, u, BEAT * 3, 0.8)
    reveal(img, TAGN, 1360, u, BEAT * 4.5, 0.8)
    return img


# ---- Act 3: six chapters in the app ------------------------------------------------------------------------
# each chapter = 2 bars; each step = (screen, callout box or None, step start in beats)
CHAPTERS = [  # (English, Nepali, accent, pill, bars, [(screen, callout box or None, step start in beats)])
    ("Find places near you", "नजिकका ठाउँ, एकै ट्यापमा", ORANGE, "Explore", 3,
     [("st_a00_home", (20, 340, 1060, 960), 0), ("st_b02_momo_open", (0, 222, 1080, 790), 6)]),
    ("Not sure where? Just ask.", "कहाँ जाने? झमगटलाई सोध्नुहोस्", PINK, "Ask Jhamgat", 3,
     [("st_c01_typed", (0, 240, 1080, 480), 0), ("st_c03_answer_top", (0, 365, 1000, 585), 5)]),
    ("Plan it with your friends", "साथीहरूसँग एकै ट्यापमा प्लान", PURPLE, "Explore", 3,
     [("st_b05_plan_form", (36, 236, 1044, 1215), 0), ("st_chat_pokhara", (0, 1200, 1080, 1460), 6)]),
    ("Add bills. Split fair.", "खर्च थप्नुहोस्, बराबर बाँड्नुहोस्", TEAL, "Bills", 3,
     [("st_bills", (20, 1120, 1060, 1480), 0), ("st_bill", (0, 700, 1080, 1080), 6)]),
    ("Know who owes. Settle up.", "कसले कति तिर्नुपर्छ, सबै स्पष्ट", CORAL, "Money", 3,
     [("st_money", (36, 340, 1044, 620), 0), ("st_money", (0, 850, 1080, 1160), 6)]),
    ("Share the moments", "यादगार पलहरू साथीहरूसँग", BLUE, "Community", 2,
     [("st_community", (0, 650, 1080, 1110), 0)]),
]
STORY_START = ACT2_END
CH_START = [STORY_START]
for _c in CHAPTERS:
    CH_START.append(CH_START[-1] + _c[4] * BAR)
FINALE = CH_START[-1]                           # 52.25
END_CARD = FINALE + BAR * 2                     # 56.43
BGS = {}


def paper(pill):
    if pill not in BGS:
        BGS[pill] = E.background(pill=pill)
    return BGS[pill]


def chapter(t):
    i = max(j for j in range(len(CHAPTERS)) if CH_START[j] <= t + 1e-9)
    local = t - CH_START[i]
    en, ne, color, pill, bars, steps = CHAPTERS[i]
    CHL = bars * BAR
    img = paper(pill).copy()
    starts = [s[2] * BEAT for s in steps]
    k = max(j for j, s in enumerate(starts) if s <= local + 1e-9)
    shot, box, _ = steps[k]
    sl = local - starts[k]
    send = (starts[k + 1] if k + 1 < len(steps) else CHL) - starts[k]
    enter = 1 - E.ease(local / 1.0)                       # the phone glides in once per chapter
    leave = E.ease((local - (CHL - 0.5)) / 0.5)
    dx = enter * 520 - leave * 520
    cstart = 0.7 if k == 0 else 0.0                         # later cards take over from the previous one directly
    showing = box is not None and sl > cstart
    ph = E.phone(shot, 1180)
    if k > 0 and sl < 0.5:  # screen change inside the phone: gentle dissolve
        ph = Image.blend(E.phone(steps[k - 1][0], 1180), ph, E.ease(sl / 0.5))
    drift = math.sin(t * 0.9) * 4
    pa = 1.0
    if showing:
        pa = 1 - 0.6 * E.ease((sl - cstart) / 0.5) if k == 0 else 0.4
    E.paste_center(img, ph, W / 2 + dx, 1215 + drift, pa * (1 - 0.5 * leave), 1.0 - 0.015 * (local / CHL))
    if showing:
        c = E.callout(shot, box, color, 940)
        u = sl - cstart
        if k > 0 and steps[k - 1][1] is not None and u < 0.45:   # previous card dissolves into this one
            pc = E.callout(steps[k - 1][0], steps[k - 1][1], color, 940)
            E.paste_center(img, pc, W / 2, 1180, 1 - E.ease(u / 0.45))
            E.paste_center(img, c, W / 2, 1180 + (1 - E.ease(u / 0.45)) * 30, E.ease(u / 0.45))
        else:
            fade_in = min(1, u / 0.45) if k == 0 else 1
            E.paste_center(img, c, W / 2 - leave * 300, 1180 + ((1 - E.ease(u / 0.6)) * 50 if k == 0 else 0), fade_in * (1 - leave),
                           0.94 + 0.06 * E.ease(u / 0.6) if k == 0 else 1.0)
    headline(img, en, ne, color, local, CHL)
    if i == 0 and local < 0.7:
        img = slide_up(act2(STORY_START - 0.001), img, local / 0.7)
    return img


def headline(img, en, ne, color, local, dur, y=250):
    """Like the engine's, but calmer: a slow fade-up in, a soft fade out at the very end."""
    h = E.headline(en, ne, color)
    a = E.ease(local / 0.6) * (1 - E.ease((local - (dur - 0.4)) / 0.4))
    E.paste_center(img, h, W / 2, y + 70 + h.height / 2 + (1 - E.ease(local / 0.6)) * 20, a)
    bw = 150 * E.ease(local / 0.6)
    ImageDraw.Draw(img).rounded_rectangle((W / 2 - bw / 2, y + 20, W / 2 + bw / 2, y + 34), radius=7, fill=color)


def slide_up(prev, nxt, p):
    p = E.ease(min(1, max(0, p)))
    if p >= 1:
        return nxt
    base = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    lift = int(240 * p)
    base.alpha_composite(prev.convert("RGBA").crop((0, lift, W, H)), (0, 0))
    base.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(120 * p))))
    y = int(H * (1 - p))
    sm = Image.new("L", (W, 140), 0)
    ImageDraw.Draw(sm).rectangle((0, 70, W, 140), fill=130)
    sh = Image.new("RGBA", (W, 140), (0, 0, 0, 255))
    sh.putalpha(sm.filter(ImageFilter.GaussianBlur(26)))
    base.alpha_composite(sh, (0, y - 100))
    base.alpha_composite(nxt.convert("RGBA").crop((0, 0, W, H - y)), (0, y))
    return base


# ---- Act 4: Phewa Lake, the line; Annapurna, the end card -----------------------------------------------------
FIN = white_text("Hisab sapha.", 122)
FIN2 = white_text("Sathi najik.", 122, fill=(255, 196, 150))
FINN = deva_line("हिसाब सफा, साथी नजिक।", 58, (255, 255, 255))
FINE = white_text("Clear money. Closer friends.", 44, "Bold", fill=(240, 236, 250))


def finale(t):
    u = t - FINALE
    img = footage("lake", u, END_CARD - FINALE + 0.6)
    shade(img, top=215, bottom=60, reach=0.72)
    reveal(img, FIN, 470, u, 0.2, 0.8)
    reveal(img, FIN2, 610, u, BEAT * 2, 0.8)
    reveal(img, FINN, 760, u, BEAT * 3.5, 0.8)
    reveal(img, FINE, 860, u, BEAT * 5, 0.8)
    if u < 0.8:
        img = slide_up(chapter(FINALE - 0.001), img, u / 0.8)
    return img


WORD2 = mark_text(170)
ENDN = deva_line("तपाईंको हरेक यात्राको साथी", 54, (255, 240, 228))
BTN = Image.new("RGBA", (W, 240), (0, 0, 0, 0))
_bd = ImageDraw.Draw(BTN)
_bw = E.font("ExtraBold", 44).getlength("Get it on Google Play") / 2 + 76
_sm = Image.new("L", (W, 240), 0)
ImageDraw.Draw(_sm).rounded_rectangle((W / 2 - _bw, 34, W / 2 + _bw, 160), radius=63, fill=120)
_sh = Image.new("RGBA", (W, 240), (0, 0, 0, 255))
_sh.putalpha(_sm.filter(ImageFilter.GaussianBlur(16)))
BTN.alpha_composite(_sh)
_bd.rounded_rectangle((W / 2 - _bw, 22, W / 2 + _bw, 148), radius=63, fill=ORANGE)
_bd.text((W / 2, 85), "Get it on Google Play", font=E.font("ExtraBold", 44), fill="white", anchor="mm")
SUB = white_text("Free · Explore · Split bills · Plan trips", 34, "Bold", fill=(255, 255, 255))


def end_card(t):
    u = t - END_CARD
    img = footage("annapurna", u, TOTAL - END_CARD)
    shade(img, top=40, bottom=235)
    E.paste_center(img, logo(200), W / 2, 870, min(1, u * 2.5), 0.88 + 0.12 * E.ease(u / 0.7))
    reveal(img, WORD2, 1060, u, 0.3, 0.8, rise=16)
    reveal(img, ENDN, 1200, u, BEAT * 2, 0.8)
    reveal(img, BTN, 1330, u, BEAT * 3.5, 0.8)
    reveal(img, SUB, 1440, u, BEAT * 4.5, 0.8)
    if u < 0.9:
        img = crossfade(finale(END_CARD - 0.001), img, u / 0.9)
    f = (t - (TOTAL - 0.9)) / 0.9
    if f > 0:
        img.alpha_composite(Image.new("RGBA", (W, H), (6, 4, 12, int(255 * min(1, f) ** 2))))
    return img


def frame(n):
    t = n / FPS
    if t < DROP:
        img = act1(t)
    elif t < STORY_START:
        img = act2(t)
    elif t < FINALE:
        img = chapter(t)
    elif t < END_CARD:
        img = finale(t)
    else:
        img = end_card(t)
    if t < 0.4:
        img.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * (1 - E.ease(t / 0.4))))))
    return grain(img, n)


# ---- audio: the song from a bar line in its intro to its own ending, no edits ------------------------------------
def build_audio(path):
    sr = 48000
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", SONG, "-ac", "2", "-ar", str(sr), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    full = np.frombuffer(raw, np.float32).reshape(-1, 2)
    xf = int(0.04 * sr)  # 40 ms equal-power crossfade on the bar line
    A = full[int(M_START * sr):int(REPEAT_FROM * sr) + xf // 2]
    B = full[int(REPEAT_TO * sr) - xf // 2:]
    r = np.linspace(0, 1, xf)[:, None]
    a = np.concatenate([A[:-xf], A[-xf:] * np.cos(r * np.pi / 2) + B[:xf] * np.sin(r * np.pi / 2), B[xf:]]).copy()
    n = int(round(TOTAL * sr))
    a = a[:n] if len(a) >= n else np.pad(a, ((0, n - len(a)), (0, 0)))
    fi = int(0.5 * sr)
    a[:fi] *= (np.linspace(0, 1, fi) ** 2)[:, None]
    tmp = path.replace(".wav", "_raw.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", tmp, "-af", "loudnorm=I=-14:TP=-1.0:LRA=11:print_format=json", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    m = json.loads(r[r.rindex("{"):r.rindex("}") + 1])
    af = ("loudnorm=I=-14:TP=-1.0:LRA=11:linear=true:measured_I={input_i}:measured_TP={input_tp}:measured_LRA={input_lra}:"
          "measured_thresh={input_thresh}:offset={target_offset}").format(**m)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-af", af, "-ar", "48000", path], check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    only = os.environ.get("FRAMES")
    if only:
        # footage readers go forward only: render the requested frames in order, skipping through
        want = sorted(int(f) for f in only.split(","))
        for n in range(want[-1] + 1):
            t = n / FPS
            if n in want:
                frame(n).save(os.path.join(BUILD, f"{NAME}_{n}.png"))
            else:  # advance footage readers cheaply
                for key, (s, e) in {"aerial": (0, DROP), "fishtail": (DROP, STORY_START), "lake": (FINALE, END_CARD), "annapurna": (END_CARD, TOTAL)}.items():
                    if s <= t < e or (key == "fishtail" and abs(t - STORY_START) < 0.6) or (key == "lake" and END_CARD <= t < END_CARD + 0.9):
                        footage(key, t - s, {"aerial": DROP, "fishtail": STORY_START - DROP, "lake": END_CARD - FINALE + 0.6, "annapurna": TOTAL - END_CARD}[key])
        return
    wav = os.path.join(BUILD, f"{NAME}_track.wav")
    build_audio(wav)
    silent = os.path.join(BUILD, f"{NAME}-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    for n in range(int(round(TOTAL * FPS))):
        p.stdin.write(frame(n).tobytes())
    p.stdin.close()
    p.wait()
    out = os.path.join(BUILD, f"{NAME}.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "256k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    print("wrote", out, f"{TOTAL:.2f}s")


if __name__ == "__main__":
    main()
