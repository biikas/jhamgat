"""My Money campaign, ~43 s vertical (1080x1920 @30fps), beat-cut to the approved ad track (music_ad.py, 120 BPM).

Benefits first (one place for cash, bank and wallets; private; group-bill shares counted), then the bill scanner as
the highlight, then Stats and the end card. Real screen recordings play inside the phone (demo data, local dev API).
Big English line on the beat with a Nepali line under it, as in the bill scan ad.

Run: python3 render.py -> build/Jhamgat-My-Money.mp4 (+ -silent.mp4, poster.png). STILL=12.5 renders one frame.
"""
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
import render as R  # noqa: E402  fonts, Devanagari, wrap, paste
import music_ad  # noqa: E402

W, H, FPS = 1080, 1920, 30
CLIPS = os.environ.get("CLIPS", os.path.join(BRAND, "training-film", "clips"))
BUILD = os.path.join(HERE, "build")
TEAL, TEAL_DEEP, MINT, CREAM, INK = R.TEAL, R.TEAL_DEEP, R.MINT, R.CREAM, R.INK
ORANGE, BLUE, PURPLE = R.ORANGE, R.BLUE, R.PURPLE
MM_BLUE, PINK = (59, 91, 219), (230, 60, 140)
BEAT = music_ad.BEAT
DROP, BREAK, HIT, TOTAL = 2.0, 36.0, 37.0, 43.0

# (start, end, English, Nepali, [(clip, in, out, speed)], accent, scanner badge)
SCENES = [
    (0.0, 2.0, "Where did my money go?", "पैसा कहाँ गयो?", [], ORANGE, False),
    (2.0, 6.0, "Meet My Money", "मेरो पैसा, मेरो हिसाब", [("seg7_mymoney", 1.5, 5.5, 1)], MM_BLUE, False),
    (6.0, 9.5, "Cash, bank & wallets", "क्यास, बैंक र वालेट, एकै ठाउँमा", [("mm_scan", 109.5, 113, 1)], TEAL, False),
    (9.5, 12.5, "Only you can see it", "तपाईंले मात्र देख्नुहुन्छ", [("mm_scan", 116.4, 119.4, 1)], PURPLE, False),
    (12.5, 17.0, "Scan any bill", "जुनसुकै बिल स्क्यान गर्नुहोस्",
     [("mm_scan", 2.3, 4.3, 1.3), ("mm_scan", 7.0, 9.6, 1.3), ("mm_scan", 11.0, 14.6, 1.3)], ORANGE, True),
    (17.0, 21.0, "It reads every item", "हरेक सामान आफैं पढ्छ", [("mm_scan", 15, 19, 1)], BLUE, True),
    (21.0, 25.5, "Keep only what's yours", "आफ्नो नभएको हटाउनुहोस्", [("mm_scan", 28, 34.5, 1.45)], PURPLE, True),
    (25.5, 29.0, "Your expense fills in", "खर्च आफैं भरिन्छ", [("mm_scan", 45.5, 52.5, 2.0)], TEAL, True),
    (29.0, 32.5, "Group bills? Your share counts", "समूहको बिलमा आफ्नो भाग मात्र", [("mm_scan", 59, 62.5, 1)], ORANGE, False),
    (32.5, 36.0, "See where it goes", "पैसा कहाँ गयो, थाहा पाउनुहोस्", [("mm_scan", 99.5, 104.5, 1.43)], PINK, False),
    (36.0, 37.0, "", "", [("mm_scan", 104.5, 105.5, 1)], PINK, False),   # break: riser
    (37.0, 43.0, "outro", "", [], TEAL, False),
]
NFRAMES = int(TOTAL * FPS)

SCREEN_H = 1120
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 15
PHONE_W, PHONE_H = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
PHONE_CY = 1250


def ease(x):
    return R.ease(x)


def back(x, s=1.9):
    x = max(0.0, min(1.0, x)) - 1
    return 1 + x * x * ((s + 1) * x + s)


def scaled(layer, k):
    if abs(k - 1) < 0.004:
        return layer
    return layer.resize((max(1, int(layer.width * k)), max(1, int(layer.height * k))), Image.BICUBIC)


def paste_center(base, layer, cx, cy, alpha=1.0, k=1.0):
    lay = scaled(layer, k)
    R.paste(base, lay, (cx - lay.width / 2, cy - lay.height / 2), alpha)


def background():
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array((236, 241, 255)), np.array((248, 251, 255))
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8")).convert("RGBA")
    deco = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    d.ellipse((-320, 1250, 520, 2090), fill=MM_BLUE + (22,))
    d.ellipse((680, -260, 1400, 460), fill=(139, 234, 196, 60))
    img.alpha_composite(deco)
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((58, 58), Image.LANCZOS)
    img.alpha_composite(logo, (72, 96))
    d = ImageDraw.Draw(img)
    d.text((144, 98), "Jhamgat", font=R.font("display", 38), fill=INK)
    d.rounded_rectangle((350, 104, 540, 146), radius=21, fill=MM_BLUE)
    d.text((445, 125), "My Money", font=R.font("bold", 22), fill="white", anchor="mm")
    return img


BG = background()


def phone_frame():
    pad = 60
    img = Image.new("RGBA", (PHONE_W + 2 * pad, PHONE_H + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 20, pad + PHONE_W, pad + PHONE_H + 20), radius=66, fill=(20, 30, 70, 85))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(28)))
    ImageDraw.Draw(img).rounded_rectangle((pad, pad, pad + PHONE_W, pad + PHONE_H), radius=64, fill=(22, 24, 32, 255))
    mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN_W, SCREEN_H), radius=52, fill=255)
    return img, pad, mask


FRAME = phone_frame()


class ClipReader:
    """Streams a scene's pieces as 30fps frames at screen size; holds the last frame when they run out."""

    def __init__(self, pieces):
        self.pieces, self.k, self.proc, self.last = list(pieces), -1, None, None
        self._next()

    def _next(self):
        if self.proc:
            self.proc.stdout.close()
            self.proc.wait()
            self.proc = None
        self.k += 1
        if self.k >= len(self.pieces):
            return
        name, a, b, s = self.pieces[self.k]
        self.proc = subprocess.Popen(
            ["ffmpeg", "-loglevel", "error", "-ss", str(a), "-to", str(b), "-i", os.path.join(CLIPS, name + ".mp4"),
             "-vf", f"setpts=(PTS-STARTPTS)/{s},fps={FPS},scale={SCREEN_W}:{SCREEN_H}:flags=lanczos",
             "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)

    def frame(self):
        size = SCREEN_W * SCREEN_H * 3
        while self.proc:
            buf = self.proc.stdout.read(size)
            if len(buf) == size:
                self.last = Image.frombuffer("RGB", (SCREEN_W, SCREEN_H), buf).copy()
                return self.last
            self._next()
        return self.last

    def close(self):
        if self.proc:
            self.proc.kill()


_text = {}


def headline(en, ne, color):
    if (en, ne) not in _text:
        f = R.font("display", 92 if len(en) < 17 else 74)
        lines = R.wrap(en, f, W - 120)
        nimg = R.deva.text_img(ne, 48, fill=color) if ne else None
        h = len(lines) * (f.size + 12) + (nimg.height + 24 if nimg else 0) + 20
        img = Image.new("RGBA", (W, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        for j, line in enumerate(lines):
            d.text((W / 2, j * (f.size + 12)), line, font=f, fill=INK, anchor="mt")
        if nimg:
            img.alpha_composite(nimg.convert("RGBA"), ((W - nimg.width) // 2, len(lines) * (f.size + 12) + 10))
        _text[(en, ne)] = img
    return _text[(en, ne)]


def badge():
    if "badge" not in _text:
        img = Image.new("RGBA", (300, 84), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((0, 0, 300, 84), radius=42, fill=ORANGE)
        d.text((150, 43), "SCANNER", font=R.font("bold", 34), fill="white", anchor="mm")
        _text["badge"] = img.rotate(8, resample=Image.BICUBIC, expand=True)
    return _text["badge"]


_bill = None


def bill_card(w=560):
    global _bill
    if _bill is None:
        b = Image.open(os.path.join(CLIPS, "mart-bill.jpg")).convert("RGBA")
        b = b.resize((w, int(b.height * w / b.width)), Image.LANCZOS)
        pad = 50
        card = Image.new("RGBA", (b.width + 2 * pad, b.height + 2 * pad), (0, 0, 0, 0))
        sh = Image.new("RGBA", card.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rectangle((pad, pad + 18, pad + b.width, pad + b.height + 18), fill=(20, 30, 70, 90))
        card.alpha_composite(sh.filter(ImageFilter.GaussianBlur(24)))
        card.alpha_composite(b, (pad, pad))
        _bill = card
    return _bill


def coin(text, c, size=150):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((0, 0, size, size), fill=c + (240,))
    d.text((size / 2, size / 2 + 2), text, font=R.font("display", int(size * 0.42)), fill="white", anchor="mm")
    return img


def frame(n, reader):
    t = n / FPS
    i = max(k for k, s in enumerate(SCENES) if s[0] <= t + 1e-9)
    start, end, en, ne, pieces, color, scan = SCENES[i]
    local, dur = t - start, end - start
    if en == "outro":
        return outro(local, dur)
    img = BG.copy()
    if not pieces:  # hook: a shop bill tumbles in, Rs / ? bubbles pop on the beats
        card = bill_card()
        a = ease(local / 0.5)
        rot = card.rotate(-9 + 5 * math.sin(local * 2.2), resample=Image.BICUBIC, expand=True)
        paste_center(img, rot, W / 2, 1180 + (1 - a) * 320, a, 0.9 + 0.08 * a)
        for j, (bx, by, txt, c) in enumerate([(170, 760, "Rs", ORANGE), (905, 880, "?", MM_BLUE),
                                              (190, 1420, "?", PURPLE), (890, 1500, "Rs", TEAL)]):
            u = local - (0.2 + j * BEAT / 1.2)
            if u > 0:
                paste_center(img, coin(txt, c), bx, by + math.sin(t * 3 + j) * 8, min(1, u * 6), back(u / 0.3))
    else:
        scr = reader.frame()
        lay, pad, mask = FRAME
        lay = lay.copy()
        if scr is not None:
            lay.paste(scr, (pad + BEZEL, pad + BEZEL), mask)
        punch = 1.08 - 0.08 * ease(local / 0.45)
        in_y = (1 - ease(local / 0.35)) * 180 if i == 1 else 0
        paste_center(img, lay, W / 2, PHONE_CY + in_y + math.sin(t * 2) * 5, 1, punch)
        if i == 4 and local < 1.6:  # the paper bill flies into the phone
            u = ease(local / 1.4)
            paste_center(img, bill_card().rotate(-8 * (1 - u), resample=Image.BICUBIC, expand=True),
                         W / 2 - 260 * (1 - u), 1080 + 120 * u, 1 - u * 0.9, 0.95 - 0.55 * u)
        if scan:
            u = local - 0.15
            paste_center(img, badge(), W - 190, 640, min(1, max(0, u) * 6), back(u / 0.3) if u > 0 else 0.01)
    if en:
        h = headline(en, ne, color)
        u = local - 0.05
        out = 1 - ease((local - (dur - 0.18)) / 0.18)
        paste_center(img, h, W / 2, 300 + h.height / 2, min(1, u * 6) * out, back(u / 0.32) * 0.15 + 0.85 if u < 0.32 else 1.0)
        bw = 160 * ease(u / 0.3)
        ImageDraw.Draw(img).rounded_rectangle((W / 2 - bw / 2, 216, W / 2 + bw / 2, 230), radius=7, fill=color)
    if t >= DROP and local < 0.14 and i != 10:
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, int(150 * (1 - local / 0.14)))))
    if i == 10:  # break: gentle zoom while the riser builds
        z = 1 + 0.05 * ease(local / dur)
        img = scaled(img, z).crop((int((W * z - W) / 2), int((H * z - H) / 2), int((W * z - W) / 2) + W, int((H * z - H) / 2) + H))
    return img.convert("RGB")


def outro(local, dur):
    img = Image.new("RGBA", (W, H), (26, 42, 120, 255))
    d = ImageDraw.Draw(img)
    d.ellipse((-340, 1250, 760, 2350), fill=MM_BLUE + (255,))
    d.ellipse((620, -300, 1400, 480), fill=(44, 70, 170, 255))
    if local < 0.2:
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, int(255 * (1 - local / 0.2)))))
    logo = Image.open(f"{BRAND}/png/jhamgat-symbol-1024.png").convert("RGBA").resize((280, 280), Image.LANCZOS)
    paste_center(img, logo, W / 2, 440, min(1, local * 5), back(local / 0.45))
    for j, (wd, c) in enumerate([("Track.", MINT), ("Scan.", CREAM), ("Save.", MINT)]):
        u = local - 0.5 - j * BEAT
        if u > 0:
            layer = Image.new("RGBA", (W, 150), (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((W / 2, 75), wd, font=R.font("display", 120), fill=c, anchor="mm")
            paste_center(img, layer, W / 2, 760 + j * 150, min(1, u * 6), back(u / 0.3))
    u = local - 2.2
    ne = R.deva.text_img("आफ्नो पैसा, आफ्नै हिसाब।", 52, fill=CREAM)
    layer = Image.new("RGBA", (W, ne.height + 10), (0, 0, 0, 0))
    layer.alpha_composite(ne.convert("RGBA"), ((W - ne.width) // 2, 0))
    R.paste(img, layer, (0, 1240 + (1 - ease(u / 0.4)) * 20), ease(u / 0.4))
    u = local - 2.6
    btn = Image.new("RGBA", (W, 150), (0, 0, 0, 0))
    bd = ImageDraw.Draw(btn)
    bd.rounded_rectangle((W / 2 - 360, 15, W / 2 + 360, 135), radius=60, fill=MINT)
    bd.text((W / 2, 75), "Free in Jhamgat · Dashboard › My Money", font=R.font("bold", 34), fill=(26, 42, 120), anchor="mm")
    paste_center(img, btn, W / 2, 1430, min(1, max(0, u) * 5), back(u / 0.35) if u > 0 else 0.01)
    u = local - 3.0
    note = Image.new("RGBA", (W, 60), (0, 0, 0, 0))
    ImageDraw.Draw(note).text((W / 2, 30), "Private · No bank login · Works with cash, bank & wallets",
                              font=R.font("demi", 30), fill=CREAM, anchor="mm")
    R.paste(img, note, (0, 1540), ease(u / 0.4))
    fade = 1 - ease((local - (dur - 0.6)) / 0.6)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (14, 24, 70, 255)), img, fade)
    return img.convert("RGB")


def audio(path):
    mix = music_ad.score(TOTAL, drop=DROP, break_at=BREAK, hit_at=HIT)
    st = (mix / max(np.max(np.abs(mix)), 1e-9) * 0.92).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(music_ad.SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-14:TP=-1.0:LRA=9", "-ar", "44100", path], check=True)


class Frames:
    """Hands out frames in order, opening a ClipReader per scene."""

    def __init__(self):
        self.scene, self.reader = None, None

    def get(self, n):
        t = n / FPS
        i = max(k for k, s in enumerate(SCENES) if s[0] <= t + 1e-9)
        if i != self.scene:
            if self.reader:
                self.reader.close()
            self.reader = ClipReader(SCENES[i][4]) if SCENES[i][4] else None
            self.scene = i
        return frame(n, self.reader)


def main():
    os.makedirs(BUILD, exist_ok=True)
    still = os.environ.get("STILL")
    if still:
        n = int(float(still) * FPS)
        fr = Frames()
        start = int(SCENES[max(k for k, s in enumerate(SCENES) if s[0] <= n / FPS + 1e-9)][0] * FPS)
        for m in range(start, n):
            fr.get(m)
        fr.get(n).save(os.path.join(BUILD, f"still_{still}.png"))
        return
    wav = os.path.join(BUILD, "track.wav")
    audio(wav)
    silent = os.path.join(BUILD, "Jhamgat-My-Money-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    fr = Frames()
    poster = None
    for n in range(NFRAMES):
        img = fr.get(n)
        if n == int(19.5 * FPS):
            poster = img
        p.stdin.write(img.tobytes())
        if n % 150 == 0:
            print(f"{n}/{NFRAMES}", flush=True)
    p.stdin.close()
    p.wait()
    out = os.path.join(BUILD, "Jhamgat-My-Money.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "160k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    poster.save(os.path.join(BUILD, "poster.png"))
    print("wrote", out, f"{TOTAL:.1f}s")


if __name__ == "__main__":
    main()
