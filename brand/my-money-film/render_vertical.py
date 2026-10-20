"""Vertical (1080x1920) cut of the My Money film for Instagram Reels and TikTok.

Same timeline, screens, Nepali + English captions and soundtrack as render.py, laid out for phones and kept
inside the platforms' safe area (their buttons cover the right edge and the bottom ~20%).
Run after render.py (reuses build/soundtrack.wav):  python3 render_vertical.py
"""
import math
import os
import subprocess

from PIL import Image, ImageDraw, ImageFilter

import render as R

W, H, FPS = 1080, 1920, 30
MARGIN = 72
SAFE_RIGHT = W - 150      # keep clear of the like / comment / share column
CAPTION_W = SAFE_RIGHT - MARGIN

# phone size for the vertical frame
R.SCREEN_H = 930
R.SCREEN_W = int(R.SCREEN_H * 1080 / 2400)
R.PHONE_W, R.PHONE_H = R.SCREEN_W + 2 * R.BEZEL, R.SCREEN_H + 2 * R.BEZEL
R._phone_cache.clear()
PHONE_X = (W - R.PHONE_W) // 2 - 30   # nudged left, away from the button column
PHONE_Y = 390
CAPTION_Y = PHONE_Y + R.PHONE_H + 26   # ends above the bottom ~17% the apps cover
R.RIGHT_W = CAPTION_W                  # caption cards use this width


def background():
    import numpy as np
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array(R.BG_TOP), np.array(R.BG_BOT)
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8"))
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((-300, 1180, 520, 2000), fill=(59, 91, 219, 18))
    d.ellipse((700, -260, 1400, 440), fill=(122, 90, 248, 16))
    d.ellipse((760, 1300, 1160, 1700), fill=(18, 183, 106, 12))
    logo = Image.open(f"{R.BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((58, 58), Image.LANCZOS)
    img.paste(logo, (MARGIN, 120), logo)
    d.text((MARGIN + 72, 122), "Jhamgat", font=R.font("display", 38), fill=R.INK)
    d.rounded_rectangle((MARGIN + 262, 128, MARGIN + 442, 170), radius=21, fill=(59, 91, 219, 255))
    d.text((MARGIN + 352, 149), "My Money", font=R.font("bold", 22), fill="white", anchor="mm")
    return img


BG = background()
_title_cache = {}


def title_layer(i):
    if i not in _title_cache:
        sc = R.timeline[i][0]
        _, kicker, title, _, _, _ = sc
        color = R.ACCENTS[i % len(R.ACCENTS)]
        tf = R.font("display", 66 if len(title) < 20 else 56)
        lines = R.wrap(title, tf, SAFE_RIGHT - MARGIN)
        h = 50 + len(lines) * (tf.size + 8)
        img = Image.new("RGBA", (W, h), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        d.rounded_rectangle((MARGIN, 8, MARGIN + 13, 21), radius=4, fill=color)
        d.text((MARGIN + 24, 0), " ".join(kicker), font=R.font("bold", 22), fill=color)
        for j, line in enumerate(lines):
            d.text((MARGIN, 44 + j * (tf.size + 8)), line, font=tf, fill=R.INK)
        _title_cache[i] = img
        for k in list(_title_cache):
            if k < i - 1:
                del _title_cache[k]
    return _title_cache[i]


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(R.timeline) if s[1] <= t + 1e-9)
    sc, start, end, vstart = R.timeline[i]
    local = t - start
    img = BG.copy().convert("RGBA")
    if sc[0] == "outro":
        return outro(img, local, end - start)

    shots = sc[5]
    seg = (end - start) / len(shots)
    k = min(len(shots) - 1, int(local / seg))
    enter = R.ease(local / 0.6) if i == 0 else 1.0
    cur, pad = R.phone(shots[k])
    x = PHONE_X - pad
    y = PHONE_Y - pad + math.sin(t * 1.3) * 5 + (1 - enter) * 60
    into = local - k * seg
    prev = shots[k - 1] if k > 0 else (R.timeline[i - 1][0][5][-1] if i > 0 else None)
    fade = R.ease(into / 0.45)
    if prev is not None and fade < 1:
        R.paste_alpha(img, R.phone(prev)[0], (x, y), 1.0)
        R.paste_alpha(img, cur, (x, y), fade)
    else:
        R.paste_alpha(img, cur, (x, y), enter)

    out = 1 - R.ease((local - (end - start - 0.35)) / 0.35)
    a = R.ease((local - 0.1) / 0.45) * out
    R.paste_alpha(img, title_layer(i), (0, 230 + (1 - a) * 24), a)

    for s0, s1, simg in R.scene_assets(i)["subs"]:
        if s0 - 0.1 <= t <= s1 + 0.15:
            ca = min(R.ease((t - s0 + 0.1) / 0.25), 1 - R.ease((t - s1) / 0.2)) if t > s1 else R.ease((t - s0 + 0.1) / 0.25)
            R.paste_alpha(img, simg, (MARGIN, CAPTION_Y), ca)

    d = ImageDraw.Draw(img)
    for s in range(len(R.timeline) - 1):
        cx = MARGIN + s * 24
        d.ellipse((cx, 200, cx + 11, 211), fill=R.INDIGO if s <= i else (205, 212, 235))
    return img.convert("RGB")


def outro(img, local, dur):
    a = R.ease(local / 0.8)
    logo = Image.open(f"{R.BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((240, 240), Image.LANCZOS)
    R.paste_alpha(img, logo, (W / 2 - 120, 430 + (1 - a) * 30), a)
    items = [("My Money", R.font("display", 120), R.INK, 740),
             ("Know what you have, what you owe,", R.font("medium", 40), R.INK2, 900),
             ("and what's coming back.", R.font("medium", 40), R.INK2, 950),
             ("Update Jhamgat on Google Play", R.font("bold", 42), R.INDIGO, 1190),
             ("Only you can see it · Nepali calendar", R.font("medium", 32), R.INK2, 1260),
             ("Works with your group bills", R.font("medium", 32), R.INK2, 1305)]
    for j, (txt, f, c, y) in enumerate(items):
        aa = R.ease((local - 0.3 - j * 0.25) / 0.6)
        layer = Image.new("RGBA", (W, f.size + 40), (0, 0, 0, 0))
        ImageDraw.Draw(layer).text((W / 2, 10), txt, font=f, fill=c, anchor="mt")
        R.paste_alpha(img, layer, (0, y + (1 - aa) * 20), aa)
    ne = R.deva.text_img("कति छ, कति तिर्नु छ, कति आउँदैछ:", 46, fill=R.INK2)
    ne2 = R.deva.text_img("सबै थाहा पाउनुहोस्।", 46, fill=R.INK2)
    na = R.ease((local - 1.0) / 0.6)
    for k2, im in enumerate((ne, ne2)):
        layer = Image.new("RGBA", (W, im.height + 10), (0, 0, 0, 0))
        layer.alpha_composite(im.convert("RGBA"), ((W - im.width) // 2, 0))
        R.paste_alpha(img, layer, (0, 1020 + k2 * 70 + (1 - na) * 20), na)
    fade = 1 - R.ease((local - (dur - 0.8)) / 0.8)
    if fade < 1:
        img = Image.blend(Image.new("RGBA", img.size, (255, 255, 255, 255)), img, fade)
    return img.convert("RGB")


def main():
    wav = os.path.join(R.BUILD, "soundtrack.wav")
    if not os.path.exists(wav):
        R.audio(wav)
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame(int(f)).save(os.path.join(R.BUILD, f"vstill_{f}.png"))
        return
    out = os.path.join(R.BUILD, "My-Money-explainer-vertical.mp4")
    nframes = int(R.TOTAL * FPS)
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                          "-r", str(FPS), "-i", "-", "-i", wav, "-c:v", "libx264", "-preset", "medium", "-crf", "20",
                          "-pix_fmt", "yuv420p", "-profile:v", "high", "-level", "4.1", "-c:a", "aac", "-b:a", "160k",
                          "-shortest", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
    for n in range(nframes):
        p.stdin.write(frame(n).tobytes())
        if n % 300 == 0:
            print(f"{n}/{nframes}", flush=True)
    p.stdin.close()
    p.wait()
    print("wrote", out, f"{R.TOTAL:.1f}s")


if __name__ == "__main__":
    main()
