"""Jhamgat's first Instagram reel: "What is Jhamgat?" — about 40.7 s, 1080x1920 @30fps.

Story (one real trip, told through real app screens with sample people):
  Act 1  night over the Himalaya, calm piano. "Every trip with friends ends with one question." Group-chat bubbles,
         then "Kasle kati tiryo?"
  Act 2  on the drop the sun rises behind the mountains and Jhamgat appears.
  Act 3  the Pokhara trip, one bar per beat of the story: make the group, plan it, ask where to eat, plan it in a tap,
         add the bills, split fair, see who owes, settle up, share the sunset, every rupee on record.
  Act 4  "Hisab sapha. Sathi najik." then sunrise end card with the Play button.

Music: "Daydream" from Apple's royalty-free iMovie/GarageBand jingles (licensed for use in your own videos),
114.85 BPM. The video starts on a bar line in the piano intro (9.62 s) so the drums land at 8.36 s, and one repeated
4-bar phrase (36.79 -> 45.15 s) is removed on a bar line, so the song keeps its own ending.

Run:  python3 reel.py            -> build/Jhamgat-First-Reel.mp4 (+ cover)
      FRAMES=30,260,500 python3 reel.py   -> stills only
"""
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
from engine import W, H, FPS, INK, INK2, CREAM, ORANGE, CORAL, PINK, BLUE, PURPLE, TEAL, AMBER  # noqa: E402

deva = E.deva
BUILD = os.path.join(HERE, "build")
SONG = "/Applications/iMovie.app/Contents/Resources/iLife Sound Effects/Jingles/Daydream.caf"

# ---- music map -------------------------------------------------------------------------------------------------
BEAT = 0.52245
BAR = 4 * BEAT                      # 2.0898 s
M_START, CUT_FROM, CUT_TO = 9.6208, 36.79, 45.15
DROP = 17.98 - M_START              # 8.36 s in the video
TOTAL = (58.70 - M_START) - (CUT_TO - CUT_FROM)   # 40.72 s


def bar(k):
    """Video time of bar k counted from the drop (k may be negative)."""
    return DROP + k * BAR


# ---- scenes ----------------------------------------------------------------------------------------------------
# (screens, callout (shot, box) or None, English, Nepali, accent, pill)
STORY = [
    (["st_chats"], ("st_chats", (0, 620, 1080, 1220)), "Make a group for the trip", "यात्राको लागि एउटा ग्रुप", BLUE, "Chats"),
    (["st_chat_pokhara"], ("st_chat_pokhara", (0, 1200, 1080, 1460)), "Plan it together", "साथीहरूसँग सँगै प्लान", PURPLE, "Chats"),
    (["st_c03_answer_top"], ("st_c03_answer_top", (40, 365, 1000, 1065)), "Where to eat? Just ask.", "कहाँ खाने? झमगटलाई सोध्नुहोस्", PINK, "Ask Jhamgat"),
    (["st_b03_place", "st_b05_plan_form"], ("st_b05_plan_form", (36, 236, 1044, 1215)), "Plan it in one tap", "एक ट्यापमा प्लान", ORANGE, "Explore"),
    (["st_bills"], ("st_bills", (20, 1120, 1060, 1480)), "Add every bill", "हरेक खर्च, एकै ठाउँमा", TEAL, "Bills"),
    (["st_bill"], ("st_bill", (0, 700, 1080, 1080)), "Split fair, automatically", "आफैं बराबर बाँडिन्छ", TEAL, "Bills"),
    (["st_money"], ("st_money", (36, 340, 1044, 620)), "See who owes what", "कसले कति तिर्नुपर्छ, स्पष्ट", CORAL, "Money"),
    (["st_money"], ("st_money", (0, 850, 1080, 1160)), "Settle up. No awkward talk.", "हिसाब मिलाउनुहोस्, अप्ठ्यारो बिना", AMBER, "Money"),
    (["st_community"], ("st_community", (0, 650, 1080, 1110)), "Share the moments", "यादगार पलहरू साथीहरूसँग", PINK, "Community"),
    (["st_bill"], ("st_bill", (0, 1310, 1080, 1640)), "Every rupee, on record", "हरेक रुपैयाँको हिसाब सुरक्षित", BLUE, "Bills"),
]
STORY_START = bar(1)                       # 10.45 s
FINALE = STORY_START + len(STORY) * BAR    # 31.35 s
END_CARD = FINALE + 2 * BAR                # 35.53 s

# ---- night / dawn sky with the Himalaya ------------------------------------------------------------------------
RNG = np.random.default_rng(11)


def ridge(seed, base, peaks, noise, n=1400, rough=0.5):
    """A mountain ridge: sharp peaks (x, height, half-width, sharpness) plus fine rocky noise. One y per x."""
    r = np.random.default_rng(seed)
    x = np.arange(n, dtype=float)
    h = np.zeros(n)
    for px, ph, pw, sharp in peaks:
        h = np.maximum(h, ph * np.clip(1 - np.abs(x - px) / pw, 0, 1) ** sharp)
    size = 1025
    y = np.zeros(size)
    step, scale = size - 1, 1.0
    while step > 1:
        half = step // 2
        for i in range(half, size - 1, step):
            y[i] = (y[i - half] + y[i + half]) / 2 + r.uniform(-1, 1) * scale
        scale *= rough
        step = half
    y = (y - y.mean()) / (np.abs(y).max() + 1e-9)
    nz = np.interp(np.linspace(0, size - 1, n), np.arange(size), y)
    return base - h - noise * nz * (0.35 + 0.65 * h / max(1, h.max()))


def mountain_layer(line, top_col, bot_col, snow=None, height=H, light=0.0):
    """RGBA layer under the ridge, shaded top->bottom; sun-side slopes lit; optional snow on the high parts."""
    n = len(line)
    g = np.linspace(0, 1, height)[:, None]
    col = (np.array(top_col, float) * (1 - g) + np.array(bot_col, float) * g)[:, None, :].repeat(n, axis=1)
    yy = np.arange(height)[:, None]
    below = yy - line[None, :]
    mask = below >= 0
    if light:
        sm = np.convolve(np.pad(line, 30, mode="edge"), np.hanning(61) / np.hanning(61).sum(), mode="same")[30:-30]
        slope = np.gradient(sm)
        lit = np.tanh(-slope * 1.4)[None, :] * 0.3 * np.exp(-np.clip(below, 0, None) / 180.0)
        col = col * (1 + light * lit[..., None])
    if snow is not None:
        top = line.min()
        alt = np.clip((snow - (line - top)) / snow, 0, 1)[None, :]
        rw = np.cumsum(np.random.default_rng(5).normal(0, 6, n))
        rw = rw - np.convolve(rw, np.ones(41) / 41, mode="same")
        depth = (20 + 190 * alt ** 1.4) * (1 + 0.012 * rw[None, :]) + 18 * np.sin(np.arange(n) / 7.0)[None, :]
        cap = mask & (below < depth) & (alt > 0.05)
        k = np.where(cap, 0.75 * np.clip(1 - below / np.maximum(depth, 1), 0, 1) ** 0.35, 0)[..., None]
        col = col * (1 - k) + np.array((252, 250, 255.)) * k
    arr = np.zeros((height, n, 4), np.uint8)
    arr[..., :3] = np.clip(col, 0, 255).astype(np.uint8)
    arr[..., 3] = (mask * 255).astype(np.uint8)
    return Image.fromarray(arr).filter(ImageFilter.GaussianBlur(0.7))


# Annapurna range seen from Pokhara, with Machhapuchhre's fishtail near the middle.
# Strips are 1800 wide (frame is the middle 1080, +/-360 for parallax).
SW = 1800
FAR_LINE = ridge(4, 1540, [(330, 250, 300, 1.0), (590, 300, 250, 1.0), (830, 440, 170, 0.95), (895, 405, 130, 1.0),
                            (1130, 290, 250, 1.0), (1380, 330, 280, 1.0), (1620, 250, 260, 1.0)], 40, n=SW, rough=0.66)
MID_LINE = ridge(9, 1690, [(200, 150, 300, 1.1), (560, 180, 300, 1.1), (900, 120, 260, 1.1), (1240, 190, 320, 1.1), (1600, 150, 280, 1.1)], 34, n=SW, rough=0.64)
NEAR_LINE = ridge(21, 1830, [(300, 100, 420, 1.6), (950, 80, 460, 1.6), (1500, 110, 420, 1.6)], 18, n=SW)
LAYERS = {
    "night": [mountain_layer(FAR_LINE, (150, 150, 196), (78, 70, 128), snow=210, light=0.6),
              mountain_layer(MID_LINE, (58, 48, 102), (36, 28, 70), light=0.4),
              mountain_layer(NEAR_LINE, (24, 17, 44), (12, 9, 24))],
    "dawn": [mountain_layer(FAR_LINE, (250, 206, 200), (196, 132, 150), snow=210, light=0.8),
             mountain_layer(MID_LINE, (140, 80, 116), (96, 52, 92), light=0.5),
             mountain_layer(NEAR_LINE, (62, 30, 60), (34, 16, 38))],
}
STARS = [(RNG.uniform(0, W), RNG.uniform(0, 1150) ** 1.0, RNG.uniform(1.0, 3.2), RNG.uniform(0, 6.28), RNG.uniform(0.6, 2.2))
         for _ in range(190)]


def _grad(top, mid, bot):
    g = np.linspace(0, 1, H)[:, None]
    a = np.where(g < 0.55, top * (1 - g / 0.55) + mid * (g / 0.55), mid * (1 - (g - 0.55) / 0.45) + bot * ((g - 0.55) / 0.45))
    return a


SKY_NIGHT = _grad(np.array((10, 8, 30.)), np.array((36, 22, 64.)), np.array((70, 36, 84.)))
SKY_DAWN = _grad(np.array((58, 62, 140.)), np.array((246, 150, 120.)), np.array((255, 206, 160.)))
_sky_cache = {}


def sky(warm):
    q = round(warm * 40) / 40
    if q not in _sky_cache:
        a = SKY_NIGHT * (1 - q) + SKY_DAWN * q
        _sky_cache[q] = Image.fromarray(a[:, None, :].repeat(W, axis=1).astype(np.uint8)).convert("RGBA")
    return _sky_cache[q].copy()


def solid(color, mask):
    lay = Image.new("RGBA", mask.size, color + (255,))
    lay.putalpha(mask)
    return lay


def landscape(t, warm, sun=0.0, drift=0.0, stars=1.0):
    """Sky, stars, sun glow, three ranges with parallax. warm 0 = night, 1 = dawn. sun 0..1 = how risen."""
    img = sky(warm)
    if stars > 0.01:
        d = ImageDraw.Draw(img)
        for x, y, r, ph, sp in STARS:
            a = stars * (0.45 + 0.55 * (0.5 + 0.5 * math.sin(t * sp + ph))) * (1 - warm * 0.9)
            if a > 0.05:
                c = int(255 * a)
                d.ellipse((x - r / 2, y - r / 2, x + r / 2, y + r / 2), fill=(c, c, min(255, c + 20), 255))
    if sun > 0:
        cy, sx = 1560 - 440 * sun, 880
        m = Image.new("L", (W, H), 0)
        md = ImageDraw.Draw(m)
        for rad, al in ((780, 70), (520, 110), (320, 170)):
            md.ellipse((sx - rad, cy - rad, sx + rad, cy + rad), fill=int(al * min(1, sun * 1.6)))
        img.alpha_composite(solid((255, 186, 118), m.filter(ImageFilter.GaussianBlur(110))))
        m = Image.new("L", (W, H), 0)
        ImageDraw.Draw(m).ellipse((sx - 105, cy - 105, sx + 105, cy + 105), fill=int(255 * min(1, sun * 1.4)))
        img.alpha_composite(solid((255, 240, 214), m.filter(ImageFilter.GaussianBlur(10))))
    for j, (night, dawn) in enumerate(zip(LAYERS["night"], LAYERS["dawn"])):
        lay = Image.blend(night, dawn, warm) if 0 < warm < 1 else (dawn if warm >= 1 else night)
        par = (j + 1) * 28
        x = -(lay.width - W) / 2 + max(-300, min(300, drift * par))
        img.alpha_composite(lay, (int(x), 0))
    return img


# ---- shared pieces ---------------------------------------------------------------------------------------------
def white_text(text, size, weight="Black", fill=(255, 255, 255), width=W - 140):
    f = E.font(weight, size)
    lines = E.wrap(text, f, width)
    lh = int(size * 1.1)
    img = Image.new("RGBA", (W, lh * len(lines) + 30), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for j, ln in enumerate(lines):
        d.text((W / 2, 10 + j * lh), ln, font=f, fill=fill, anchor="mt")
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    sh.putalpha(img.getchannel("A").point(lambda v: v // 3))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(sh.filter(ImageFilter.GaussianBlur(10)))
    out.alpha_composite(img)
    return out


def deva_line(text, size, fill, shadow=False):
    n = deva.text_img(text, size, fill=fill, shadow=shadow).convert("RGBA")
    lay = Image.new("RGBA", (W, n.height), (0, 0, 0, 0))
    lay.alpha_composite(n, ((W - n.width) // 2, 0))
    return lay


def reveal(img, layer, cy, local, start, dur_in=0.6, out_at=None, out_len=0.35, rise=26):
    """Soft fade-up with a little rise (calm music: no pops)."""
    u = local - start
    if u <= 0:
        return
    a = E.ease(u / dur_in)
    if out_at is not None and local > out_at:
        a *= 1 - E.ease((local - out_at) / out_len)
    if a <= 0.01:
        return
    E.paste_center(img, layer, W / 2, cy + (1 - E.ease(u / dur_in)) * rise, a)


CHAT = [  # (name, text, mine, colour, x side)
    ("Anish", "Hotel ko paisa kasle tiryo?", False, (47, 107, 255)),
    ("Priya", "Bus ticket maile tireko thiye", False, (236, 72, 153)),
    ("You", "Momo ko hisab pani baki cha", True, None),
    ("Sujan", "Pachi garaula ni...", False, (245, 158, 11)),
]
_bub = {}


def bubble(i):
    if i in _bub:
        return _bub[i]
    who, text, mine, col = CHAT[i]
    f, nf = E.font("SemiBold", 40), E.font("Bold", 26)
    bw = int(f.getlength(text) + 60)
    bh = 84 + (0 if mine else 36)
    img = Image.new("RGBA", (bw + 40, bh + 44), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((20, 28, 20 + bw, 28 + bh), radius=34, fill=(0, 0, 0, 90))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((20, 20, 20 + bw, 20 + bh), radius=34, fill=(255, 107, 61) if mine else (255, 255, 255))
    y = 20 + 16
    if not mine:
        d.text((50, y), who, font=nf, fill=col)
        y += 36
    d.text((50, y), text, font=f, fill="white" if mine else INK)
    _bub[i] = img
    return img


LOGO = Image.open(f"{E.BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA")
_logo = {}


def logo(size):
    if size not in _logo:
        _logo[size] = LOGO.resize((size, size), Image.LANCZOS)
    return _logo[size]


def grain(img, n):
    """Fine film grain, different every frame, so gradients never band."""
    r = np.random.default_rng(n)
    g = r.normal(0, 3.2, (H // 2, W // 2)).astype(np.int16)
    g = np.kron(g, np.ones((2, 2), np.int16))
    a = np.asarray(img.convert("RGB")).astype(np.int16)
    a = (a + g[..., None]).clip(0, 255).astype(np.uint8)
    return Image.fromarray(a)


def zoom(img, z, cx=W / 2, cy=H / 2):
    if abs(z - 1) < 0.002:
        return img
    big = img.resize((int(W * z), int(H * z)), Image.BICUBIC)
    x0, y0 = int(cx * z - cx), int(cy * z - cy)
    return big.crop((x0, y0, x0 + W, y0 + H))


# ---- acts ------------------------------------------------------------------------------------------------------
L1 = white_text("Every trip with friends", 82)
L2 = white_text("ends with one question.", 82, fill=(255, 214, 190))
L1N = deva_line("साथीहरूसँगको हरेक यात्रा, अन्त्यमा एउटै प्रश्न", 44, (226, 214, 246))
Q = white_text("Kasle kati tiryo?", 116)
QN = deva_line("कसले कति तिर्यो?", 58, (255, 190, 150))


def act1(t):
    """0 -> 8.36: night, calm. The question everyone knows."""
    push = 1 + 0.035 * (t / DROP)
    img = landscape(t, warm=0.0, sun=0.0, drift=t / DROP, stars=min(1, t / 1.2))
    # lines 1-2
    reveal(img, L1, 520, t, 0.35, 0.8, out_at=3.9)
    reveal(img, L2, 620, t, bar(-4) + BAR * 0.75, 0.8, out_at=3.9)
    reveal(img, L1N, 740, t, bar(-3) + BEAT * 0.5, 0.8, out_at=3.9)
    # the group chat, a bubble per beat from bar -2
    y = 205
    for i in range(len(CHAT)):
        u = t - (bar(-2) + i * BEAT)
        b = bubble(i)
        if u > 0:
            mine = CHAT[i][2]
            x = W - 70 - b.width if mine else 70
            a = E.ease(u / 0.35) * (1 - E.ease((t - (DROP - 0.5)) / 0.45))
            E.paste(img, b, (x, y + (1 - E.ease(u / 0.4)) * 30), a)
        y += b.height - 14
    reveal(img, Q, 925, t, bar(-1), 0.7, out_at=DROP - 0.45, out_len=0.4)
    reveal(img, QN, 1048, t, bar(-1) + BEAT, 0.7, out_at=DROP - 0.45, out_len=0.4)
    img = zoom(img, push)
    # into the drop: the night dims for a breath
    u = t - (DROP - 0.6)
    if u > 0:
        img.alpha_composite(Image.new("RGBA", (W, H), (6, 4, 16, int(120 * E.ease(u / 0.6)))))
    return img


def mark_text(size):
    img = Image.new("RGBA", (W, int(size * 1.4)), (0, 0, 0, 0))
    ImageDraw.Draw(img).text((W / 2, img.height / 2), "Jhamgat", font=E.font("mark", size), fill="white", anchor="mm")
    sh = Image.new("RGBA", img.size, (40, 14, 50, 0))
    sh.putalpha(img.getchannel("A").point(lambda v: int(v * 0.55)))
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.alpha_composite(sh.filter(ImageFilter.GaussianBlur(16)))
    out.alpha_composite(img)
    return out


WORD = mark_text(150)
TAG = white_text("Friends. Money. Plans.", 66, "ExtraBold")
TAGN = deva_line("साथी, पैसा र प्लान, एउटै एपमा", 48, (84, 30, 74))


def act2(t):
    """8.36 -> 10.45: sunrise behind the Himalaya; Jhamgat."""
    u = t - DROP
    warm = E.ease(u / 1.4)
    img = landscape(t, warm=warm, sun=E.ease(u / 1.8), drift=1 + u / 4, stars=1 - warm)
    # bloom on the drop
    if u < 0.5:
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 220, 190, int(150 * (1 - u / 0.5)))))
    k = 0.8 + 0.2 * E.back(u / 0.7)
    gm = Image.new("L", (520, 520), 0)
    ImageDraw.Draw(gm).ellipse((90, 90, 430, 430), fill=150)
    E.paste_center(img, solid((255, 228, 196), gm.filter(ImageFilter.GaussianBlur(50))), W / 2, 470, min(1, u * 3))
    E.paste_center(img, logo(250), W / 2, 470, min(1, u * 4), k)
    reveal(img, WORD, 700, u, 0.25, 0.6, rise=20)
    reveal(img, TAG, 830, u, BEAT * 2, 0.6)
    reveal(img, TAGN, 925, u, BEAT * 3, 0.6)
    img = zoom(img, 1 + 0.03 * u / BAR)
    return img


BGS = {}


def paper(pill):
    if pill not in BGS:
        BGS[pill] = E.background(pill=pill)
    return BGS[pill]


def story(t):
    i = min(len(STORY) - 1, int((t - STORY_START) / BAR))
    local = t - (STORY_START + i * BAR)
    shots, call, en, ne, color, pill = STORY[i]
    img = paper(pill).copy()
    seg = BAR / len(shots)
    k = min(len(shots) - 1, int(local / seg))
    ph = E.phone(shots[k], 1160)
    # phone glides in from the right, leaves to the left (one continuous move across cuts)
    enter = 1 - E.ease(local / 0.42) if (i > 0 or True) and k == 0 else 0
    leave = E.ease((local - (BAR - 0.22)) / 0.22) if i < len(STORY) - 1 else 0
    dx = enter * 620 - leave * 620
    rot = enter * -5 + leave * 5
    cstart = 0.62
    showing = call and local > cstart
    lay = ph.rotate(rot, resample=Image.BICUBIC, expand=True) if abs(rot) > 0.2 else ph
    drift = math.sin(t * 1.6) * 6
    E.paste_center(img, lay, W / 2 + dx, 1250 + drift, (0.42 if showing else 1) * (1 - leave * 0.5), 1.0 - 0.03 * (local / BAR) if not showing else 0.97)
    if showing:
        c = E.callout(*call, color, 940)
        u = local - cstart
        out = 1 - E.ease((local - (BAR - 0.2)) / 0.2)
        E.paste_center(img, c, W / 2 - leave * 400, 1240 + (1 - E.back(u / 0.4)) * 60, min(1, u * 5) * out, 0.9 + 0.1 * E.back(u / 0.4))
    E.headline_on(img, en, ne, color, local, BAR)
    # first story scene: slides up over the sunrise
    if i == 0 and local < 0.45:
        img = slide_up(act2(STORY_START - 0.001), img, local / 0.45)
    return img


def slide_up(prev, nxt, p):
    """The next frame rises from the bottom with a soft shadow; the previous one lifts a little and dims."""
    p = E.ease(p)
    if p >= 1:
        return nxt
    out = prev.convert("RGBA").copy()
    out = out.crop((0, int(-0.0), W, H))
    lift = int(260 * p)
    base = Image.new("RGBA", (W, H), (0, 0, 0, 255))
    base.alpha_composite(out.crop((0, lift, W, H)), (0, 0))
    base.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(110 * p))))
    y = int(H * (1 - p))
    sh = Image.new("L", (W, 120), 0)
    ImageDraw.Draw(sh).rectangle((0, 60, W, 120), fill=120)
    base.alpha_composite(solid((0, 0, 0), sh.filter(ImageFilter.GaussianBlur(24))), (0, y - 90))
    base.alpha_composite(nxt.convert("RGBA").crop((0, 0, W, H - y)), (0, y))
    return base


PHONES3 = [("st_chat_pokhara", -9, -300), ("st_money", 9, 300), ("st_a00_home", 0, 0)]
FIN = white_text("Hisab sapha.", 112, fill=INK)
FIN2 = white_text("Sathi najik.", 112, fill=ORANGE)
FINN = deva_line("हिसाब सफा, साथी नजिक।", 52, TEAL)
FINE = white_text("Clear money. Closer friends.", 40, "Bold", fill=INK2)


def finale(t):
    """31.35 -> 35.53: three phones rise together; the line."""
    u = t - FINALE
    img = paper(None).copy()
    for j, (s, rot, dx) in enumerate(PHONES3):
        v = u - j * BEAT
        if v <= 0:
            continue
        ph = E.phone(s, 980).rotate(rot, resample=Image.BICUBIC, expand=True)
        y = 1460 + (1 - E.ease(v / 0.7)) * 700 - 20 * (u / (2 * BAR))
        E.paste_center(img, ph, W / 2 + dx * (0.6 + 0.4 * E.ease(v / 0.7)), y, min(1, v * 3))
    # white veil behind the words so they read over the phones
    veil = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    vd = ImageDraw.Draw(veil)
    for k in range(60):
        vd.rectangle((0, k * 12, W, k * 12 + 12), fill=(255, 246, 238, int(255 * max(0, min(1, (900 - k * 12) / 300)))))
    img.alpha_composite(veil)
    reveal(img, FIN, 330, u, 0.1, 0.6)
    reveal(img, FIN2, 460, u, BEAT * 1.5, 0.6)
    reveal(img, FINN, 600, u, BEAT * 3, 0.6)
    reveal(img, FINE, 690, u, BEAT * 4, 0.6)
    img = zoom(img, 1 + 0.025 * u / (2 * BAR))
    return img


BTN = Image.new("RGBA", (W, 230), (0, 0, 0, 0))
_bd = ImageDraw.Draw(BTN)
_bw = E.font("ExtraBold", 42).getlength("Get it on Google Play") / 2 + 74
_bd.rounded_rectangle((W / 2 - _bw, 20, W / 2 + _bw, 142), radius=61, fill=ORANGE)
_bd.text((W / 2, 81), "Get it on Google Play", font=E.font("ExtraBold", 42), fill="white", anchor="mm")
_bd.text((W / 2, 192), "Free · Split bills · Plan trips · Find places", font=E.font("SemiBold", 31), fill="white", anchor="mm")
WORD2 = mark_text(168)
ENDN = deva_line("तपाईंको हरेक यात्राको साथी", 52, (255, 255, 255), shadow=True)


def end_card(t):
    """35.53 -> end: dawn over the Himalaya, logo, name, Play button; fades with the last chord."""
    u = t - END_CARD
    img = landscape(t, warm=1.0, sun=1.0, drift=2.2 + u / 5, stars=0)
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shade).rectangle((0, 0, W, 1200), fill=(40, 20, 60, 70))
    img.alpha_composite(shade.filter(ImageFilter.GaussianBlur(120)))
    E.paste_center(img, logo(230), W / 2, 430, min(1, u * 3 + 0.0001), 0.9 + 0.1 * E.ease(u / 0.6))
    reveal(img, WORD2, 650, u, 0.15, 0.6, rise=16)
    reveal(img, ENDN, 815, u, BEAT * 1.5, 0.6)
    reveal(img, BTN, 985, u, BEAT * 3, 0.6)
    fade = ((t - (TOTAL - 0.9)) / 0.9) ** 2 if t > TOTAL - 0.9 else 0
    if fade > 0:
        img.alpha_composite(Image.new("RGBA", (W, H), (8, 4, 16, int(255 * fade))))
    return img


def frame(n):
    t = n / FPS
    if t < DROP:
        img = act1(t)
    elif t < STORY_START:
        img = act2(t)
    elif t < FINALE:
        img = story(t)
    elif t < END_CARD:
        img = finale(t)
    elif t < END_CARD + 0.5:
        img = slide_up(finale(END_CARD - 0.001), end_card(t), (t - END_CARD) / 0.5)
    else:
        img = end_card(t)
    if t < 0.5:  # open from black
        img = img.convert("RGBA")
        img.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * (1 - E.ease(t / 0.5))))))
    return grain(img, n)


# ---- audio -----------------------------------------------------------------------------------------------------
def build_audio(path):
    sr = 48000
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", SONG, "-ac", "2", "-ar", str(sr), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    a = np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
    s = lambda sec: int(round(sec * sr))  # noqa: E731
    xf = s(0.04)  # 40 ms equal-power crossfade, centred on the bar line
    A = a[s(M_START):s(CUT_FROM) + xf // 2]
    B = a[s(CUT_TO) - xf // 2:]
    ramp = np.linspace(0, 1, xf)[:, None]
    mid = A[-xf:] * np.cos(ramp * np.pi / 2) + B[:xf] * np.sin(ramp * np.pi / 2)
    y = np.concatenate([A[:-xf], mid, B[xf:]])
    n = s(TOTAL)
    y = y[:n] if len(y) >= n else np.pad(y, ((0, n - len(y)), (0, 0)))
    fi = s(0.6)  # we start inside the intro: ease in
    y[:fi] *= np.linspace(0, 1, fi)[:, None] ** 2
    fo = s(0.8)
    y[-fo:] *= np.linspace(1, 0, fo)[:, None]
    tmp = path.replace(".wav", "_raw.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes())
    # Instagram plays around -14 LUFS; keep peaks under -1 dBTP
    # two-pass loudnorm, linear (no pumping): measure, then apply one exact gain
    import json
    r = subprocess.run(["ffmpeg", "-hide_banner", "-i", tmp, "-af", "loudnorm=I=-14:TP=-1.0:LRA=11:print_format=json", "-f", "null", "-"],
                       capture_output=True, text=True).stderr
    m = json.loads(r[r.rindex("{"):r.rindex("}") + 1])
    af = ("loudnorm=I=-14:TP=-1.0:LRA=11:linear=true:measured_I={input_i}:measured_TP={input_tp}:measured_LRA={input_lra}:"
          "measured_thresh={input_thresh}:offset={target_offset}").format(**m)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-af", af, "-ar", "48000", path], check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    name = "Jhamgat-First-Reel"
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame(int(f)).save(os.path.join(BUILD, f"{name}_{f}.png"))
        return
    wav = os.path.join(BUILD, f"{name}_track.wav")
    build_audio(wav)
    silent = os.path.join(BUILD, f"{name}-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    for n in range(int(round(TOTAL * FPS))):
        p.stdin.write(frame(n).tobytes())
    p.stdin.close()
    p.wait()
    out = os.path.join(BUILD, f"{name}.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "256k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    frame(int((DROP + 1.6) * FPS)).save(os.path.join(BUILD, f"{name}-cover.png"))
    print("wrote", out, f"{TOTAL:.2f}s")


if __name__ == "__main__":
    main()
