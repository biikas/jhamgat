"""Jhamgat Web launch ad, 42 s, 16:9 (1920x1080 @30fps), beat-cut to the ad track (music_ad.py, 120 BPM).

Hook in big kinetic words, the drop reveals "Jhamgat Web", then the three steps (open web.jhamgat.com, scan with
the phone, you're in) and the features in a laptop: chats side by side, GIFs, bill splitting, the dashboard and
My Money. Safety cards, then the end card. Real screen recordings of Jhamgat Web (demo data on a local stack,
captured by capture/record.js) play inside the laptop; the phone screens are drawn here.

Run: python3 render.py -> build/Jhamgat-Web.mp4 (+ -silent.mp4, poster.png). STILL=10.5 renders one frame.
"""
import bisect
import json
import math
import os
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(BRAND, "bill-scan-film"))
import render as R  # noqa: E402  fonts, Devanagari (R.deva), wrap, paste, ease
import music_ad  # noqa: E402

W, H, FPS = 1920, 1080, 30
CLIP = os.path.join(HERE, "clips", "main")
BUILD = os.path.join(HERE, "build")
TEAL, TEAL_DEEP, MINT, CREAM, INK = R.TEAL, R.TEAL_DEEP, R.MINT, R.CREAM, R.INK
ORANGE, BLUE, PURPLE, PINK, GREEN = R.ORANGE, R.BLUE, R.PURPLE, (230, 57, 155), (18, 183, 106)
WHITE = (255, 255, 255)
BEAT = music_ad.BEAT
DROP, BREAK, HIT, TOTAL = 2.0, 36.0, 37.0, 42.0
NFRAMES = int(TOTAL * FPS)

# (start, end, kind, English, Nepali, accent, recording segment (in, out) in seconds of the capture)
SCENES = [
    (0.0, 2.0, "hook", "", "", MINT, None),
    (2.0, 5.0, "reveal", "", "", MINT, None),
    (5.0, 8.5, "step1", "Open web.jhamgat.com", "web.jhamgat.com खोल्नुहोस्", BLUE, (0.6, 4.6)),
    (8.5, 12.0, "step2", "Scan with your phone", "फोनले QR स्क्यान गर्नुहोस्", PINK, (4.6, 4.7)),
    (12.0, 15.0, "step3", "You're in!", "बस, भयो! सबै कुरा ठूलो स्क्रिनमा", GREEN, (12.6, 19.6)),
    (15.0, 19.5, "feat", "Chat on the big screen", "ठूलो स्क्रिनमा च्याट, किबोर्डमै टाइप", BLUE, (21.2, 31.4)),
    (19.5, 22.5, "feat", "GIFs that move", "GIF, स्टिकर र इमोजी", PINK, (32.0, 38.9)),
    (22.5, 25.5, "feat", "Split bills, settle up", "बिल बाँड्नुहोस्, हिसाब मिलाउनुहोस्", ORANGE, (39.4, 42.2)),
    (25.5, 28.5, "feat", "Everything at a glance", "सबै हिसाब एकै नजरमा", TEAL, (42.6, 45.3)),
    (28.5, 31.0, "feat", "My Money, privately", "आफ्नो पैसा, आफ्नै लागि", PURPLE, (45.8, 48.4)),
    (31.0, 36.0, "safe", "Safe by design", "सुरक्षित, हरेक पटक", TEAL, (48.8, 51.3)),
    (36.0, 37.0, "break", "", "", MINT, None),
    (37.0, 42.0, "outro", "", "", MINT, None),
]

# ------------------------------------------------------------------ helpers


def ease(x):
    return R.ease(x)


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def back(x, s=1.9):
    x = clamp(x) - 1
    return 1 + x * x * ((s + 1) * x + s)


def scaled(layer, k):
    if abs(k - 1) < 0.004:
        return layer
    return layer.resize((max(1, int(layer.width * k)), max(1, int(layer.height * k))), Image.BICUBIC)


def paste_center(base, layer, cx, cy, alpha=1.0, k=1.0):
    lay = scaled(layer, k)
    R.paste(base, lay, (cx - lay.width / 2, cy - lay.height / 2), alpha)


def rounded(size, r, fill):
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), r, fill=fill)
    return im


def shadow(size, r, blur=40, alpha=110, pad=80):
    im = Image.new("RGBA", (size[0] + 2 * pad, size[1] + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((pad, pad + 20, pad + size[0], pad + size[1] + 20), r, fill=(0, 20, 18, alpha))
    return im.filter(ImageFilter.GaussianBlur(blur))


def mask_round(img, r):
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, img.width - 1, img.height - 1), r, fill=255)
    out = img.convert("RGBA")
    out.putalpha(m)
    return out


_text = {}


def text(s, size, fill=WHITE, kind="display"):
    key = (s, size, fill, kind)
    if key not in _text:
        f = R.font(kind, size)
        w = int(f.getlength(s)) + 8
        im = Image.new("RGBA", (w, int(size * 1.35)), (0, 0, 0, 0))
        ImageDraw.Draw(im).text((4, 0), s, font=f, fill=fill)
        _text[key] = im.crop(im.getbbox() or (0, 0, 1, 1))
    return _text[key]


def ne(s, size, fill=WHITE):
    return R.deva.text_img(s, size, fill=fill).convert("RGBA") if s else None


def pill(label, size, bg, fg, padx=34, pady=18, kind="bold"):
    t = text(label, size, fg, kind)
    im = rounded((t.width + 2 * padx, t.height + 2 * pady), (t.height + 2 * pady) // 2, bg)
    im.alpha_composite(t, (padx, pady))
    return im


# ------------------------------------------------------------------ background


def _bg_base():
    y, x = np.mgrid[0:H, 0:W]
    t = (x / W * 0.55 + y / H * 0.45)
    a, b = np.array(TEAL_DEEP, float), np.array((6, 82, 74), float)
    rgb = a[None, None, :] * (1 - t[..., None]) + b[None, None, :] * t[..., None]
    img = Image.fromarray(rgb.astype(np.uint8), "RGB").convert("RGBA")
    d = ImageDraw.Draw(img)
    for gx in range(0, W, 80):  # faint dot grid
        for gy in range(0, H, 80):
            d.ellipse((gx - 1.5, gy - 1.5, gx + 1.5, gy + 1.5), fill=(255, 255, 255, 18))
    return img


BG = _bg_base()
_blob = {}


def blob(color, r):
    key = (color, r)
    if key not in _blob:
        im = Image.new("RGBA", (r * 2, r * 2), (0, 0, 0, 0))
        ImageDraw.Draw(im).ellipse((0, 0, r * 2, r * 2), fill=color + (90,))
        _blob[key] = im.filter(ImageFilter.GaussianBlur(r // 3))
    return _blob[key]


def background(t, accent):
    img = BG.copy()
    for k, (c, r, sx, sy, ph) in enumerate(((accent, 360, 0.23, 0.17, 0), (MINT, 300, 0.17, 0.29, 2), (BLUE, 260, 0.31, 0.13, 4))):
        cx = W * (0.5 + 0.42 * math.sin(t * sx + ph))
        cy = H * (0.5 + 0.38 * math.cos(t * sy + ph * 1.3))
        b = blob(c, r)
        img.alpha_composite(b, (int(cx - r), int(cy - r)))
    return img


# ------------------------------------------------------------------ recording


class Recording:
    """The capture as (timestamp -> frame); returns the frame showing at a moment of the capture."""

    def __init__(self):
        fr = json.load(open(os.path.join(CLIP, "frames.json")))
        t0 = fr[0][1]
        self.names = [os.path.join(CLIP, os.path.basename(n)) for n, _ in fr]
        self.times = [ts - t0 for _, ts in fr]
        self._cache = {}

    def at(self, s, size):
        i = max(0, bisect.bisect_right(self.times, s) - 1)
        key = (i, size)
        if key not in self._cache:
            if len(self._cache) > 40:
                self._cache.clear()
            self._cache[key] = Image.open(self.names[i]).convert("RGB").resize(size, Image.LANCZOS)
        return self._cache[key]


REC = Recording()

# ------------------------------------------------------------------ laptop and phone

SCR_W, SCR_H = 1120, 700


def laptop_layer(screen):
    """A slim laptop: rounded dark lid with the screen, and a base below."""
    bez = 22
    lid = rounded((SCR_W + 2 * bez, SCR_H + 2 * bez + 10), 28, (24, 28, 36, 255))
    lid.alpha_composite(mask_round(screen, 8), (bez, bez + 4))
    d = ImageDraw.Draw(lid)
    d.ellipse((lid.width / 2 - 4, 9, lid.width / 2 + 4, 17), fill=(60, 66, 78))
    base_w, base_h = lid.width + 160, 30
    out = Image.new("RGBA", (base_w, lid.height + base_h), (0, 0, 0, 0))
    out.alpha_composite(lid, (80, 0))
    bd = ImageDraw.Draw(out)
    bd.rounded_rectangle((0, lid.height - 2, base_w - 1, lid.height + base_h - 1), 14, fill=(205, 211, 222))
    bd.rounded_rectangle((base_w / 2 - 110, lid.height - 2, base_w / 2 + 110, lid.height + 9), 6, fill=(170, 177, 190))
    return out


PH_W, PH_H = 330, 690


def phone_layer(screen):
    bez = 14
    body = rounded((PH_W, PH_H), 52, (16, 18, 24, 255))
    body.alpha_composite(mask_round(screen.resize((PH_W - 2 * bez, PH_H - 2 * bez), Image.LANCZOS), 40), (bez, bez))
    ImageDraw.Draw(body).rounded_rectangle((PH_W / 2 - 42, bez + 10, PH_W / 2 + 42, bez + 30), 10, fill=(16, 18, 24))
    return body


QR_SRC = None


def qr_crop():
    """The QR code from the captured login page (top-right card of the 1600x1000 frame)."""
    global QR_SRC
    if QR_SRC is None:
        f = Image.open(REC.names[bisect.bisect_right(REC.times, 2.0) - 1]).convert("RGB")
        arr = np.asarray(f.convert("L"))
        ys, xs = np.where(arr[60:420, 900:1350] < 60)
        QR_SRC = f.crop((900 + xs.min() - 8, 60 + ys.min() - 8, 900 + xs.max() + 8, 60 + ys.max() + 8))
    return QR_SRC


def scanner_screen(t, found):
    """The phone's Link a device camera: the QR fills the frame, a laser sweeps, then the confirm card."""
    sw, sh = 600, 1300
    img = Image.new("RGBA", (sw, sh), (10, 12, 16, 255))
    d = ImageDraw.Draw(img)
    d.text((40, 70), "Scan QR code", font=R.font("bold", 38), fill=WHITE)
    q = qr_crop().resize((420, 420), Image.NEAREST).convert("RGBA")
    blurred = q.filter(ImageFilter.GaussianBlur(1.2))
    img.alpha_composite(blurred, (90, 380))
    d.rounded_rectangle((70, 360, 530, 820), 34, outline=WHITE, width=7)
    if not found:
        y = 380 + (math.sin(t * 7) * 0.5 + 0.5) * 420
        laser = Image.new("RGBA", (460, 40), (0, 0, 0, 0))
        ImageDraw.Draw(laser).rectangle((0, 18, 460, 22), fill=MINT + (255,))
        img.alpha_composite(laser.filter(ImageFilter.GaussianBlur(3)), (70, int(y) - 20))
        img.alpha_composite(laser, (70, int(y) - 20))
        d.text((sw / 2, 1000), "Point at web.jhamgat.com", font=R.font("demi", 30), fill=(220, 226, 235), anchor="mm")
    else:
        card = rounded((520, 420), 40, (255, 255, 255, 255))
        cd = ImageDraw.Draw(card)
        cd.text((40, 46), "Link Chrome on Windows?", font=R.font("bold", 32), fill=INK)
        cd.text((40, 104), "Only if you opened", font=R.font("medium", 26), fill=(91, 100, 117))
        cd.text((40, 138), "web.jhamgat.com yourself.", font=R.font("medium", 26), fill=(91, 100, 117))
        cd.rounded_rectangle((40, 300, 480, 380), 40, fill=TEAL)
        cd.text((260, 340), "Link device", font=R.font("bold", 30), fill=WHITE, anchor="mm")
        img.alpha_composite(card, (40, 760))
    return img


_icon = {}


def app_icon(size):
    """The real Jhamgat app icon (brand/png), rounded like on a phone."""
    if size not in _icon:
        im = Image.open(os.path.join(BRAND, "png", "jhamgat-app-icon-1024.png")).convert("RGBA").resize((size, size), Image.LANCZOS)
        _icon[size] = mask_round(im, int(size * 0.23))
    return _icon[size]


def tick(size, color=GREEN):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((0, 0, size - 1, size - 1), fill=color + (255,))
    w = max(6, size // 10)
    d.line([(size * 0.28, size * 0.52), (size * 0.44, size * 0.68), (size * 0.74, size * 0.35)], fill=WHITE, width=w, joint="curve")
    return im


# ------------------------------------------------------------------ captions


def caption(base, en, nep, accent, local, x=110, y=360, width=470):
    """Left-column headline: a coloured bar, the English line in big letters, the Nepali line under it."""
    a = ease(local / 0.35)
    off = (1 - back(local / 0.45)) * 60
    size = 84 if len(en) < 16 else 70
    while True:  # shrink until every line (even one long word) fits the column beside the laptop
        f = R.font("display", size)
        lines = R.wrap(en, f, width)
        if max(f.getlength(ln) for ln in lines) <= width or size <= 44:
            break
        size -= 4
    bar = rounded((90, 12), 6, accent + (255,))
    R.paste(base, bar, (x, y - 40 + off), a)
    yy = y
    for ln in lines:
        R.paste(base, text(ln, f.size, WHITE), (x, yy + off), a)
        yy += f.size + 14
    n = ne(nep, 40, MINT)
    if n:
        R.paste(base, n, (x, yy + 16 + off), ease((local - 0.15) / 0.35))


def step_badge(base, k, local, accent, x=110, y=250):
    b = Image.new("RGBA", (86, 86), (0, 0, 0, 0))
    ImageDraw.Draw(b).ellipse((0, 0, 85, 85), fill=accent + (255,))
    t = text(str(k), 50, WHITE)
    b.alpha_composite(t, ((86 - t.width) // 2, (86 - t.height) // 2 - 2))
    paste_center(base, b, x + 43, y, 1.0, back(local / 0.4))


# ------------------------------------------------------------------ scenes

LAP_CX, LAP_CY = 1255, 560


def draw_laptop(base, screen, local, punch=True, cx=LAP_CX, cy=LAP_CY, k=0.97, alpha=1.0):
    lap = laptop_layer(screen)
    kk = k * (1 + (0.035 * (1 - ease(local / 0.35)) if punch else 0))
    sh = shadow((int(lap.width * kk), int(lap.height * kk)), 30)
    paste_center(base, sh, cx, cy + 30, 0.9 * alpha)
    paste_center(base, lap, cx, cy, alpha, kk)


def rec_screen(seg, local, dur, zoom=None):
    a, b = seg
    s = a + (b - a) * clamp(local / dur)
    fr = REC.at(s, (SCR_W, SCR_H))
    if zoom:  # (cx, cy, k): slow push-in on part of the screen
        zx, zy, zk = zoom
        k = 1 + (zk - 1) * ease(local / dur)
        cw, ch = SCR_W / k, SCR_H / k
        x0 = clamp(zx * SCR_W - cw / 2, 0, SCR_W - cw)
        y0 = clamp(zy * SCR_H - ch / 2, 0, SCR_H - ch)
        fr = fr.crop((int(x0), int(y0), int(x0 + cw), int(y0 + ch))).resize((SCR_W, SCR_H), Image.BICUBIC)
    return fr


def hook(img, t):
    words = [("Big screen.", MINT), ("Big chats.", WHITE), ("Big plans.", (255, 214, 102)), ("Ready?", PINK)]
    i = min(3, int(t / BEAT))
    local = t - i * BEAT
    w, c = words[i]
    paste_center(img, text(w, 170, c), W / 2, H / 2 - 30, 1.0, 0.75 + 0.25 * back(local / 0.3))
    n = ne("अब झमगट, ठूलो स्क्रिनमा", 44, (200, 240, 228))
    paste_center(img, n, W / 2, H / 2 + 120, ease(t / 1.2))


def reveal(img, t):
    local = t - DROP
    # light rays
    rays = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(rays)
    for k in range(18):
        ang = k / 18 * 2 * math.pi + local * 0.35
        x2, y2 = W / 2 + math.cos(ang) * 1600, H / 2 + math.sin(ang) * 1600
        x3, y3 = W / 2 + math.cos(ang + 0.07) * 1600, H / 2 + math.sin(ang + 0.07) * 1600
        d.polygon([(W / 2, H / 2), (x2, y2), (x3, y3)], fill=(139, 234, 196, 22))
    img.alpha_composite(rays)
    # flash on the drop
    if local < 0.25:
        R.paste(img, Image.new("RGBA", (W, H), (255, 255, 255, 255)), (0, 0), 1 - local / 0.25)
    paste_center(img, app_icon(230), W / 2, 330, 1.0, back(local / 0.45))
    paste_center(img, text("Introducing", 54, MINT, "demi"), W / 2, 500, ease((local - 0.25) / 0.3))
    k = back((local - 0.35) / 0.45)
    paste_center(img, text("Jhamgat Web", 190, WHITE), W / 2, 630, clamp((local - 0.35) / 0.2), 0.6 + 0.4 * k)
    p = pill("web.jhamgat.com", 46, (255, 255, 255, 255), TEAL_DEEP)
    paste_center(img, p, W / 2, 800, ease((local - 0.9) / 0.3), back((local - 0.9) / 0.4))
    n = ne("तपाईंको झमगट, अब कम्प्युटरमा पनि", 44, (200, 240, 228))
    paste_center(img, n, W / 2, 900, ease((local - 1.3) / 0.4))


def step2(img, local, sc):
    dur = sc[1] - sc[0]
    screen = REC.at(4.4, (SCR_W, SCR_H))
    draw_laptop(img, screen, 1.0, punch=False, cx=1330, cy=600, k=0.82)
    found = local > 2.2
    ph = phone_layer(scanner_screen(local, found))
    y = 1500 - (1500 - 600) * back(local / 0.6)
    rot = -10 + 10 * ease(local / 0.7)
    phr = ph.rotate(rot, resample=Image.BICUBIC, expand=True)
    sh = shadow((PH_W, PH_H), 50, 30, 140)
    R.paste(img, sh, (700 - sh.width / 2, y - sh.height / 2 + 30), 0.9)
    paste_center(img, phr, 700, y)
    if 2.2 <= local < 2.6:  # scan flash
        ring = Image.new("RGBA", (900, 900), (0, 0, 0, 0))
        r = 100 + (local - 2.2) / 0.4 * 340
        ImageDraw.Draw(ring).ellipse((450 - r, 450 - r, 450 + r, 450 + r), outline=MINT + (255,), width=14)
        paste_center(img, ring, 700, y, 1 - (local - 2.2) / 0.4)
    if local > 2.9:
        paste_center(img, tick(150), 700, y - 40, ease((local - 2.9) / 0.2), back((local - 2.9) / 0.35))
    a, off = ease(local / 0.35), (1 - back(local / 0.45)) * 60
    # caption sits top-right above the laptop so the phone can own the left side
    bx = 110
    b = Image.new("RGBA", (86, 86), (0, 0, 0, 0))
    ImageDraw.Draw(b).ellipse((0, 0, 85, 85), fill=PINK + (255,))
    t2 = text("2", 50, WHITE)
    b.alpha_composite(t2, ((86 - t2.width) // 2, (86 - t2.height) // 2 - 2))
    paste_center(img, b, bx + 43, 82, 1.0, back(local / 0.4))
    R.paste(img, text("Scan with your phone", 70, WHITE), (bx + 110, 48 + off), a)
    n = ne(sc[4], 38, MINT)
    R.paste(img, n, (bx + 112, 140 + off), ease((local - 0.15) / 0.35))


def safe(img, local, sc):
    screen = rec_screen(sc[6], local, sc[1] - sc[0])
    draw_laptop(img, screen, local, cx=1340, k=0.72, alpha=0.35)
    caption(img, sc[3], sc[4], sc[5], local, y=210)
    cards = [
        ("Logs out by itself", "after 7 days", "७ दिनपछि आफैं लगआउट", "clock", ORANGE),
        ("Unlink any time", "right from your phone", "फोनबाटै जुनसुकै बेला हटाउनुहोस्", "phone", PINK),
        ("Your login stays locked", "safe in the browser", "लगइन सुरक्षित, लुकेर बस्छ", "lock", BLUE),
    ]
    for k, (a, b, n, icon, col) in enumerate(cards):
        t0 = 0.6 + k * 1.0
        if local < t0:
            continue
        lt = local - t0
        card = rounded((760, 150), 34, (255, 255, 255, 245))
        cd = ImageDraw.Draw(card)
        cd.ellipse((26, 25, 126, 125), fill=col + (255,))
        draw_icon(cd, icon, 76, 75)
        cd.text((156, 30), a, font=R.font("bold", 38), fill=INK)
        cd.text((156, 80), b, font=R.font("medium", 28), fill=(91, 100, 117))
        x = 110 + (1 - back(lt / 0.45)) * -700
        R.paste(img, card, (x, 520 + k * 170), ease(lt / 0.25))


def draw_icon(d, icon, cx, cy):
    if icon == "clock":
        d.ellipse((cx - 30, cy - 30, cx + 30, cy + 30), outline=WHITE, width=7)
        d.line([(cx, cy), (cx, cy - 18)], fill=WHITE, width=7)
        d.line([(cx, cy), (cx + 14, cy + 8)], fill=WHITE, width=7)
    elif icon == "phone":
        d.rounded_rectangle((cx - 18, cy - 32, cx + 18, cy + 32), 8, outline=WHITE, width=6)
        d.line([(cx - 6, cy + 22), (cx + 6, cy + 22)], fill=WHITE, width=5)
    else:
        d.rounded_rectangle((cx - 26, cy - 6, cx + 26, cy + 32), 8, fill=WHITE)
        d.arc((cx - 18, cy - 34, cx + 18, cy + 4), 180, 360, fill=WHITE, width=7)
        d.line([(cx - 18, cy - 15), (cx - 18, cy - 4)], fill=WHITE, width=7)
        d.line([(cx + 18, cy - 15), (cx + 18, cy - 4)], fill=WHITE, width=7)


def breaker(img, t):
    local = t - BREAK
    lines = [("Your phone.", WHITE), ("Your laptop.", MINT), ("One Jhamgat.", (255, 214, 102))]
    for k, (s, c) in enumerate(lines):
        lt = local - k * 0.28
        if lt > 0:
            paste_center(img, text(s, 120, c), W / 2, 330 + k * 170, ease(lt / 0.15), 0.85 + 0.15 * back(lt / 0.3))


def outro(img, t):
    local = t - HIT
    if local < 0.2:
        R.paste(img, Image.new("RGBA", (W, H), (255, 255, 255, 255)), (0, 0), 1 - local / 0.2)
    paste_center(img, app_icon(200), W / 2 - 330, 360, 1.0, back(local / 0.4))
    R.paste(img, text("Jhamgat", 150, WHITE), (W / 2 - 200, 270), ease((local - 0.1) / 0.3))
    R.paste(img, text("Web", 86, MINT), (W / 2 - 196, 430), ease((local - 0.25) / 0.3))
    p = pill("web.jhamgat.com", 56, (255, 255, 255, 255), TEAL_DEEP, padx=44, pady=22)
    paste_center(img, p, W / 2, 640, ease((local - 0.5) / 0.3), back((local - 0.5) / 0.4))
    g = pill("Get the app on Google Play", 36, MINT + (255,), TEAL_DEEP, kind="bold")
    paste_center(img, g, W / 2, 770, ease((local - 0.9) / 0.3))
    n = ne("फोनमा पनि, कम्प्युटरमा पनि। झमगट।", 46, (220, 245, 236))
    paste_center(img, n, W / 2, 870, ease((local - 1.3) / 0.4))
    small = text("Scan the code with the Jhamgat app: Chats  ›  Linked devices", 30, (190, 225, 215), "medium")
    paste_center(img, small, W / 2, 960, ease((local - 1.8) / 0.4))


# Push-in targets for the feature recordings (fraction of the screen, zoom).
ZOOM = {15.0: (0.62, 0.6, 1.16), 19.5: (0.62, 0.78, 1.25), 22.5: (0.6, 0.45, 1.12), 25.5: (0.55, 0.45, 1.1), 28.5: (0.5, 0.45, 1.1)}


def frame(n):
    t = n / FPS
    sc = next(s for s in SCENES if s[0] <= t < s[1]) if t < TOTAL else SCENES[-1]
    local = t - sc[0]
    img = background(t, sc[5])
    kind = sc[2]
    if kind == "hook":
        hook(img, t)
    elif kind == "reveal":
        reveal(img, t)
    elif kind == "step1":
        screen = rec_screen(sc[6], local, sc[1] - sc[0])
        slide = (1 - ease(local / 0.6)) * 900
        draw_laptop(img, screen, local, cx=LAP_CX + slide)
        step_badge(img, 1, local, sc[5])
        caption(img, sc[3], sc[4], sc[5], local)
    elif kind == "step2":
        step2(img, local, sc)
    elif kind == "step3":
        screen = rec_screen(sc[6], local, sc[1] - sc[0], (0.45, 0.4, 1.08))
        draw_laptop(img, screen, local)
        step_badge(img, 3, local, sc[5])
        caption(img, sc[3], sc[4], sc[5], local)
        if local < 1.2:  # confetti of coins
            for k in range(14):
                ang = k / 14 * 2 * math.pi
                r = 80 + local * 700
                x, y = LAP_CX + math.cos(ang) * r, LAP_CY + math.sin(ang) * r * 0.7
                c = [MINT, PINK, ORANGE, BLUE][k % 4]
                dot = Image.new("RGBA", (30, 30), (0, 0, 0, 0))
                ImageDraw.Draw(dot).ellipse((0, 0, 29, 29), fill=c + (255,))
                R.paste(img, dot, (x - 15, y - 15), 1 - local / 1.2)
    elif kind == "feat":
        screen = rec_screen(sc[6], local, sc[1] - sc[0], ZOOM.get(sc[0]))
        draw_laptop(img, screen, local)
        caption(img, sc[3], sc[4], sc[5], local)
    elif kind == "safe":
        safe(img, local, sc)
    elif kind == "break":
        breaker(img, t)
    else:
        outro(img, t)
    # beat flash on every scene cut after the drop
    if sc[0] >= DROP and local < 0.08 and kind not in ("reveal",):
        R.paste(img, Image.new("RGBA", (W, H), (255, 255, 255, 255)), (0, 0), 0.35 * (1 - local / 0.08))
    return img.convert("RGB")


# ------------------------------------------------------------------ audio and main


def sfx(mix):
    """A scanner beep when the phone reads the code, and a soft 'ding' on 'You're in'."""
    sr = music_ad.SR

    def tone(f, dur, g):
        k = int(dur * sr)
        tt = np.arange(k) / sr
        return np.sin(2 * np.pi * f * tt) * np.exp(-tt / (dur / 3)) * g

    for at, snd in ((8.5 + 2.2, tone(1760, 0.16, 0.35)), (8.5 + 2.9, tone(1320, 0.5, 0.3)), (12.0, tone(2093, 0.7, 0.25))):
        i = int(at * sr)
        mix[:, i:i + len(snd)] += snd[: mix.shape[1] - i]
    return mix


def audio(path):
    mix = music_ad.score(TOTAL, drop=DROP, break_at=BREAK, hit_at=HIT)
    mix = sfx(mix)
    st = (mix / max(np.max(np.abs(mix)), 1e-9) * 0.92).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(music_ad.SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-14:TP=-1.0:LRA=9", "-ar", "44100", path], check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    still = os.environ.get("STILL")
    if still:
        for s in still.split(","):
            frame(int(float(s) * FPS)).save(os.path.join(BUILD, f"still-{s}.png"))
        return
    silent = os.path.join(BUILD, "Jhamgat-Web-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    for n in range(NFRAMES):
        f = frame(n)
        p.stdin.write(f.tobytes())
        if n == int(38.5 * FPS):
            f.save(os.path.join(BUILD, "poster.png"))
        if n % 150 == 0:
            print(f"{n / FPS:.0f}s", flush=True)
    p.stdin.close()
    p.wait()
    wav = os.path.join(BUILD, "music.wav")
    audio(wav)
    out = os.path.join(BUILD, "Jhamgat-Web.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "192k", "-shortest",
                    "-movflags", "+faststart", out], check=True)
    print(out)


if __name__ == "__main__":
    main()
