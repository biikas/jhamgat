"""Bill scan advert, 26 s vertical (1080x1920 @30fps): beat-cut to music_ad.py (120 BPM, drop at 2 s).

Big English line that pops in on the beat, Nepali line under it, the real app screen punching in, and a zoomed
callout of the part that matters. Run: python3 render_ad.py  ->  build/Jhamgat-Bill-Scan-ad.mp4
(+ build/Jhamgat-Bill-Scan-ad-silent.mp4, build/poster.png). FRAMES=60,300 renders stills.
"""
import math
import os
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import render as R  # phone frame, fonts, Devanagari, background, bill photo
import music_ad

W, H, FPS = R.W, R.H, R.FPS
TEAL, TEAL_DEEP, MINT, CREAM, INK = R.TEAL, R.TEAL_DEEP, R.MINT, R.CREAM, R.INK
ORANGE, BLUE, PURPLE = R.ORANGE, R.BLUE, R.PURPLE
BEAT = music_ad.BEAT
DROP, BREAK, HIT, TOTAL = 2.0, 20.0, 21.0, 26.0

# (start, end, English, Nepali, shots, callout (shot, crop box in the 1080x2400 screen) or None, accent)
SCENES = [
    (0.0, 2.0, "Who pays what?", "कसले कति तिर्ने?", [], None, ORANGE),
    (2.0, 5.0, "Snap the bill", "बिलको फोटो खिच्नुहोस्", ["01_add_bill"], None, TEAL),
    (5.0, 8.5, "Every item, read", "हरेक आइटम आफैं पढ्छ", ["02_items"], ("02_items", (36, 470, 1044, 1300)), BLUE),
    (8.5, 13.0, "Tap who had what", "कसले के खायो, थिच्नुहोस्", ["03_who_pays"], ("03_who_pays", (36, 1360, 1044, 1935)), PURPLE),
    (13.0, 16.0, "Split. Fair to the paisa.", "VAT र सेवा शुल्क पनि ठीक", ["05_saved"], ("05_saved", (36, 205, 1044, 715)), ORANGE),
    (16.0, 20.0, "Your shopping too", "My Money मा आफ्नो खर्च", ["06_mymoney_scan", "07_mymoney_filled"], ("07_mymoney_filled", (36, 585, 1044, 790)), TEAL),
    (20.0, 21.0, "", "", ["07_mymoney_filled"], None, TEAL),   # break: riser
    (21.0, 26.0, "outro", "", [], None, TEAL),
]
NFRAMES = int(TOTAL * FPS)


def ease(x):
    return R.ease(x)


def back(x, s=1.9):
    """Ease-out with a little overshoot, for pops."""
    x = max(0.0, min(1.0, x)) - 1
    return 1 + x * x * ((s + 1) * x + s)


def scaled(layer, k):
    if abs(k - 1) < 0.004:
        return layer
    return layer.resize((max(1, int(layer.width * k)), max(1, int(layer.height * k))), Image.BICUBIC)


def paste_center(base, layer, cx, cy, alpha=1.0, k=1.0):
    lay = scaled(layer, k)
    R.paste(base, lay, (cx - lay.width / 2, cy - lay.height / 2), alpha)


_text = {}


def headline(en, ne, color):
    if (en, ne) not in _text:
        f = R.font("display", 96 if len(en) < 16 else 78)
        lines = R.wrap(en, f, W - 120)
        nimg = R.deva.text_img(ne, 50, fill=color) if ne else None
        h = len(lines) * (f.size + 12) + (nimg.height + 24 if nimg else 0) + 20
        img = Image.new("RGBA", (W, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        for j, line in enumerate(lines):
            d.text((W / 2, j * (f.size + 12)), line, font=f, fill=INK, anchor="mt")
        if nimg:
            y = len(lines) * (f.size + 12) + 10
            img.alpha_composite(nimg.convert("RGBA"), ((W - nimg.width) // 2, y))
        _text[(en, ne)] = img
    return _text[(en, ne)]


_call = {}


def callout(shot, box, color):
    if (shot, box) not in _call:
        crop = Image.open(os.path.join(R.SHOTS, shot + ".png")).convert("RGB").crop(box)
        cw = 920
        crop = crop.resize((cw, int(crop.height * cw / crop.width)), Image.LANCZOS)
        pad = 40
        img = Image.new("RGBA", (cw + 2 * pad, crop.height + 2 * pad), (0, 0, 0, 0))
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 16, pad + cw, pad + crop.height + 16), radius=34, fill=(10, 40, 40, 110))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(22)))
        mask = Image.new("L", crop.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, crop.width, crop.height), radius=30, fill=255)
        img.paste(crop, (pad, pad), mask)
        ImageDraw.Draw(img).rounded_rectangle((pad - 3, pad - 3, pad + cw + 3, pad + crop.height + 3), radius=32, outline=color, width=7)
        _call[(shot, box)] = img
    return _call[(shot, box)]


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(SCENES) if s[0] <= t + 1e-9)
    start, end, en, ne, shots, call, color = SCENES[i]
    local, dur = t - start, end - start
    img = R.BG.copy()
    if en == "outro":
        return outro(img, local, dur)

    if not shots:  # hook: the paper bill drops in, question marks pop on the beats
        card = R.bill_card()
        a = ease(local / 0.5)
        rot = card.rotate(-8 + 5 * math.sin(local * 2.2), resample=Image.BICUBIC, expand=True)
        paste_center(img, rot, W / 2, 1060 + (1 - a) * 300, a, 0.92 + 0.08 * a)
        for j, (bx, by, c) in enumerate([(170, 760, ORANGE), (900, 900, PURPLE), (210, 1320, BLUE), (870, 1440, ORANGE)]):
            u = local - (0.25 + j * BEAT)
            if u > 0:
                q = Image.new("RGBA", (130, 130), (0, 0, 0, 0))
                qd = ImageDraw.Draw(q)
                qd.ellipse((0, 0, 130, 130), fill=c + (240,))
                qd.text((65, 66), "?", font=R.font("display", 86), fill="white", anchor="mm")
                paste_center(img, q, bx, by + math.sin(t * 3 + j) * 8, min(1, u * 6), back(u / 0.3))
    else:
        seg = dur / len(shots)
        k = min(len(shots) - 1, int(local / seg))
        ph, pad = R.phone(shots[k])
        punch = 1.10 - 0.10 * ease((local - k * seg) / 0.45)
        in_y = (1 - ease(local / 0.35)) * 160 if i == 1 else 0
        # the phone steps back a little while a callout is showing
        cstart = 0.9
        dim = 0.55 if call and local > cstart else 1.0
        paste_center(img, ph, W / 2, R.PHONE_Y + R.PHONE_H / 2 + 120 + in_y + math.sin(t * 2) * 5, dim if i != 6 else 1, punch * (0.98 if call and local > cstart else 1))
        if call and local > cstart:
            c = callout(call[0], call[1], color)
            u = local - cstart
            paste_center(img, c, W / 2, 1180 + (1 - back(u / 0.35)) * 60, min(1, u * 5), 0.85 + 0.15 * back(u / 0.35))

    if en:
        h = headline(en, ne, color)
        u = local - 0.05
        out = 1 - ease((local - (dur - 0.18)) / 0.18)
        paste_center(img, h, W / 2, 330 + h.height / 2 - 40, min(1, u * 6) * out, back(u / 0.32) * 0.15 + 0.85 if u < 0.32 else 1.0)
        # accent bar under the headline, drawn in on the beat
        bw = 160 * ease(u / 0.3)
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((W / 2 - bw / 2, 230, W / 2 + bw / 2, 244), radius=7, fill=color)

    if t >= DROP and local < 0.14 and i not in (6,):  # flash on each cut after the drop
        flash = Image.new("RGBA", (W, H), (255, 255, 255, int(150 * (1 - local / 0.14))))
        img.alpha_composite(flash)
    if i == 6:  # break: everything zooms gently while the riser builds
        z = 1 + 0.05 * ease(local / dur)
        img = scaled(img, z).crop((int((W * z - W) / 2), int((H * z - H) / 2), int((W * z - W) / 2) + W, int((H * z - H) / 2) + H))
    return img.convert("RGB")


def outro(img, local, dur):
    g = Image.new("RGBA", (W, H), TEAL_DEEP + (255,))
    d = ImageDraw.Draw(g)
    d.ellipse((-340, 1250, 760, 2350), fill=TEAL + (255,))
    d.ellipse((620, -300, 1400, 480), fill=(14, 120, 104, 255))
    img = g
    if local < 0.2:
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, int(255 * (1 - local / 0.2)))))
    logo = Image.open(f"{R.BRAND}/png/jhamgat-symbol-1024.png").convert("RGBA").resize((300, 300), Image.LANCZOS)
    paste_center(img, logo, W / 2, 470, min(1, local * 5), back(local / 0.45))
    words = [("Scan.", MINT), ("Tap.", CREAM), ("Split.", MINT)]
    for j, (wd, c) in enumerate(words):
        u = local - 0.5 - j * BEAT
        if u > 0:
            layer = Image.new("RGBA", (W, 150), (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((W / 2, 75), wd, font=R.font("display", 120), fill=c, anchor="mm")
            paste_center(img, layer, W / 2, 790 + j * 150, min(1, u * 6), back(u / 0.3))
    u = local - 2.2
    ne = R.deva.text_img("फोटो खिच्नुहोस्, बिल बाँड्नुहोस्।", 50, fill=CREAM)
    layer = Image.new("RGBA", (W, ne.height + 10), (0, 0, 0, 0))
    layer.alpha_composite(ne.convert("RGBA"), ((W - ne.width) // 2, 0))
    R.paste(img, layer, (0, 1270 + (1 - ease(u / 0.4)) * 20), ease(u / 0.4))
    u = local - 2.6
    btn = Image.new("RGBA", (W, 150), (0, 0, 0, 0))
    bd = ImageDraw.Draw(btn)
    bd.rounded_rectangle((W / 2 - 340, 15, W / 2 + 340, 135), radius=60, fill=MINT)
    bd.text((W / 2, 75), "Free on Jhamgat · Update now", font=R.font("bold", 38), fill=TEAL_DEEP, anchor="mm")
    paste_center(img, btn, W / 2, 1460, min(1, max(0, u) * 5), back(u / 0.35) if u > 0 else 0.01)
    fade = 1 - ease((local - (dur - 0.6)) / 0.6)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (2, 40, 38, 255)), img, fade)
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


def main():
    os.makedirs(R.BUILD, exist_ok=True)
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame(int(f)).save(os.path.join(R.BUILD, f"ad_{f}.png"))
        return
    wav = os.path.join(R.BUILD, "ad_track.wav")
    audio(wav)
    if os.environ.get("AUDIO_ONLY"):
        return
    silent = os.path.join(R.BUILD, "Jhamgat-Bill-Scan-ad-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "21", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    for n in range(NFRAMES):
        p.stdin.write(frame(n).tobytes())
        if n % 150 == 0:
            print(f"{n}/{NFRAMES}", flush=True)
    p.stdin.close()
    p.wait()
    out = os.path.join(R.BUILD, "Jhamgat-Bill-Scan-ad.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "160k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    frame(int(10.5 * FPS)).save(os.path.join(R.BUILD, "poster.png"))
    print("wrote", out, "and", silent, f"{TOTAL:.1f}s")


if __name__ == "__main__":
    main()
