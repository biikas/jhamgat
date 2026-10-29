"""Bill scan ad: 1080x1920 @30fps vertical (Home feed, Reels, TikTok), real app screens in a phone.

Nepali captions with English underneath, the soothing Nepali-style score from the My Money film (synthesized,
no licences). Run: python3 render.py  ->  build/Jhamgat-Bill-Scan-ad.mp4   (FRAMES=120 renders one still)
"""
import math
import os
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(BRAND, "launch-film", "nepali-ad"))
sys.path.insert(0, os.path.join(BRAND, "my-money-film"))
import deva  # noqa: E402  (HarfBuzz-shaped Devanagari)
import music_ne  # noqa: E402

W, H, FPS = 1080, 1920, 30
SHOTS = os.path.join(HERE, "shots")
BUILD = os.path.join(HERE, "build")
F_DISPLAY = f"{BRAND}/fonts/Fredoka-JhamgatWordmark.ttf"
AVENIR = "/System/Library/Fonts/Avenir Next.ttc"
TEAL, TEAL_DEEP, MINT, CREAM = (8, 104, 93), (2, 66, 65), (139, 234, 196), (252, 247, 239)
INK, INK2 = (17, 24, 39), (91, 100, 117)
ORANGE, BLUE, PURPLE = (255, 107, 61), (47, 107, 255), (122, 90, 248)

# (kicker, title, [(Nepali, English)], shots, seconds, accent)
SCENES = [
    ("hook", "Who had what?", [("बिल आयो… अब कसले कति तिर्ने?", "The bill's here… who pays how much?")], ["bill_photo"], 4.2, ORANGE),
    ("SCAN THE BILL", "Just take a photo", [("बिलको फोटो खिच्नुहोस्।", "Take a photo of the bill.")], ["01_add_bill"], 4.0, TEAL),
    ("READS EVERY ITEM", "Items in seconds", [("झमगटले हरेक आइटम र मूल्य पढ्छ।", "Jhamgat reads every item and price.")], ["02_items"], 4.4, BLUE),
    ("TAP WHO HAD WHAT", "Fair to the paisa", [("कसले के खायो, अनुहार थिच्नुहोस्।", "Tap who had each item."),
                                                ("VAT र सेवा शुल्क पनि ठीक ठीक बाँडिन्छ।", "VAT and service charge are shared fairly.")],
     ["03_who_pays"], 6.4, PURPLE),
    ("ONE TAP", "Bill added", [("एक थिचाइमा बिल थपियो, सबैलाई थाहा भयो।", "One tap and everyone knows their share.")],
     ["04_whos_in", "05_saved"], 4.8, ORANGE),
    ("MY MONEY", "Your own shopping too", [("आफ्नो किनमेलको बिल पनि स्क्यान गर्नुहोस्।", "Scan your own shop bills too."),
                                          ("आफ्नो सामान मात्र छान्नुहोस्, खर्च आफैं भरिन्छ।", "Keep only your items; the expense fills in.")],
     ["06_mymoney_scan", "07_mymoney_filled"], 6.4, TEAL),
    ("outro", "", [], [], 5.0, TEAL),
]
timeline, _t = [], 0.0
for sc in SCENES:
    timeline.append((sc, _t, _t + sc[4]))
    _t += sc[4]
TOTAL = _t
NFRAMES = int(TOTAL * FPS)

_fonts = {}


def font(kind, size):
    if (kind, size) not in _fonts:
        _fonts[(kind, size)] = ImageFont.truetype(F_DISPLAY, size) if kind == "display" else \
            ImageFont.truetype(AVENIR, size, index={"bold": 0, "demi": 2, "medium": 5}[kind])
    return _fonts[(kind, size)]


def ease(x):
    x = max(0.0, min(1.0, x))
    return 1 - (1 - x) ** 3


def paste(base, layer, xy, alpha=1.0):
    if alpha <= 0:
        return
    if alpha < 1:
        layer = layer.copy()
        layer.putalpha(layer.getchannel("A").point(lambda v: int(v * alpha)))
    base.alpha_composite(layer, (int(xy[0]), int(xy[1])))


def background():
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array((238, 248, 245)), np.array((250, 252, 255))
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8")).convert("RGBA")
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((-320, 1250, 520, 2090), fill=(8, 104, 93, 20))
    d.ellipse((680, -260, 1400, 460), fill=(139, 234, 196, 40))
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((58, 58), Image.LANCZOS)
    img.paste(logo, (72, 110), logo)
    d.text((144, 112), "Jhamgat", font=font("display", 38), fill=INK)
    d.rounded_rectangle((344, 118, 554, 160), radius=21, fill=TEAL)
    d.text((449, 139), "Scan the bill", font=font("bold", 21), fill="white", anchor="mm")
    return img


BG = background()
SCREEN_H = 1000
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 14
PHONE_W, PHONE_H = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
PHONE_X, PHONE_Y = (W - PHONE_W) // 2, 420
_phones = {}


def phone(shot):
    if shot in _phones:
        return _phones[shot]
    pad = 60
    img = Image.new("RGBA", (PHONE_W + 2 * pad, PHONE_H + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 20, pad + PHONE_W, pad + PHONE_H + 20), radius=64, fill=(10, 50, 45, 80))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(28)))
    ImageDraw.Draw(img).rounded_rectangle((pad, pad, pad + PHONE_W, pad + PHONE_H), radius=62, fill=(22, 24, 32, 255))
    scr = Image.open(os.path.join(SHOTS, shot + ".png")).convert("RGB").resize((SCREEN_W, SCREEN_H), Image.LANCZOS)
    mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN_W, SCREEN_H), radius=50, fill=255)
    img.paste(scr, (pad + BEZEL, pad + BEZEL), mask)
    _phones[shot] = (img, pad)
    return _phones[shot]


_bill = None


def bill_card():
    """The paper bill from the hook, as a slightly turned photo card."""
    global _bill
    if _bill is None:
        b = Image.open(os.path.join(SHOTS, "bill_photo.jpg")).convert("RGBA")
        b = b.resize((620, int(b.height * 620 / b.width)), Image.LANCZOS)
        pad = 50
        card = Image.new("RGBA", (b.width + 2 * pad, b.height + 2 * pad), (0, 0, 0, 0))
        sh = Image.new("RGBA", card.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rectangle((pad, pad + 18, pad + b.width, pad + b.height + 18), fill=(10, 50, 45, 90))
        card.alpha_composite(sh.filter(ImageFilter.GaussianBlur(24)))
        card.alpha_composite(b, (pad, pad))
        _bill = card
    return _bill


def wrap(text, f, width):
    words, lines, cur = text.split(), [], ""
    for w in words:
        test = (cur + " " + w).strip()
        if f.getlength(test) <= width:
            cur = test
        else:
            lines.append(cur)
            cur = w
    return lines + ([cur] if cur else [])


_titles = {}


def title_layer(i):
    if i not in _titles:
        kicker, title, _, _, _, color = SCENES[i]
        tf = font("display", 78)
        lines = wrap(title, tf, W - 144)
        img = Image.new("RGBA", (W, 60 + len(lines) * 90), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        if kicker != "hook":
            kw = font("bold", 24).getlength(" ".join(kicker)) + 52
            d.rounded_rectangle(((W - kw) / 2, 0, (W + kw) / 2, 40), radius=20, fill=color)
            d.text((W / 2, 20), " ".join(kicker), font=font("bold", 24), fill="white", anchor="mm")
        for j, line in enumerate(lines):
            d.text((W / 2, 58 + j * 90), line, font=tf, fill=INK, anchor="mt")
        _titles[i] = img
    return _titles[i]


_caps = {}


def caption(ne, en):
    if (ne, en) not in _caps:
        cw = W - 120
        nimg = deva.text_img(ne, 46, fill=(255, 255, 255))
        if nimg.width > cw - 48:
            k = (cw - 48) / nimg.width
            nimg = nimg.resize((int(nimg.width * k), int(nimg.height * k)), Image.LANCZOS)
        ef = font("medium", 30)
        el = wrap(en, ef, cw - 48)[:2]
        h = 22 + nimg.height + 8 + len(el) * 40 + 18
        img = Image.new("RGBA", (cw, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((0, 0, cw, h), radius=28, fill=(2, 40, 38, 228))
        img.alpha_composite(nimg.convert("RGBA"), ((cw - nimg.width) // 2, 18))
        for j, line in enumerate(el):
            d.text((cw / 2, 22 + nimg.height + 8 + j * 40), line, font=ef, fill=(190, 240, 222), anchor="mt")
        _caps[(ne, en)] = img
    return _caps[(ne, en)]


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(timeline) if s[1] <= t + 1e-9)
    sc, start, end = timeline[i]
    local, dur = t - start, end - start
    img = BG.copy()
    if sc[0] == "outro":
        return outro(img, local, dur)
    out = 1 - ease((local - (dur - 0.3)) / 0.3)

    if sc[0] == "hook":
        card = bill_card()
        a = ease(local / 0.7)
        rot = card.rotate(-6 + 4 * math.sin(local * 0.8), resample=Image.BICUBIC, expand=True)
        paste(img, rot, ((W - rot.width) / 2, 430 + (1 - a) * 120 + math.sin(t * 1.3) * 6), a * out)
        # a few "?" bubbles floating up around the bill
        for j, (bx, delay) in enumerate([(150, 0.6), (880, 1.1), (210, 1.7), (840, 2.3)]):
            u = local - delay
            if 0 < u < 2.2:
                q = Image.new("RGBA", (110, 110), (0, 0, 0, 0))
                qd = ImageDraw.Draw(q)
                qd.ellipse((0, 0, 110, 110), fill=(ORANGE if j % 2 == 0 else PURPLE) + (235,))
                qd.text((55, 55), "?", font=font("display", 72), fill="white", anchor="mm")
                paste(img, q, (bx - 55, 1150 - u * 180), min(1, u * 3) * (1 - ease((u - 1.6) / 0.6)) * out)
    else:
        shots = sc[3]
        seg = dur / len(shots)
        k = min(len(shots) - 1, int(local / seg))
        cur, pad = phone(shots[k])
        enter = ease(local / 0.5)
        x, y = PHONE_X - pad, PHONE_Y - pad + math.sin(t * 1.3) * 6 + (1 - enter) * 80
        fade = ease((local - k * seg) / 0.4)
        if k > 0 and fade < 1:
            paste(img, phone(shots[k - 1])[0], (x, y), out)
            paste(img, cur, (x, y), fade * out)
        else:
            paste(img, cur, (x, y), enter * out)

    ta = ease((local - 0.1) / 0.45) * out
    paste(img, title_layer(i), (0, 210 + (1 - ta) * 30), ta)

    caps = sc[2]
    per = dur / len(caps)
    for j, (ne, en) in enumerate(caps):
        s0, s1 = j * per + 0.25, (j + 1) * per
        if s0 - 0.1 <= local <= s1:
            a = min(ease((local - s0) / 0.3), 1 - ease((local - (s1 - 0.25)) / 0.25))
            c = caption(ne, en)
            paste(img, c, ((W - c.width) / 2, 1470 + (1 - a) * 20), a)
    # progress dots
    d = ImageDraw.Draw(img)
    steps = len(SCENES) - 1
    for s in range(steps):
        cx = W / 2 - steps * 13 + s * 26
        d.ellipse((cx, 1820, cx + 12, 1832), fill=TEAL if s <= i else (200, 220, 214))
    return img.convert("RGB")


def outro(img, local, dur):
    a = ease(local / 0.8)
    g = Image.new("RGBA", (W, H), TEAL_DEEP + (255,))
    ImageDraw.Draw(g).ellipse((-300, 1200, 700, 2200), fill=TEAL + (255,))
    img = Image.blend(img, g, a)
    logo = Image.open(f"{BRAND}/png/jhamgat-symbol-1024.png").convert("RGBA").resize((260, 260), Image.LANCZOS)
    paste(img, logo, (W / 2 - 130, 330 + (1 - a) * 40), a)
    rows = [("Jhamgat", font("display", 120), CREAM, 640), ("Scan the bill.", font("display", 70), MINT, 800),
            ("Split it fairly. Free, on your phone.", font("medium", 38), CREAM, 905)]
    for j, (txt, f, c, y) in enumerate(rows):
        aa = ease((local - 0.3 - j * 0.3) / 0.6)
        layer = Image.new("RGBA", (W, f.size + 40), (0, 0, 0, 0))
        ImageDraw.Draw(layer).text((W / 2, 10), txt, font=f, fill=c, anchor="mt")
        paste(img, layer, (0, y + (1 - aa) * 20), aa)
    ne = deva.text_img("फोटो खिच्नुहोस्, बिल बाँड्नुहोस्।", 52, fill=CREAM)
    na = ease((local - 1.2) / 0.6)
    layer = Image.new("RGBA", (W, ne.height + 10), (0, 0, 0, 0))
    layer.alpha_composite(ne.convert("RGBA"), ((W - ne.width) // 2, 0))
    paste(img, layer, (0, 1000 + (1 - na) * 20), na)
    ba = ease((local - 1.6) / 0.6)
    btn = Image.new("RGBA", (W, 130), (0, 0, 0, 0))
    bd = ImageDraw.Draw(btn)
    bd.rounded_rectangle((W / 2 - 330, 10, W / 2 + 330, 120), radius=55, fill=MINT)
    bd.text((W / 2, 65), "Update Jhamgat on Google Play", font=font("bold", 36), fill=TEAL_DEEP, anchor="mm")
    paste(img, btn, (0, 1180 + (1 - ba) * 20), ba)
    fade = 1 - ease((local - (dur - 0.7)) / 0.7)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (2, 40, 38, 255)), img, fade)
    return img.convert("RGB")


def audio(path):
    score = music_ne.score(TOTAL)[:, : int(TOTAL * music_ne.SR)]
    # fade out over the last 1.5 s
    n = score.shape[1]
    f = np.ones(n)
    k = int(1.5 * music_ne.SR)
    f[-k:] = np.linspace(1, 0, k)
    score = score * f
    st = (score / max(np.max(np.abs(score)), 1e-9) * 0.9).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(music_ne.SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-16:TP=-1.5:LRA=11", "-ar", "44100", path], check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame(int(f)).save(os.path.join(BUILD, f"still_{f}.png"))
        return
    wav = os.path.join(BUILD, "soundtrack.wav")
    audio(wav)
    out = os.path.join(BUILD, "Jhamgat-Bill-Scan-ad.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium", "-crf", "21", "-pix_fmt", "yuv420p",
                          "-c:a", "aac", "-b:a", "128k", "-shortest", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
    for n in range(NFRAMES):
        p.stdin.write(frame(n).tobytes())
        if n % 150 == 0:
            print(f"{n}/{NFRAMES}", flush=True)
    p.stdin.close()
    p.wait()
    # Poster for the feed: a clear frame of the split
    frame(int((timeline[3][1] + 2.5) * FPS)).save(os.path.join(BUILD, "poster.png"))
    print("wrote", out, f"{TOTAL:.1f}s")


if __name__ == "__main__":
    main()
