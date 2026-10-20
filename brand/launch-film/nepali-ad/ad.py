"""Jhamgat Nepali advertisement (vertical, ~37 s): real people (Pexels stock) + app + Nepali captions.

    python ad.py audio            -> ad_soundtrack.wav
    python ad.py stills 1.0 9.5   -> review frames
    python ad.py video            -> ad_silent.mp4
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
FILM = os.path.join(HERE, "..")  # the launch film (render.py, audio.py, shots/)
sys.path.insert(0, FILM)
os.chdir(FILM)  # render.py loads its shots relative to its own folder
import render as R  # noqa: E402  (phone, callouts, easing, backgrounds)
from render import clamp, in_out_cubic, lerp, out_back, out_cubic, out_elastic, prog  # noqa: E402

os.chdir(HERE)
import deva  # noqa: E402


def fit(im, max_w=960):
    """Scale a text image down so it never runs into the frame edges."""
    if im.width <= max_w:
        return im
    k = max_w / im.width
    return im.resize((max_w, int(im.height * k)), Image.LANCZOS)

W, H, FPS = 1080, 1920, 30
BPM = 108
BEAT = 60 / BPM
BAR = 4 * BEAT


def b(n):
    return n * BAR


# ---------------------------------------------------------------- timeline
STOCK = [  # clip, start bar, caption line 1, line 2
    ("c1", 0, "साथीहरूसँग बाहिर जाने प्लान?", None),
    ("c2", 1, "मोमो, ट्रिप, फुटसल...", None),
    ("c3", 2, "खाना मिठो,", "साँझ रमाइलो।"),
    ("c4", 3, "तर बिल आएपछि...", None),
    ("c5", 4, None, None),  # chat bubbles
    ("c6", 11, "अब घुम्नुहोस्...", None),
    ("c7", 12, "हिसाबको चिन्ता", "Jhamgat लाई।"),
]
BUBBLES = [("कसले तिर्यो?", -1), ("मेरो कति भयो?", 1), ("पछि दिन्छु है...", -1)]
REVEAL = (b(5), b(6))
FEATURES = [  # name, bar, line1, line2, screen(s)
    ("plan", 6, "प्लान बनाउनुहोस्,", "सबैले जवाफ दिन्छन्।"),
    ("bill", 7, "बिल थप्नुहोस्,", "दुई स्टेपमै बाँडफाँड।"),
    ("pay", 8, "QR स्क्यान गरेर तिर्नुहोस्,", "साथीले पुष्टि गर्छ।"),
    ("paid", 9, "कसले तिर्यो,", "सधैं स्पष्ट।"),
    ("chat", 10, "कसले म्यासेज हेर्यो,", "त्यो पनि थाहा।"),
]
END = (b(13), b(16))
DURATION = b(16) + 1.2

EV = {
    "bill_arrives": b(3),
    "bubbles": [b(4) + 0.35 + i * 0.55 for i in range(3)],
    "logo": b(5) + 0.25,
    "drop": b(6),
    "plan_tap": b(6) + 0.9,
    "bill_callout": b(7) + 0.7,
    "pay_tap": b(8) + 0.6,
    "pay_switch": b(8) + 0.85,
    "pay_confetti": b(8) + 1.05,
    "paid_callout": b(9) + 0.6,
    "chat_switch": b(10) + 0.7,
    "end_logo": b(13) + 0.3,
    "end_promise": b(13) + 2.4,
    "end_badge": b(13) + 3.6,
}

# ---------------------------------------------------------------- stock clips


class Clip:
    """Sequential reader for a prepared 1188x2112@30 clip (no seeking during the full render)."""

    def __init__(self, name):
        self.path = os.path.join(HERE, "clips", name + ".mp4")
        self.proc, self.idx, self.last = None, -1, None

    def frame(self, i):
        if self.proc is None or i < self.idx:
            if self.proc:
                self.proc.kill()
            self.proc = subprocess.Popen(["ffmpeg", "-v", "quiet", "-i", self.path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                                         stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            self.idx = -1
        size = 1188 * 2112 * 3
        while self.idx < i:
            data = self.proc.stdout.read(size)
            if len(data) < size:
                break
            self.last = Image.frombytes("RGB", (1188, 2112), data)
            self.idx += 1
        return self.last


CLIPS = {}


def stock_frame(name, lt):
    """Clip frame at local time lt with a slow push-in (Ken Burns)."""
    c = CLIPS.setdefault(name, Clip(name))
    im = c.frame(int(lt * FPS))
    z = lerp(1.0, 1.1, out_cubic(clamp(lt / (BAR + 0.4))))  # 1188 -> 1080 crop window
    cw, ch = int(1188 / z), int(2112 / z)
    x0, y0 = (1188 - cw) // 2, (2112 - ch) // 2
    return im.crop((x0, y0, x0 + cw, y0 + ch)).resize((W, H), Image.BILINEAR).convert("RGBA")


BOTTOM_SHADE = Image.new("RGBA", (W, H), (0, 0, 0, 0))
_g = np.zeros((H, W, 4), np.uint8)
_a = np.clip((np.arange(H) - H * 0.45) / (H * 0.55), 0, 1) ** 1.6 * 205
_g[..., 3] = _a[:, None].astype(np.uint8)
_g[..., :3] = (2, 28, 27)
BOTTOM_SHADE = Image.fromarray(_g, "RGBA")


def caption(c, t, t0, t1, l1, l2):
    out = prog(t, t1 - 0.25, t1)
    for k, line in enumerate((l1, l2)):
        if not line:
            continue
        im = fit(deva.text_img(line, 92, (255, 255, 255) if k == 0 else (255, 214, 0), shadow=True))
        p = out_back(prog(t, t0 + 0.15 + k * 0.22, t0 + 0.6 + k * 0.22), 1.6)
        y = 1460 + k * 125 + (1 - clamp(p)) * 70
        R.paste(c, im, (W - im.width) / 2, y, clamp(p * 2) * (1 - out))


def bubble(text, side):
    key = ("adbubble", text)
    if key in R._txt:
        return R._txt[key]
    t_im = deva.text_img(text, 66, R.INK)
    w, h = t_im.width + 40, t_im.height + 16
    im = Image.new("RGBA", (w + 40, h + 50), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    fill = (255, 255, 255, 245) if side < 0 else (210, 244, 230, 245)
    d.rounded_rectangle((20, 10, 20 + w, 10 + h), 48, fill=fill)
    tx = 20 + 50 if side < 0 else 20 + w - 50
    d.polygon([(tx - 18, 10 + h - 4), (tx + 18, 10 + h - 4), (tx + (-30 if side < 0 else 30), 10 + h + 30)], fill=fill)
    im.alpha_composite(t_im, (40, 18))
    R._txt[key] = im
    return im


def scene_stock(t):
    idx = max(i for i, s in enumerate(STOCK) if b(s[1]) <= t + 1e-9)
    name, bar, l1, l2 = STOCK[idx]
    t0, t1 = b(bar), b(bar + 1)
    lt = t - t0
    c = stock_frame(name, lt)
    # Beat-cut punch: a short zoom settle + white flash on each cut.
    punch = 1 - out_cubic(prog(lt, 0, 0.28))
    if punch > 0.01 and bar not in (0,):
        s = 1 + 0.06 * punch
        cw, ch = int(W / s), int(H / s)
        c = c.crop(((W - cw) // 2, (H - ch) // 2, (W - cw) // 2 + cw, (H - ch) // 2 + ch)).resize((W, H), Image.BILINEAR)
        flash = Image.new("RGBA", (W, H), (255, 255, 255, int(110 * punch ** 2)))
        c.alpha_composite(flash)
    c.alpha_composite(BOTTOM_SHADE)
    if name == "c5":
        for i, (text, side) in enumerate(BUBBLES):
            tb = EV["bubbles"][i]
            p = prog(t, tb, tb + 0.4)
            if p <= 0:
                continue
            im = bubble(text, side)
            s = out_back(p, 2.6)
            if abs(s - 1) > 0.01:
                im = im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.BILINEAR)
            shake = math.sin((t - tb) * 32) * 7 * (1 - prog(t, tb, tb + 0.7))
            x = (70 if side < 0 else W - 70 - im.width) + shake
            R.paste(c, im, x, 1180 + i * 205 - im.height / 2, clamp(p * 3))
    else:
        caption(c, t, t0, t1 + (0.25 if bar in (11,) else 0), l1, l2)
    if bar == 0:  # open from black
        a = 1 - prog(t, 0, 0.5)
        if a > 0:
            c.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * a))))
    return c


def scene_reveal(t):
    a, e = REVEAL
    c = R.BG_TEAL.copy()
    cy = 760
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for k in range(3):
        p = prog(t, EV["logo"] + k * 0.1, EV["logo"] + 1.0 + k * 0.1)
        if 0 < p < 1:
            r = 150 + 480 * out_cubic(p)
            d.ellipse((W / 2 - r, cy - r, W / 2 + r, cy + r), outline=R.MINT + (int(170 * (1 - p)),), width=int(10 * (1 - p)) + 2)
    c.alpha_composite(ov)
    p = prog(t, EV["logo"] - 0.15, EV["logo"] + 0.7)
    if p > 0:
        h = int(380 * max(out_elastic(p), 0.01))
        sym = R.SYMBOL.resize((max(1, int(R.SYMBOL.width * h / R.SYMBOL.height)), max(1, h)), Image.LANCZOS)
        R.paste(c, sym, W / 2 - sym.width / 2, cy - sym.height / 2, clamp(p * 4))
    l1 = deva.text_img("अब Jhamgat छ।", 120, R.CREAM)
    p = out_back(prog(t, EV["logo"] + 0.45, EV["logo"] + 0.95), 1.8)
    R.paste(c, l1, (W - l1.width) / 2, 1010 + (1 - clamp(p)) * 60, clamp(p * 2))
    l2 = deva.text_img("बिल बाँडौं, योजना बनाऔं", 70, R.MINT)
    p = out_cubic(prog(t, EV["logo"] + 0.9, EV["logo"] + 1.4))
    R.paste(c, l2, (W - l2.width) / 2, 1200 + (1 - p) * 30, p)
    return c


def headline_np(c, t, t_in, t_out, l1, l2, accent=R.TEAL):
    out = out_cubic(prog(t, t_out - 0.25, t_out))
    for k, line in enumerate((l1, l2)):
        im = fit(deva.text_img(line, 84, R.INK if k == 0 else accent))
        p = out_back(prog(t, t_in + 0.08 + k * 0.15, t_in + 0.5 + k * 0.15), 1.5)
        R.paste(c, im, (W - im.width) / 2, 215 + k * 115 + (1 - clamp(p)) * 50 - out * 50, clamp(p * 2) * (1 - out))


def feature_screen(name, t):
    if name == "plan":
        return R.screen("plan")
    if name == "bill":
        return R.screen("bill2")
    if name == "pay":
        return R.switch(R.screen("pay"), R.screen("success"), t, EV["pay_switch"], "slide")
    if name == "paid":
        return R.screen("paidstatus")
    return R.switch(R.screen("chat"), R.screen("seen"), t, EV["chat_switch"], "fade")


def scene_features(t):
    idx = max(i for i, f in enumerate(FEATURES) if b(f[1]) <= t + 1e-9)
    name, bar, l1, l2 = FEATURES[idx]
    a, e = b(bar), b(bar + 1)
    c = R.cream_bg(t)
    acc = R.ACCENT[name]
    ab = R.accent_blob(acc)
    R.paste(c, ab, W / 2 - ab.width / 2 + 160 * math.sin(t * 0.5), 1050 - ab.height / 2 + 80 * math.cos(t * 0.4))
    scr = feature_screen(name, t)
    if idx > 0:
        p = prog(t, a - 0.05, a + 0.35)
        if p < 1:
            prev = feature_screen(FEATURES[idx - 1][0], a - 0.01)
            q = in_out_cubic(p)
            out = Image.new("RGB", (R.SCR_W, R.SCR_H))
            out.paste(prev, (int(-R.SCR_W * q), 0))
            out.paste(scr, (int(R.SCR_W * (1 - q)), 0))
            scr = out
    first, last = b(6), b(11)
    enter = out_back(prog(t, first, first + 0.7), 1.2)
    leave = in_out_cubic(prog(t, last - 0.45, last))
    py = R.draw_phone(c, scr, t, (1 - enter) * 1400 + leave * 1500)
    headline_np(c, t, a, e, l1, l2, acc)
    if name == "plan":
        R.ripple(c, *R.screen_point(242, 925, py), t, EV["plan_tap"], acc)
        im, sh, pad = R.callout("plan", (40, 215, 1040, 1150))
        R.float_card(c, im, sh, pad, W / 2, 1330, t, EV["plan_tap"] + 0.3, e)
    elif name == "bill":
        im, sh, pad = R.callout("bill2", (40, 255, 1040, 1650))
        R.float_card(c, im, sh, pad, W / 2, 1380, t, EV["bill_callout"], e)
    elif name == "pay":
        R.ripple(c, *R.screen_point(540, 2090, py), t, EV["pay_tap"], acc)
        im, sh, pad = R.callout("success", (16, 340, 1064, 925), width=880)
        R.float_card(c, im, sh, pad, W / 2, 1330, t, EV["pay_confetti"] + 0.05, e)
        R.confetti(c, t, EV["pay_confetti"])
    elif name == "paid":
        im, sh, pad = R.callout("paidstatus", (40, 1040, 1040, 1570))
        R.float_card(c, im, sh, pad, W / 2, 1360, t, EV["paid_callout"], e)
    elif name == "chat":
        im, sh, pad = R.callout("seen", (0, 1460, 1080, 2330), width=860)
        R.float_card(c, im, sh, pad, W / 2, 1370, t, EV["chat_switch"] + 0.35, e)
    return c


def scene_end(t):
    c = R.BG_TEAL.copy()
    p = prog(t, EV["end_logo"], EV["end_logo"] + 0.9)
    if p > 0:
        h = int(240 * max(out_elastic(p), 0.01))
        sym = R.SYMBOL.resize((max(1, int(R.SYMBOL.width * h / R.SYMBOL.height)), max(1, h)), Image.LANCZOS)
        R.paste(c, sym, W / 2 - sym.width / 2, 520 - sym.height / 2, clamp(p * 4))
    wm = R.text_img("Jhamgat", R.F_DISPLAY, 150, R.CREAM)
    p = out_back(prog(t, EV["end_logo"] + 0.3, EV["end_logo"] + 0.85), 1.6)
    R.paste(c, wm, (W - wm.width) / 2, 690 + (1 - clamp(p)) * 40, clamp(p))
    tg = deva.text_img("बिल बाँडौं, योजना बनाऔं", 72, R.MINT)
    p = out_cubic(prog(t, EV["end_logo"] + 0.7, EV["end_logo"] + 1.2))
    R.paste(c, tg, (W - tg.width) / 2, 900 + (1 - p) * 20, p)
    for k, line in enumerate(("हामी तपाईंको पैसा छुँदैनौं,", "हिसाब मात्र मिलाउँछौं।")):
        im = deva.text_img(line, 70, R.CREAM if k == 0 else (255, 214, 0))
        p = out_cubic(prog(t, EV["end_promise"] + k * 0.25, EV["end_promise"] + 0.6 + k * 0.25))
        R.paste(c, im, (W - im.width) / 2, 1180 + k * 100 + (1 - p) * 30, p)
    p = prog(t, EV["end_badge"], EV["end_badge"] + 0.5)
    if p > 0:
        txt = deva.text_img("चाँडै Android मा", 56, R.TEAL_DARK)
        w, h = txt.width + 40, 120
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(im).rounded_rectangle((0, 0, w - 1, h - 1), h // 2, fill=R.CREAM + (255,))
        im.alpha_composite(txt, (20, (h - txt.height) // 2))
        s = lerp(0.7, 1, out_back(p, 2.2))
        im2 = im.resize((int(w * s), int(h * s)), Image.BILINEAR)
        R.paste(c, im2, W / 2 - im2.width / 2, 1560 - im2.height / 2, clamp(p * 3))
    fade = prog(t, DURATION - 0.5, DURATION)
    if fade > 0:
        c.alpha_composite(Image.new("RGBA", (W, H), (1, 30, 29, int(255 * fade))))
    return c


def frame(t):
    if t < REVEAL[0]:
        c = scene_stock(t)
        p = prog(t, REVEAL[0] - 0.35, REVEAL[0])
        if p > 0:
            R.circle_wipe(c, R.BG_TEAL, W / 2, 760, p)
        return c
    if t < b(6):
        c = scene_reveal(t)
        p = prog(t, b(6) - 0.4, b(6))
        if p > 0:
            R.circle_wipe(c, R.cream_bg(t), W / 2, H / 2, p)
        return c
    if t < b(11):
        return scene_features(t)
    if t < END[0]:
        return scene_stock(t)
    c = scene_end(t)
    return c


# ---------------------------------------------------------------- soundtrack

def make_audio():
    src = open(os.path.join(FILM, "audio.py")).read()
    head = src.split("# ------------------------------------------------------------------ music")[0]
    head = head.replace("from timeline import BAR, BEAT, DURATION, EV, MUSIC_END, S", "")
    ns = {"DURATION": DURATION, "__name__": "adaudio"}
    exec(head, ns)  # instruments + helpers; uses ns globals L, R, N
    SR = ns["SR"]
    N = int(SR * (DURATION + 0.6))
    ns["N"], ns["L"], ns["R"] = N, np.zeros(N), np.zeros(N)
    add, pad_note, pluck, bass, kick, clap, hat = (ns[k] for k in ("add", "pad_note", "pluck", "bass", "kick", "clap", "hat"))
    whoosh, riser, impact, bell, pop, tap, chime = (ns[k] for k in ("whoosh", "riser", "impact", "bell", "pop", "tap", "chime"))
    tt = ns["tt"]
    prog_ = [([62, 66, 69, 74], 38), ([61, 64, 69, 73], 45), ([62, 66, 71, 74], 47), ([62, 67, 71, 74], 43)]
    tension = [([62, 65, 69, 74], 38), ([62, 65, 70, 74], 46)]  # D minor-ish for "who paid?"
    for bar in range(16):
        t0 = b(bar)
        story = bar < 3 or 11 <= bar < 13
        groove = 6 <= bar < 13
        if bar in (3, 4):
            chord, root = tension[bar - 3]
        else:
            chord, root = prog_[bar % 4]
        for m in chord:
            add(pad_note(m, BAR + 0.7, 0.5 if bar in (3, 4) else 1.0), t0, 0.6, pan=(m % 5 - 2) * 0.15)
        if story or groove or bar >= 13:
            pattern = [0, 1, 2, 3, 2, 1, 2, 3]
            for i in range(8):
                s = pluck(chord[pattern[i]] + 12)
                g = 0.3 if bar < 13 else 0.24
                add(s, t0 + i * BEAT / 2, g, pan=-0.35 if i % 2 else 0.35)
                add(s, t0 + i * BEAT / 2 + 0.75 * BEAT, g * 0.25, pan=0.35 if i % 2 else -0.35)
        if story or groove:
            light = story and not groove
            for i in range(8):
                add(bass(root, BEAT / 2), t0 + i * BEAT / 2, (0.24 if i % 2 else 0.17) * (0.8 if light else 1))
            for beat in range(4):
                add(kick(), t0 + beat * BEAT, 0.5 if light else 0.72)
                if beat in (1, 3):
                    add(clap(), t0 + beat * BEAT, 0.3 if light else 0.42)
                add(hat(), t0 + beat * BEAT + BEAT / 2, 0.14, pan=0.3)
                if not light:
                    add(hat(), t0 + beat * BEAT + BEAT / 4, 0.05, pan=-0.2)
        if bar == 4:  # ticking clock under "who paid?"
            for i in range(8):
                add(tap() * 0.5, t0 + i * BEAT / 2, 0.35, pan=0.2 if i % 2 else -0.2)
    # "Record stop" when the bill arrives.
    t = tt(0.6)
    f = 320 * np.exp(-t / 0.18) + 60
    add(np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.3) * 0.6, EV["bill_arrives"], 0.6)
    for i, tb in enumerate(EV["bubbles"]):
        add(pop(), tb, 0.6, pan=-0.5 if i % 2 == 0 else 0.5)
    for k in range(1, 7):  # beat-cut whooshes between stock clips
        if k in (5, 6):
            continue
        add(whoosh(0.35, True), b(k) - 0.15, 0.3, pan=0.4)
    add(riser(1.6), REVEAL[0] - 1.4, 0.6)
    add(impact(), EV["logo"], 0.7)
    chime(EV["logo"] + 0.45, (86, 90, 93), 0.06, 0.28)
    add(riser(1.2), b(6) - 1.2, 0.5)
    add(impact() * 0.7, EV["drop"], 0.55)
    for k in range(7, 11):
        add(whoosh(0.4, True), b(k) - 0.2, 0.35, pan=0.6)
    add(tap(), EV["plan_tap"], 0.55)
    add(pop(), EV["plan_tap"] + 0.3, 0.4)
    add(pop(), EV["bill_callout"], 0.4)
    add(tap(), EV["pay_tap"], 0.55)
    chime(EV["pay_confetti"], (74, 78, 81, 86, 90), 0.055, 0.45)
    add(pop(), EV["paid_callout"], 0.4)
    add(pop(), EV["chat_switch"] + 0.35, 0.4)
    add(whoosh(0.6, True), b(11) - 0.3, 0.45)
    add(whoosh(0.8, False), END[0] - 0.3, 0.5)
    add(impact() * 0.55, EV["end_logo"], 0.45)
    chime(EV["end_badge"], (74, 78, 81, 86, 90, 93), 0.08, 0.5)
    Ls, Rs = ns["L"], ns["R"]
    end = int((DURATION + 0.3) * SR)
    fl = int(0.9 * SR)
    Ls[end:] = 0
    Rs[end:] = 0
    Ls[end - fl:end] *= np.linspace(1, 0, fl)
    Rs[end - fl:end] *= np.linspace(1, 0, fl)
    peak = max(np.abs(Ls).max(), np.abs(Rs).max())
    Ls, Rs = np.tanh(Ls / peak * 1.4), np.tanh(Rs / peak * 1.4)
    peak = max(np.abs(Ls).max(), np.abs(Rs).max())
    Ls, Rs = Ls / peak * 0.89, Rs / peak * 0.89
    out = np.empty(2 * N, dtype=np.int16)
    out[0::2] = (Ls * 32767).astype(np.int16)
    out[1::2] = (Rs * 32767).astype(np.int16)
    with wave.open(os.path.join(HERE, "ad_soundtrack.wav"), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(out.tobytes())
    print("ad_soundtrack.wav", round(N / SR, 1), "s")


def main():
    cmd = sys.argv[1]
    if cmd == "audio":
        make_audio()
    elif cmd == "stills":
        for s in sys.argv[2:]:
            CLIPS.clear()
            frame(float(s)).convert("RGB").save(os.path.join(HERE, f"ad_still_{float(s):05.2f}.png"))
    else:
        out = os.path.join(HERE, "ad_silent.mp4")
        n = int(DURATION * FPS)
        ff = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-",
                               "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
        for i in range(n):
            ff.stdin.write(frame(i / FPS).convert("RGB").tobytes())
            if i % 150 == 0:
                print(f"frame {i}/{n}", file=sys.stderr)
        ff.stdin.close()
        ff.wait()
        print("wrote", out)


if __name__ == "__main__":
    main()
