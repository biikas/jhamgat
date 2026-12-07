"""Explore campaign: shared look for the two vertical films and the social posts.

Real app screens (captured from the live app on the emulator, Kathmandu) in a phone, big Figtree headlines that
pop on the beat with a Nepali line under them, zoomed callouts of the part that matters, and the synthesized
120 BPM track from the bill-scan ad (no samples, no licences). Nothing here is AI-generated imagery.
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
sys.path.insert(0, os.path.join(BRAND, "bill-scan-film"))
import deva  # noqa: E402
import music_ad  # noqa: E402

W, H, FPS = 1080, 1920, 30
SHOTS = os.path.join(HERE, "shots")
BUILD = os.path.join(HERE, "build")
FONTS = os.path.join(BRAND, "..", "mobile", "assets", "fonts")
WORDMARK = os.path.join(BRAND, "fonts", "Fredoka-JhamgatWordmark.ttf")
BEAT = music_ad.BEAT

INK, INK2 = (17, 20, 33), (92, 98, 116)
CREAM = (255, 248, 240)
ORANGE, CORAL, PINK = (255, 107, 61), (255, 77, 94), (236, 72, 153)
TEAL, TEAL_DEEP, MINT = (8, 104, 93), (2, 66, 65), (139, 234, 196)
BLUE, PURPLE, AMBER = (47, 107, 255), (122, 90, 248), (245, 158, 11)
NIGHT = (24, 18, 38)

_fonts = {}


def font(weight, size):
    """Figtree (the app's font): weight in Regular, Medium, SemiBold, Bold, ExtraBold, Black; or 'mark' for the wordmark."""
    k = (weight, size)
    if k not in _fonts:
        path = WORDMARK if weight == "mark" else os.path.join(FONTS, f"Figtree-{weight}.ttf")
        _fonts[k] = ImageFont.truetype(path, size)
    return _fonts[k]


def ease(x):
    x = max(0.0, min(1.0, x))
    return 1 - (1 - x) ** 3


def back(x, s=1.7):
    x = max(0.0, min(1.0, x)) - 1
    return 1 + x * x * ((s + 1) * x + s)


def paste(base, layer, xy, alpha=1.0):
    if alpha <= 0:
        return
    if alpha < 1:
        layer = layer.copy()
        layer.putalpha(layer.getchannel("A").point(lambda v: int(v * alpha)))
    base.alpha_composite(layer, (int(xy[0]), int(xy[1])))


def scaled(layer, k):
    if abs(k - 1) < 0.004:
        return layer
    return layer.resize((max(1, int(layer.width * k)), max(1, int(layer.height * k))), Image.BICUBIC)


def paste_center(base, layer, cx, cy, alpha=1.0, k=1.0):
    lay = scaled(layer, k)
    paste(base, lay, (cx - lay.width / 2, cy - lay.height / 2), alpha)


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


def background(w=W, h=H, pill=None):
    """Warm paper gradient with two soft colour fields and the small Jhamgat mark top-left."""
    g = np.linspace(0, 1, h)[:, None]
    top, bot = np.array((255, 244, 236)), np.array((250, 247, 255))
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(w, axis=1).reshape(h, w, 3)
    img = Image.fromarray(arr.astype("uint8")).convert("RGBA")
    blobs = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(blobs)
    d.ellipse((-0.35 * w, 0.62 * h, 0.55 * w, 1.15 * h), fill=ORANGE + (34,))
    d.ellipse((0.6 * w, -0.16 * h, 1.35 * w, 0.26 * h), fill=PINK + (26,))
    img.alpha_composite(blobs.filter(ImageFilter.GaussianBlur(60)))
    # fine grain, so flat colour never looks rendered
    noise = (np.random.default_rng(3).normal(0, 5, (h, w))).clip(-12, 12)
    a = np.array(img).astype(np.int16)
    a[..., :3] = (a[..., :3] + noise[..., None]).clip(0, 255)
    img = Image.fromarray(a.astype("uint8"))
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((58, 58), Image.LANCZOS)
    img.paste(logo, (72, 104), logo)
    d = ImageDraw.Draw(img)
    d.text((144, 106), "Jhamgat", font=font("mark", 38), fill=INK)
    if pill:
        pw = font("Bold", 22).getlength(pill) + 44
        d.rounded_rectangle((346, 114, 346 + pw, 154), radius=20, fill=ORANGE)
        d.text((346 + pw / 2, 134), pill, font=font("Bold", 22), fill="white", anchor="mm")
    return img


SCREEN_H = 1220
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 14
PHONE_W, PHONE_H = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
_phones = {}


def phone(shot, screen_h=None):
    screen_h = screen_h or SCREEN_H
    k = (shot, screen_h)
    if k in _phones:
        return _phones[k]
    sw = int(screen_h * 1080 / 2400)
    bz = int(BEZEL * screen_h / SCREEN_H)
    pw, ph = sw + 2 * bz, screen_h + 2 * bz
    pad = int(60 * screen_h / SCREEN_H)
    r = int(62 * screen_h / SCREEN_H)
    img = Image.new("RGBA", (pw + 2 * pad, ph + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 22, pad + pw, pad + ph + 22), radius=r, fill=(40, 20, 10, 90))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(int(30 * screen_h / SCREEN_H))))
    ImageDraw.Draw(img).rounded_rectangle((pad, pad, pad + pw, pad + ph), radius=r, fill=(20, 20, 26, 255))
    scr = Image.open(os.path.join(SHOTS, shot + ".png")).convert("RGB").resize((sw, screen_h), Image.LANCZOS)
    mask = Image.new("L", (sw, screen_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw, screen_h), radius=r - bz, fill=255)
    img.paste(scr, (pad + bz, pad + bz), mask)
    _phones[k] = img
    return img


_call = {}


def callout(shot, box, color, cw=920):
    k = (shot, box, cw)
    if k not in _call:
        crop = Image.open(os.path.join(SHOTS, shot + ".png")).convert("RGB").crop(box)
        crop = crop.resize((cw, int(crop.height * cw / crop.width)), Image.LANCZOS)
        pad = 44
        img = Image.new("RGBA", (cw + 2 * pad, crop.height + 2 * pad), (0, 0, 0, 0))
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 18, pad + cw, pad + crop.height + 18), radius=34, fill=(60, 25, 10, 110))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(24)))
        mask = Image.new("L", crop.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, crop.width, crop.height), radius=30, fill=255)
        img.paste(crop, (pad, pad), mask)
        ImageDraw.Draw(img).rounded_rectangle((pad - 3, pad - 3, pad + cw + 3, pad + crop.height + 3), radius=32, outline=color, width=7)
        _call[k] = img
    return _call[k]


_text = {}


def headline(en, ne, color, width=W - 120, size=None):
    k = (en, ne, width, size)
    if k not in _text:
        f = font("Black", size or (104 if len(en) < 14 else 88 if len(en) < 22 else 74))
        lines = wrap(en, f, width)
        nimg = deva.text_img(ne, 50, fill=color) if ne else None
        lh = int(f.size * 1.08)
        h = len(lines) * lh + (nimg.height + 26 if nimg else 0) + 16
        img = Image.new("RGBA", (W, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        for j, line in enumerate(lines):
            d.text((W / 2, j * lh), line, font=f, fill=INK, anchor="mt")
        if nimg:
            img.alpha_composite(nimg.convert("RGBA"), ((W - nimg.width) // 2, len(lines) * lh + 12))
        _text[k] = img
    return _text[k]


def flash(img, local, strength=140, length=0.12):
    if local < length:
        img.alpha_composite(Image.new("RGBA", (W, H), (255, 255, 255, int(strength * (1 - local / length)))))


def shot_scene(img, t, local, dur, shots, call, color, first=False):
    """The phone with the real screen, punching in on each cut; a callout flies in over it after 0.9 s."""
    seg = dur / len(shots)
    k = min(len(shots) - 1, int(local / seg))
    ph = phone(shots[k])
    punch = 1.08 - 0.08 * ease((local - k * seg) / 0.45)
    in_y = (1 - ease(local / 0.35)) * 180 if first else 0
    cstart = 0.9
    showing = call and local > cstart
    paste_center(img, ph, W / 2, 1270 + in_y + math.sin(t * 2) * 5, 0.5 if showing else 1, punch * (0.97 if showing else 1))
    if showing:
        c = callout(*call, color, 960)
        u = local - cstart
        paste_center(img, c, W / 2, 1250 + (1 - back(u / 0.35)) * 70, min(1, u * 5), 0.86 + 0.14 * back(u / 0.35))


def headline_on(img, en, ne, color, local, dur, y=250):
    h = headline(en, ne, color)
    u = local - 0.04
    out = 1 - ease((local - (dur - 0.16)) / 0.16)
    paste_center(img, h, W / 2, y + 70 + h.height / 2, min(1, u * 6) * out, 0.86 + 0.14 * back(u / 0.32) if u < 0.32 else 1.0)
    bw = 150 * ease(u / 0.3)
    ImageDraw.Draw(img).rounded_rectangle((W / 2 - bw / 2, y + 20, W / 2 + bw / 2, y + 34), radius=7, fill=color)


def end_card(local, dur, words, ne, button, sub):
    """Night-sky end card: logo, three words on the beat, Nepali line, the Play button."""
    g = np.linspace(0, 1, H)[:, None]
    a, b = np.array((44, 22, 60)), np.array((14, 10, 26))
    arr = (a * (1 - g) + b * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8")).convert("RGBA")
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((-300, 1300, 800, 2300), fill=ORANGE + (90,))
    gd.ellipse((560, -260, 1400, 520), fill=PINK + (70,))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(90)))
    flash(img, local, 255, 0.2)
    logo = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((240, 240), Image.LANCZOS)
    paste_center(img, logo, W / 2, 470, min(1, local * 5), back(local / 0.45))
    for j, (wd, c) in enumerate(words):
        u = local - 0.5 - j * BEAT
        if u > 0:
            layer = Image.new("RGBA", (W, 160), (0, 0, 0, 0))
            ImageDraw.Draw(layer).text((W / 2, 80), wd, font=font("Black", 124), fill=c, anchor="mm")
            paste_center(img, layer, W / 2, 780 + j * 150, min(1, u * 6), back(u / 0.3))
    u = local - 2.2
    nimg = deva.text_img(ne, 52, fill=CREAM)
    layer = Image.new("RGBA", (W, nimg.height + 10), (0, 0, 0, 0))
    layer.alpha_composite(nimg.convert("RGBA"), ((W - nimg.width) // 2, 0))
    paste(img, layer, (0, 1270 + (1 - ease(u / 0.4)) * 20), ease(u / 0.4))
    u = local - 2.6
    if u > 0:
        btn = Image.new("RGBA", (W, 200), (0, 0, 0, 0))
        bd = ImageDraw.Draw(btn)
        bw = font("ExtraBold", 40).getlength(button) / 2 + 70
        bd.rounded_rectangle((W / 2 - bw, 15, W / 2 + bw, 135), radius=60, fill=ORANGE)
        bd.text((W / 2, 75), button, font=font("ExtraBold", 40), fill="white", anchor="mm")
        bd.text((W / 2, 175), sub, font=font("SemiBold", 30), fill=(230, 215, 240), anchor="mm")
        paste_center(img, btn, W / 2, 1490, min(1, u * 5), back(u / 0.35))
    fade = 1 - ease((local - (dur - 0.5)) / 0.5)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (10, 6, 18, 255)), img, fade)
    return img


def write_audio(path, total, drop, break_at, hit_at):
    mix = music_ad.score(total, drop=drop, break_at=break_at, hit_at=hit_at)
    st = (mix / max(np.max(np.abs(mix)), 1e-9) * 0.92).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(music_ad.SR)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-14:TP=-1.0:LRA=9", "-ar", "44100", path], check=True)


def render(name, frame_fn, total, drop, break_at, hit_at, poster_t):
    os.makedirs(BUILD, exist_ok=True)
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame_fn(int(f)).convert("RGB").save(os.path.join(BUILD, f"{name}_{f}.png"))
        return
    wav = os.path.join(BUILD, f"{name}_track.wav")
    write_audio(wav, total, drop, break_at, hit_at)
    silent = os.path.join(BUILD, f"{name}-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "19", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    n_frames = int(total * FPS)
    for n in range(n_frames):
        p.stdin.write(frame_fn(n).convert("RGB").tobytes())
    p.stdin.close()
    p.wait()
    out = os.path.join(BUILD, f"{name}.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    frame_fn(int(poster_t * FPS)).convert("RGB").save(os.path.join(BUILD, f"{name}-poster.png"))
    print("wrote", out, f"{total:.1f}s")
