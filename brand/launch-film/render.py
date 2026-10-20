"""Jhamgat launch film: renders 1080x1920 @30fps frames and pipes them to ffmpeg."""
import math
import os
import random
import subprocess
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

from timeline import BAR, DURATION, EV, S

W, H, FPS = 1080, 1920, 30
HERE = os.path.dirname(os.path.abspath(__file__))
SHOTS = os.path.join(HERE, "shots")
BRAND = "/Users/mbank/Desktop/group-expenses/brand"
F_DISPLAY = f"{BRAND}/fonts/Fredoka-JhamgatWordmark.ttf"
F_BODY = f"{BRAND}/fonts/Quicksand-Bold.ttf"

TEAL = (8, 104, 93)
TEAL_DARK = (2, 66, 65)
DEEP = (1, 46, 45)
CREAM = (252, 247, 239)
MINT = (139, 234, 196)
ARC = (28, 123, 115)
INK = (24, 34, 37)
SOFT = (225, 240, 236)

# Vivid app palette (mobile/lib/core/theme.dart): one hue per area of the app.
VIOLET = (122, 90, 248)
CORAL = (255, 107, 61)
GREEN = (18, 183, 106)
BLUE = (47, 107, 255)
PINK = (230, 57, 155)
ORANGE = (255, 138, 0)
AMBER = (245, 163, 0)
SKY = (11, 165, 236)
BRIGHT_TEAL = (20, 199, 154)
VIVID = [VIOLET, CORAL, GREEN, BLUE, PINK, ORANGE, SKY, BRIGHT_TEAL]

# ---------------------------------------------------------------- easing

def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def prog(t, a, b):
    return clamp((t - a) / (b - a)) if b > a else float(t >= a)


def out_cubic(x):
    return 1 - (1 - x) ** 3


def in_out_cubic(x):
    return 4 * x ** 3 if x < 0.5 else 1 - (-2 * x + 2) ** 3 / 2


def out_back(x, s=1.70158):
    x -= 1
    return 1 + (s + 1) * x ** 3 + s * x ** 2


def out_elastic(x):
    if x in (0, 1):
        return x
    return 2 ** (-10 * x) * math.sin((x * 10 - 0.75) * (2 * math.pi) / 3) + 1


def lerp(a, b, x):
    return a + (b - a) * x


def mix(c1, c2, x):
    return tuple(int(lerp(a, b, x)) for a, b in zip(c1, c2))


# ---------------------------------------------------------------- drawing helpers

_font = {}


def font(path, size):
    k = (path, size)
    if k not in _font:
        _font[k] = ImageFont.truetype(path, size)
    return _font[k]


_txt = {}


def text_img(s, path, size, fill, tracking=0):
    k = (s, path, size, fill, tracking)
    if k in _txt:
        return _txt[k]
    f = font(path, size)
    if tracking:
        widths = [f.getlength(ch) + tracking for ch in s]
        w = int(sum(widths)) + 20
    else:
        w = int(f.getlength(s)) + 20
    asc, desc = f.getmetrics()
    im = Image.new("RGBA", (w, asc + desc + 20), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if tracking:
        x = 10
        for ch, cw in zip(s, widths):
            d.text((x, 10), ch, font=f, fill=fill)
            x += cw
    else:
        d.text((10, 10), s, font=f, fill=fill)
    bbox = im.getbbox() or (0, 0, 1, 1)
    im = im.crop((0, 0, w, asc + desc + 20))
    _txt[k] = im
    return im


def with_alpha(im, a):
    if a >= 0.999:
        return im
    im = im.copy()
    im.putalpha(im.getchannel("A").point(lambda v: int(v * a)))
    return im


def paste(canvas, im, x, y, a=1.0):
    if a <= 0.003:
        return
    im = with_alpha(im, a)
    canvas.alpha_composite(im, (int(round(x)), int(round(y))))


def rounded_mask(w, h, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), r, fill=255)
    return m


def shadow_sprite(w, h, r, blur=40, alpha=90, spread=0):
    pad = blur * 3
    im = Image.new("RGBA", (w + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(im).rounded_rectangle((pad - spread, pad - spread, pad + w + spread, pad + h + spread), r, fill=(2, 30, 28, alpha))
    return im.filter(ImageFilter.GaussianBlur(blur)), pad


def blob(radius, color, alpha, blur):
    pad = blur * 2
    s = 2 * (radius + pad)
    im = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse((pad, pad, pad + 2 * radius, pad + 2 * radius), fill=color + (alpha,))
    return im.filter(ImageFilter.GaussianBlur(blur))


def vgrad(c1, c2):
    a = np.linspace(0, 1, H)[:, None, None]
    arr = (np.array(c1)[None, None, :] * (1 - a) + np.array(c2)[None, None, :] * a)
    arr = np.repeat(arr, W, axis=1).astype(np.uint8)
    return Image.fromarray(arr, "RGB").convert("RGBA")


def dgrad(stops):
    """Diagonal gradient (top-left to bottom-right) through several colours."""
    yy, xx = np.mgrid[0:H, 0:W]
    t = (xx / W * 0.45 + yy / H * 0.55)
    t = (t - t.min()) / (t.max() - t.min())
    n = len(stops) - 1
    idx = np.clip((t * n).astype(int), 0, n - 1)
    f = (t * n - idx)[..., None]
    c = np.array(stops, dtype=float)
    arr = c[idx] * (1 - f) + c[idx + 1] * f
    return Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")


def arcs_layer(color, alpha):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    w = W
    sw = int(w * 0.16)
    for cx, cy, r in ((w * 0.30, H + w * 0.20, w * 0.62), (w * 1.02, H + w * 0.28, w * 0.58)):
        d.arc((cx - r, cy - r, cx + r, cy + r), 180, 360, fill=color + (alpha,), width=sw)
    return im


# ---------------------------------------------------------------- assets

print("Preparing assets…", file=sys.stderr)
BG_TEAL = dgrad([(6, 107, 92), (10, 154, 126), (25, 197, 154)])
BG_TEAL.alpha_composite(blob(380, MINT, 70, 120), (W - 620, -260))
BG_TEAL.alpha_composite(blob(300, (255, 214, 120), 40, 110), (-300, 1050))
BG_TEAL.alpha_composite(arcs_layer((255, 255, 255), 26))
BG_DEEP = dgrad([(31, 22, 84), (64, 37, 140), (120, 40, 140)])
BG_DEEP.alpha_composite(blob(360, PINK, 60, 140), (W - 560, 1150))
BG_DEEP.alpha_composite(blob(320, BLUE, 60, 140), (-360, -120))
BG_CREAM = vgrad((248, 249, 255), (238, 241, 252))
BLOB_MINT = blob(360, MINT, 140, 110)
BLOB_TEAL = blob(420, VIOLET, 46, 130)
BLOB_SOFT = blob(300, (255, 190, 120), 90, 110)
BLOB_PINK = blob(260, PINK, 40, 110)
ARCS_LIGHT = arcs_layer(VIOLET, 12)

# Each feature scene has its own accent: eyebrow, bar, ripples and a tinted blob.
ACCENT = {"plan": VIOLET, "bill": CORAL, "pay": GREEN, "confirm": GREEN, "paid": BRIGHT_TEAL,
          "live": ORANGE, "chat": BLUE, "community": PINK}
_accent_blobs = {}


def accent_blob(c):
    if c not in _accent_blobs:
        _accent_blobs[c] = blob(380, c, 70, 120)
    return _accent_blobs[c]

SYMBOL = Image.open(f"{BRAND}/png/jhamgat-symbol-1024.png").convert("RGBA")
SYMBOL = SYMBOL.crop(SYMBOL.getbbox())

# Phone: 640 wide, screen 612x1360 (the 1080x2400 screenshots scaled by 0.5667).
SCR_W, SCR_H, BEZ = 612, 1360, 14
PH_W, PH_H = SCR_W + 2 * BEZ, SCR_H + 2 * BEZ
SC = SCR_W / 1080
PHONE_BASE = Image.new("RGBA", (PH_W, PH_H), (0, 0, 0, 0))
ImageDraw.Draw(PHONE_BASE).rounded_rectangle((0, 0, PH_W - 1, PH_H - 1), 74, fill=(14, 18, 19, 255), outline=(60, 66, 68, 255), width=3)
SCREEN_MASK = rounded_mask(SCR_W, SCR_H, 60)
PHONE_SHADOW, PHONE_SH_PAD = shadow_sprite(PH_W, PH_H, 74, blur=46, alpha=110)

_screens = {}


def screen(name):
    if name not in _screens:
        _screens[name] = Image.open(os.path.join(SHOTS, name + ".png")).convert("RGB").resize((SCR_W, SCR_H), Image.LANCZOS)
    return _screens[name]


def phone_with(screen_rgb):
    p = PHONE_BASE.copy()
    p.paste(screen_rgb, (BEZ, BEZ), SCREEN_MASK)
    d = ImageDraw.Draw(p)
    d.ellipse((PH_W / 2 - 9, BEZ + 14, PH_W / 2 + 9, BEZ + 32), fill=(8, 10, 11, 255))
    return p


_callouts = {}


def callout(name, box, width=880, radius=34):
    """A crop of a screenshot, enlarged into a floating card."""
    k = (name, box, width)
    if k not in _callouts:
        src = Image.open(os.path.join(SHOTS, name + ".png")).convert("RGB").crop(box)
        h = int(src.height * width / src.width)
        im = src.resize((width, h), Image.LANCZOS).convert("RGBA")
        im.putalpha(rounded_mask(width, h, radius))
        ring = Image.new("RGBA", (width, h), (0, 0, 0, 0))
        ImageDraw.Draw(ring).rounded_rectangle((0, 0, width - 1, h - 1), radius, outline=(255, 255, 255, 255), width=6)
        im.alpha_composite(ring)
        sh, pad = shadow_sprite(width, h, radius, blur=34, alpha=95)
        _callouts[k] = (im, sh, pad)
    return _callouts[k]


# ---------------------------------------------------------------- reusable animated pieces

PHONE_X = (W - PH_W) // 2
PHONE_TOP = 590


def draw_phone(canvas, scr, t, y_off=0, a=1.0):
    bob = math.sin(t * 1.3) * 6
    y = PHONE_TOP + y_off + bob
    paste(canvas, PHONE_SHADOW, PHONE_X - PHONE_SH_PAD, y - PHONE_SH_PAD + 26, a)
    paste(canvas, phone_with(scr), PHONE_X, y, a)
    return y


def screen_point(sx, sy, phone_y):
    """Full-res screenshot coordinate -> frame coordinate."""
    return PHONE_X + BEZ + sx * SC, phone_y + BEZ + sy * SC


def ripple(canvas, x, y, t, t0, color=TEAL):
    p = prog(t, t0, t0 + 0.6)
    if p <= 0 or p >= 1:
        return
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for k, delay in ((0, 0), (1, 0.18)):
        q = prog(p, delay, 1)
        if q <= 0:
            continue
        r = 18 + 70 * out_cubic(q)
        al = int(200 * (1 - q))
        d.ellipse((x - r, y - r, x + r, y + r), outline=color + (al,), width=7)
    dot = 1 - prog(p, 0, 0.5)
    d.ellipse((x - 22, y - 22, x + 22, y + 22), fill=(255, 255, 255, int(150 * dot)))
    canvas.alpha_composite(ov)


def headline(canvas, t, t_in, t_out, eyebrow, lines, color=INK, eyebrow_color=TEAL, y=190, size=92, accent=None):
    """Eyebrow + words rising in with a stagger; everything lifts out at the end."""
    out = out_cubic(prog(t, t_out - 0.35, t_out))
    lift = -60 * out
    a_out = 1 - out
    e = text_img(eyebrow, F_BODY, 34, eyebrow_color, tracking=5)
    pe = out_cubic(prog(t, t_in, t_in + 0.45))
    paste(canvas, e, (W - e.width) / 2, y + (1 - pe) * 24 + lift, pe * a_out)
    # A small bar under the eyebrow that grows from the centre.
    bw = 70 * out_cubic(prog(t, t_in + 0.1, t_in + 0.6))
    if bw > 1:
        ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(ov).rounded_rectangle((W / 2 - bw / 2, y + 62 + lift, W / 2 + bw / 2, y + 68 + lift), 3, fill=(accent or MINT) + (int(255 * a_out),))
        canvas.alpha_composite(ov)
    yy = y + 92
    i = 0
    f = font(F_DISPLAY, size)
    for li, line in enumerate(lines):
        words = line.split(" ")
        lc = accent if (accent and li == len(lines) - 1) else color
        imgs = [text_img(w_, F_DISPLAY, size, lc) for w_ in words]
        space = f.getlength(" ")
        total = sum(im.width - 20 for im in imgs) + space * (len(words) - 1)
        x = (W - total) / 2
        for im in imgs:
            p = out_back(prog(t, t_in + 0.12 + i * 0.07, t_in + 0.62 + i * 0.07), 1.4)
            paste(canvas, im, x - 10, yy + (1 - p) * 60 + lift, clamp(p) * a_out)
            x += im.width - 20 + space
            i += 1
        yy += int(size * 1.08)


def float_card(canvas, im, sh, pad, cx, cy, t, t_in, t_out, from_dy=80):
    p = prog(t, t_in, t_in + 0.55)
    if p <= 0:
        return
    q = prog(t, t_out - 0.3, t_out)
    s = lerp(0.82, 1.0, out_back(p, 2.0)) * lerp(1, 0.92, q)
    a = clamp(p * 3) * (1 - q)
    bob = math.sin((t - t_in) * 1.8) * 5
    if abs(s - 1) > 0.004:
        w2, h2 = int(im.width * s), int(im.height * s)
        im2 = im.resize((w2, h2), Image.BILINEAR)
        sh2 = sh.resize((int(sh.width * s), int(sh.height * s)), Image.BILINEAR)
        pad2 = pad * s
    else:
        im2, sh2, pad2 = im, sh, pad
    y = cy - im2.height / 2 + (1 - out_cubic(p)) * from_dy + bob
    x = cx - im2.width / 2
    paste(canvas, sh2, x - pad2, y - pad2 + 18, a)
    paste(canvas, im2, x, y, a)


random.seed(4)
CONFETTI = [dict(x=random.uniform(250, 830), y=random.uniform(900, 1100), vx=random.uniform(-520, 520), vy=random.uniform(-1500, -700),
                 c=random.choice(VIVID + [MINT, (255, 214, 0)]), s=random.uniform(10, 20), rot=random.uniform(0, 6.28),
                 vr=random.uniform(-9, 9)) for _ in range(130)]


def confetti(canvas, t, t0):
    dt = t - t0
    if dt < 0 or dt > 2.4:
        return
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    fade = 1 - prog(dt, 1.7, 2.4)
    for c in CONFETTI:
        x = c["x"] + c["vx"] * dt * 0.8
        y = c["y"] + c["vy"] * dt + 0.5 * 2100 * dt * dt
        r = c["rot"] + c["vr"] * dt
        sx, sy = c["s"], c["s"] * 0.45 * abs(math.cos(r)) + 2
        d.rounded_rectangle((x - sx / 2, y - sy / 2, x + sx / 2, y + sy / 2), 2, fill=c["c"] + (int(255 * fade),))
    canvas.alpha_composite(ov)


def circle_wipe(canvas, top, cx, cy, p):
    """Reveal `top` (full frame RGBA) inside a growing circle."""
    if p <= 0:
        return
    if p >= 1:
        canvas.alpha_composite(top)
        return
    r = out_cubic(p) * math.hypot(W, H)
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    layer = top.copy()
    layer.putalpha(ImageChops.multiply(layer.getchannel("A"), m))
    canvas.alpha_composite(layer)


def cream_bg(t):
    c = BG_CREAM.copy()
    paste(c, BLOB_MINT, 620 + 90 * math.sin(t * 0.35) - BLOB_MINT.width / 2, -160 + 60 * math.cos(t * 0.3))
    paste(c, BLOB_TEAL, 120 + 70 * math.cos(t * 0.28) - BLOB_TEAL.width / 2, 980 + 80 * math.sin(t * 0.25) - 400)
    paste(c, BLOB_SOFT, 940 + 50 * math.sin(t * 0.4) - BLOB_SOFT.width / 2, 1250 + 60 * math.cos(t * 0.33) - 300)
    paste(c, BLOB_PINK, 60 + 60 * math.sin(t * 0.31) - BLOB_PINK.width / 2, 260 + 50 * math.cos(t * 0.37) - BLOB_PINK.height / 2)
    c.alpha_composite(ARCS_LIGHT)
    return c


# ---------------------------------------------------------------- scenes

def scene_intro(t):
    c = BG_DEEP.copy()
    # Teal floods out from the centre.
    circle_wipe(c, BG_TEAL, W / 2, H / 2, prog(t, 0.0, 0.7))
    cy = 760
    # Rings burst when the logo lands.
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for k in range(3):
        p = prog(t, EV["logo_hit"] + k * 0.12, EV["logo_hit"] + 1.1 + k * 0.12)
        if 0 < p < 1:
            r = 160 + 520 * out_cubic(p)
            d.ellipse((W / 2 - r, cy - r, W / 2 + r, cy + r), outline=[MINT, (255, 214, 0), PINK][k] + (int(190 * (1 - p)),), width=int(12 * (1 - p)) + 2)
    c.alpha_composite(ov)
    # Symbol springs in.
    p = prog(t, 0.35, 1.25)
    if p > 0:
        s = out_elastic(p) * 0.95
        exit_ = prog(t, S["intro"][1] - 0.5, S["intro"][1])
        s *= lerp(1, 1.12, in_out_cubic(exit_))
        h = int(400 * max(s, 0.01))
        sym = SYMBOL.resize((max(1, int(SYMBOL.width * h / SYMBOL.height)), max(1, h)), Image.LANCZOS)
        rot = (1 - out_cubic(p)) * -25
        if abs(rot) > 0.5:
            sym = sym.rotate(rot, resample=Image.BICUBIC, expand=True)
        paste(c, sym, W / 2 - sym.width / 2, cy - sym.height / 2, clamp(p * 4) * (1 - exit_))
    # Wordmark letters drop in one by one.
    word = "Jhamgat"
    f = font(F_DISPLAY, 190)
    total = f.getlength(word)
    x = (W - total) / 2
    exit_ = prog(t, S["intro"][1] - 0.5, S["intro"][1])
    for i, ch in enumerate(word):
        im = text_img(ch, F_DISPLAY, 190, CREAM)
        p = out_back(prog(t, EV["wordmark"] + i * 0.05, EV["wordmark"] + 0.45 + i * 0.05), 2.2)
        paste(c, im, x - 10, 1010 + (1 - p) * -90 - exit_ * 40, clamp(p * 2) * (1 - exit_))
        x += f.getlength(ch)
    tag = text_img("Split Bills & Plan", F_BODY, 64, MINT, tracking=2)
    p = out_cubic(prog(t, EV["tagline"], EV["tagline"] + 0.6))
    paste(c, tag, (W - tag.width) / 2, 1260 + (1 - p) * 30, p * (1 - exit_))
    # Thin underline sweep under the tagline.
    lw = 360 * out_cubic(prog(t, EV["tagline"] + 0.25, EV["tagline"] + 0.9))
    if lw > 1:
        ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(ov).rounded_rectangle((W / 2 - lw / 2, 1370, W / 2 + lw / 2, 1376), 3, fill=CREAM + (int(160 * (1 - exit_)),))
        c.alpha_composite(ov)
    return c


BUBBLES = [
    ("Who paid for the momo?", "Riya", -1, 980),
    ("How much do I owe you?", "Milan", 1, 1170),
    ("I'll send it later...", "Aayush", -1, 1360),
    ("Wait, did Asha pay??", "Sneha", 1, 1550),
]


def bubble_img(text, who, side):
    k = ("bubble", text)
    if k in _txt:
        return _txt[k]
    f = font(F_BODY, 50)
    tw = int(f.getlength(text))
    w, h = tw + 80, 150
    im = Image.new("RGBA", (w + 40, h + 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    fill = (255, 255, 255, 255) if side < 0 else (213, 246, 236, 255)
    d.rounded_rectangle((20, 10, 20 + w, 10 + h), 44, fill=fill)
    tx = 20 + 28 if side < 0 else 20 + w - 28
    d.polygon([(tx - 16, 10 + h - 4), (tx + 16, 10 + h - 4), (tx + (-26 if side < 0 else 26), 10 + h + 26)], fill=fill)
    d.text((60, 28), who, font=font(F_BODY, 30), fill={"Riya": PINK, "Milan": CORAL, "Aayush": BLUE, "Sneha": VIOLET}.get(who, TEAL))
    d.text((60, 66), text, font=f, fill=INK)
    _txt[k] = im
    return im


def scene_problem(t):
    a, b = S["problem"]
    c = BG_DEEP.copy()
    exit_ = prog(t, b - 0.45, b)
    l1 = text_img("Great night out.", F_DISPLAY, 104, CREAM)
    p = out_cubic(prog(t, EV["problem_l1"], EV["problem_l1"] + 0.5))
    paste(c, l1, (W - l1.width) / 2, 470 + (1 - p) * 50 - exit_ * 60, p * (1 - exit_))
    l2 = text_img("Then the bill arrives...", F_DISPLAY, 82, (255, 196, 92))
    p = out_cubic(prog(t, EV["problem_l2"], EV["problem_l2"] + 0.5))
    paste(c, l2, (W - l2.width) / 2, 620 + (1 - p) * 50 - exit_ * 60, p * (1 - exit_))
    for i, (text, who, side, y) in enumerate(BUBBLES):
        t0 = EV["bubbles"][i]
        p = prog(t, t0, t0 + 0.4)
        if p <= 0:
            continue
        im = bubble_img(text, who, side)
        s = out_back(p, 2.6)
        if abs(s - 1) > 0.01:
            im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.BILINEAR)
        shake = math.sin((t - t0) * 30) * 6 * (1 - prog(t, t0, t0 + 0.7))
        x = (90 if side < 0 else W - 90 - im.width) + shake
        paste(c, im, x, y - im.height / 2 - exit_ * 80, clamp(p * 3) * (1 - exit_))
    # A cream circle opens from the middle into the product.
    return c


FEATURES = {
    # name: (eyebrow, lines, screens/time switches, extra)
    "plan": ("PLAN TOGETHER", ["Plan the outing.", "Everyone RSVPs."]),
    "bill": ("ADD A BILL", ["Two quick steps.", "Split in seconds."]),
    "pay": ("PAY YOUR SHARE", ["Scan their QR.", "Tap \"I've paid\"."]),
    "confirm": ("THEY CONFIRM", ["It counts once", "they get it."]),
    "paid": ("ALWAYS IN SYNC", ["Know exactly", "who has paid."]),
    "live": ("LIVE UPDATES", ["No refreshing.", "It just arrives."]),
    "chat": ("GROUP CHAT", ["See who has", "seen your message."]),
    "community": ("COMMUNITY", ["Spots, trips & tips", "from other groups."]),
}
ORDER = ["plan", "bill", "pay", "confirm", "paid", "live", "chat", "community"]


def screen_for(name, t):
    """The screen inside the phone for a scene, with in-scene switches."""
    if name == "plan":
        return screen("plan")
    if name == "bill":
        return switch(screen("bill1"), screen("bill2"), t, EV["bill_switch"], "slide")
    if name == "pay":
        return switch(screen("pay"), screen("success"), t, EV["pay_switch"], "slide")
    if name == "confirm":
        return screen("confirm")
    if name == "paid":
        return screen("paidstatus")
    if name == "live":
        return switch(screen("paidstatus"), screen("notify"), t, EV["live_drop"] + 0.35, "fade")
    if name == "chat":
        return switch(screen("chat"), screen("seen"), t, EV["chat_switch"], "fade")
    return screen("community")


def switch(a, b, t, t0, kind, dur=0.45):
    p = in_out_cubic(prog(t, t0, t0 + dur))
    if p <= 0:
        return a
    if p >= 1:
        return b
    if kind == "fade":
        return Image.blend(a, b, p)
    out = Image.new("RGB", (SCR_W, SCR_H))
    out.paste(a, (int(-SCR_W * p), 0))
    out.paste(b, (int(SCR_W * (1 - p)), 0))
    return out


def feature_scene(t):
    first, last = S["plan"][0], S["community"][1]
    idx = max(i for i, n in enumerate(ORDER) if S[n][0] <= t + 1e-9)
    name = ORDER[idx]
    a, b = S[name]
    c = cream_bg(t)
    acc = ACCENT[name]
    ab = accent_blob(acc)
    paste(c, ab, W / 2 - ab.width / 2 + 160 * math.sin(t * 0.5), 1050 - ab.height / 2 + 80 * math.cos(t * 0.4))
    # Screen: slide horizontally from the previous scene's last screen at each boundary.
    scr = screen_for(name, t)
    if idx > 0:
        p = prog(t, a - 0.05, a + 0.45)
        if p < 1:
            prev = screen_for(ORDER[idx - 1], a - 0.01)
            q = in_out_cubic(p)
            out = Image.new("RGB", (SCR_W, SCR_H))
            out.paste(prev, (int(-SCR_W * q), 0))
            out.paste(scr, (int(SCR_W * (1 - q)), 0))
            scr = out
    # Phone enters from below on the drop and leaves at the end.
    enter = out_back(prog(t, first, first + 0.9), 1.2)
    leave = in_out_cubic(prog(t, last - 0.6, last))
    y_off = (1 - enter) * 1400 + leave * 1500
    py = draw_phone(c, scr, t, y_off)
    eyebrow, lines = FEATURES[name]
    headline(c, t, a + 0.05, b, eyebrow, lines, eyebrow_color=acc, accent=acc)

    # Scene-specific overlays.
    if name == "plan":
        ripple(c, *screen_point(242, 925, py), t, EV["plan_tap"], acc)
        im, sh, pad = callout("plan", (40, 215, 1040, 1150))
        float_card(c, im, sh, pad, W / 2, 1330, t, EV["plan_callout"], b)
    elif name == "bill":
        ripple(c, *screen_point(540, 2237, py), t, EV["bill_tap"], acc)
        im, sh, pad = callout("bill2", (40, 255, 1040, 1650))
        float_card(c, im, sh, pad, W / 2, 1380, t, EV["bill_callout"], b)
    elif name == "pay":
        ripple(c, *screen_point(540, 2090, py), t, EV["pay_tap"], acc)
        im, sh, pad = callout("success", (16, 340, 1064, 925), width=880)
        float_card(c, im, sh, pad, W / 2, 1330, t, EV["pay_confetti"] + 0.1, b)
        confetti(c, t, EV["pay_confetti"])
    elif name == "confirm":
        ripple(c, *screen_point(540, 2080, py), t, EV["confirm_tap"], acc)
        pill(c, t, EV["confirm_pill"], b, "Confirmed  ·  NPR 600 received")
    elif name == "paid":
        im, sh, pad = callout("paidstatus", (40, 1040, 1040, 1570))
        float_card(c, im, sh, pad, W / 2, 1360, t, EV["paid_callout"], b)
    elif name == "live":
        im, sh, pad = callout("notify", (38, 1898, 1042, 2112), width=900, radius=28)
        float_card(c, im, sh, pad, W / 2, 1250, t, EV["live_drop"], b, from_dy=-520)
    elif name == "chat":
        im, sh, pad = callout("seen", (0, 1460, 1080, 2330), width=860)
        float_card(c, im, sh, pad, W / 2, 1370, t, EV["chat_callout"], b)
    elif name == "community":
        im, sh, pad = callout("community", (40, 378, 1040, 990))
        float_card(c, im, sh, pad, W / 2, 1300, t, EV["community_callout"], b)
        plus_ones(c, t)
    return c


def pill(c, t, t0, t_out, text):
    p = prog(t, t0, t0 + 0.5)
    if p <= 0:
        return
    q = prog(t, t_out - 0.3, t_out)
    f = font(F_BODY, 46)
    tw = f.getlength(text)
    w, h = int(tw + 150), 112
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w - 1, h - 1), h // 2, fill=GREEN + (255,))
    d.ellipse((22, 22, 90, 90), fill=(255, 255, 255, 255))
    d.line([(38, 57), (52, 70), (75, 42)], fill=GREEN + (255,), width=8, joint="curve")
    d.text((112, 28), text, font=f, fill=(255, 255, 255))
    s = lerp(0.6, 1, out_back(p, 2.4))
    im2 = im.resize((int(w * s), int(h * s)), Image.BILINEAR)
    sh, pad = shadow_sprite(im2.width, im2.height, im2.height // 2, blur=26, alpha=90)
    x, y = W / 2 - im2.width / 2, 1360 - im2.height / 2
    paste(c, sh, x - pad, y - pad + 14, clamp(p * 3) * (1 - q))
    paste(c, im2, x, y, clamp(p * 3) * (1 - q))


def plus_ones(c, t):
    for i, t0 in enumerate(EV["community_plus"]):
        p = prog(t, t0, t0 + 1.4)
        if p <= 0 or p >= 1:
            continue
        im = text_img("+1 support", F_BODY, 40, (255, 255, 255))
        bg = Image.new("RGBA", (im.width + 30, im.height + 6), (0, 0, 0, 0))
        ImageDraw.Draw(bg).rounded_rectangle((0, 0, bg.width - 1, bg.height - 1), bg.height // 2, fill=[PINK, VIOLET, CORAL, BLUE, GREEN][i] + (255,))
        bg.alpha_composite(im, (15, 3))
        x = [250, 690, 420, 780, 300][i]
        y = 1640 - 520 * out_cubic(p)
        paste(c, bg, x - bg.width / 2 + math.sin(p * 6 + i) * 18, y, (1 - prog(p, 0.6, 1)) * clamp(p * 5))


OUTRO_ROWS = ["Plan together", "Split bills fairly", "Know who has paid", "Chat & community"]


def scene_outro(t):
    a, b = S["outro"]
    c = BG_TEAL.copy()
    # Logo lockup.
    p = prog(t, EV["outro_logo"], EV["outro_logo"] + 0.9)
    if p > 0:
        s = out_elastic(p)
        h = int(250 * max(s, 0.01))
        sym = SYMBOL.resize((max(1, int(SYMBOL.width * h / SYMBOL.height)), max(1, h)), Image.LANCZOS)
        paste(c, sym, W / 2 - sym.width / 2, 470 - sym.height / 2, clamp(p * 4))
    wm = text_img("Jhamgat", F_DISPLAY, 150, CREAM)
    p = out_back(prog(t, EV["outro_logo"] + 0.35, EV["outro_logo"] + 0.9), 1.6)
    paste(c, wm, (W - wm.width) / 2, 640 + (1 - p) * 40, clamp(p))
    tg = text_img("Split Bills & Plan", F_BODY, 54, MINT, tracking=2)
    p = out_cubic(prog(t, EV["outro_logo"] + 0.7, EV["outro_logo"] + 1.2))
    paste(c, tg, (W - tg.width) / 2, 845 + (1 - p) * 20, p)
    # Feature checklist.
    for i, row in enumerate(OUTRO_ROWS):
        t0 = EV["outro_rows"][i]
        p = out_back(prog(t, t0, t0 + 0.45), 1.8)
        if p <= 0:
            continue
        y = 1030 + i * 96
        ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        cx = 300
        r = 30 * clamp(p)
        rc = [VIOLET, CORAL, GREEN, PINK][i]
        d.ellipse((cx - r, y + 34 - r, cx + r, y + 34 + r), fill=rc + (255,))
        if p > 0.6:
            d.line([(cx - 13, y + 35), (cx - 3, y + 45), (cx + 15, y + 23)], fill=(255, 255, 255, 255), width=7, joint="curve")
        c.alpha_composite(ov)
        im = text_img(row, F_BODY, 52, CREAM)
        paste(c, im, cx + 50 + (1 - clamp(p)) * 30, y + 2, clamp(p))
    pr = text_img("Never moves your money.", F_DISPLAY, 66, CREAM)
    pr2 = text_img("Just keeps it fair.", F_DISPLAY, 66, (255, 214, 0))
    p = out_cubic(prog(t, EV["outro_promise"], EV["outro_promise"] + 0.6))
    paste(c, pr, (W - pr.width) / 2, 1440 + (1 - p) * 30, p)
    p2 = out_cubic(prog(t, EV["outro_promise"] + 0.25, EV["outro_promise"] + 0.85))
    paste(c, pr2, (W - pr2.width) / 2, 1520 + (1 - p2) * 30, p2)
    # "Coming soon on Android" pill.
    p = prog(t, EV["outro_badge"], EV["outro_badge"] + 0.5)
    if p > 0:
        txt = text_img("Coming soon on Android", F_BODY, 44, TEAL_DARK)
        w, h = txt.width + 60, 104
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(im).rounded_rectangle((0, 0, w - 1, h - 1), h // 2, fill=CREAM + (255,))
        im.alpha_composite(txt, (30, (h - txt.height) // 2))
        s = lerp(0.7, 1, out_back(p, 2.2))
        im2 = im.resize((int(w * s), int(h * s)), Image.BILINEAR)
        shine = prog(t, EV["outro_badge"] + 0.6, EV["outro_badge"] + 1.4)
        if 0 < shine < 1:  # light sweep across the pill
            sw = Image.new("RGBA", im2.size, (0, 0, 0, 0))
            sx = -120 + (im2.width + 240) * shine
            ImageDraw.Draw(sw).polygon([(sx, 0), (sx + 60, 0), (sx + 10, im2.height), (sx - 50, im2.height)], fill=(255, 255, 255, 120))
            sw.putalpha(ImageChops.multiply(sw.getchannel("A"), im2.getchannel("A")))
            im2.alpha_composite(sw)
        paste(c, im2, W / 2 - im2.width / 2, 1680 - im2.height / 2, clamp(p * 3))
    return c


def frame(t):
    if t < S["problem"][0]:
        c = scene_intro(t)
        # Dark wipe into the problem.
        if t > S["problem"][0] - 0.4:
            circle_wipe(c, scene_problem(t + 0.0001), W / 2, H / 2, prog(t, S["problem"][0] - 0.4, S["problem"][0]))
        return c
    if t < S["plan"][0]:
        c = scene_problem(t)
        p = prog(t, S["plan"][0] - 0.45, S["plan"][0])
        if p > 0:
            circle_wipe(c, cream_bg(t), W / 2, H / 2, p)
        return c
    if t < S["outro"][0]:
        c = feature_scene(t)
        p = prog(t, S["outro"][0] - 0.5, S["outro"][0] + 0.1)
        if p > 0:
            circle_wipe(c, BG_TEAL, W / 2, 1400, p)
        return c
    c = scene_outro(t)
    fade_out = prog(t, DURATION - 0.6, DURATION)
    if fade_out > 0:
        black = Image.new("RGBA", (W, H), (1, 30, 29, int(255 * fade_out)))
        c.alpha_composite(black)
    return c


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "film_silent.mp4")
    only = sys.argv[2:]  # optional list of times to render as PNG stills for review
    if only:
        for s in only:
            frame(float(s)).convert("RGB").save(os.path.join(HERE, f"still_{float(s):05.2f}.png"))
        return
    n = int(DURATION * FPS)
    ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
                           "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out],
                          stdin=subprocess.PIPE)
    for i in range(n):
        t = i / FPS
        ff.stdin.write(frame(t).convert("RGB").tobytes())
        if i % 150 == 0:
            print(f"frame {i}/{n}", file=sys.stderr)
    ff.stdin.close()
    ff.wait()
    print("wrote", out)


if __name__ == "__main__":
    main()
