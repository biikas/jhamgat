"""Reel 2 ("Higgsfield reel"): a day out with four friends. ~34.6 s, 1080x1920 @30fps.

Two Higgsfield images (Nano Banana 2.1, same four friends), slowly animated here, cut with real app screens:
  0.0 -  6.4  AI: the friends in a boat on Phewa Lake.       "Bhok lagyo... kaha jane?"
  6.4 - 13.4  App: Ask Jhamgat -> it picks a place.           "Just ask Jhamgat"
 13.4 - 20.4  AI: momo table, the bill arrives.               "Ani bill aayo..."  "Kasle kati tirne?"
 20.4 - 27.4  App: split fair -> who owes what.               "Split it in seconds"
 27.4 - 30.9  AI: back on the lake, laughing.                 "Hisab sapha. Sathi najik."
 30.9 - end   End card: logo, Get it on Google Play.

Music: "Acoustic Sunrise" (Apple royalty-free), 103.1 BPM: from its start to 29.697 s, then (bar-aligned, measured
99% match) from 71.601 s to its own ending. Cuts land on downbeats (1.761 + 2.328 k).
Run: python3 hf_reel.py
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
sys.path.insert(0, os.path.join(HERE, "..", "first-reel"))
import reel2 as R  # noqa: E402  (shared text pieces, cards, slide transitions)
E = R.E
from engine import W, H, FPS, ORANGE, PINK, TEAL, CORAL  # noqa: E402

AI = os.path.join(HERE, "ai")
BUILD = os.path.join(HERE, "build")
NAME = "Jhamgat-Reel-2-Friends-Day-Out"
SONG = "/Applications/iMovie.app/Contents/Resources/iLife Sound Effects/Jingles/Acoustic Sunrise.caf"
BEAT = 0.5820
BAR = 4 * BEAT
D0 = 1.761
JUMP_FROM, JUMP_TO, SONG_END = 29.697, 71.601, 76.60
TOTAL = JUMP_FROM + (SONG_END - JUMP_TO)       # 34.70


def down(k):
    return D0 + k * BAR


T_APP1, T_BILL, T_APP2, T_FIN, T_END = down(2), down(5), down(8), down(11), down(12.5)


# ---- the two AI images, prepared as tall plates for slow camera moves ---------------------------------------
def plate_lake():
    im = Image.open(os.path.join(AI, "s1_lake.png")).convert("RGB")
    k = 1.0 * 1920 * 1.18 / im.height
    im = im.resize((int(im.width * k), int(im.height * k)), Image.LANCZOS)
    return im.filter(ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))


def plate_bill():
    """The clean part (below the generator's seam at row 336), with a soft warm extension painted on top."""
    im = Image.open(os.path.join(AI, "s2_bill.png")).convert("RGB")
    clean = im.crop((0, 340, im.width, im.height))
    k = 1080 * 1.18 / clean.width
    clean = clean.resize((int(clean.width * k), int(clean.height * k)), Image.LANCZOS).filter(ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))
    Ht = int(1920 * 1.18)
    out = Image.new("RGB", (clean.width, Ht))
    top_h = Ht - clean.height
    # extension: the top strip of the clean image, stretched and heavily blurred (reads as warm lamps out of focus)
    strip = clean.crop((0, 0, clean.width, 140)).resize((clean.width, top_h + 160), Image.BICUBIC).filter(ImageFilter.GaussianBlur(40))
    strip = Image.blend(strip, Image.new("RGB", strip.size, (40, 22, 14)), 0.35)
    out.paste(strip, (0, 0))
    m = Image.new("L", clean.size, 255)
    g = np.clip(np.arange(clean.height) / 140.0, 0, 1)
    m = Image.fromarray((g[:, None].repeat(clean.width, 1) * 255).astype(np.uint8))
    out.paste(clean, (0, top_h), m)
    return out


PLATES = {}


def plate(key):
    if key not in PLATES:
        PLATES[key] = plate_lake() if key == "lake" else plate_bill()
    return PLATES[key]


def camera(key, p, z0, z1, fx0, fy0, fx1, fy1):
    """Slow push: zoom from z0 to z1 while the focus point (fractions of the plate) eases from (fx0,fy0) to (fx1,fy1)."""
    pl = plate(key)
    e = 0.5 - 0.5 * math.cos(math.pi * min(1, max(0, p)))   # ease in-out
    z = z0 + (z1 - z0) * e
    fx, fy = fx0 + (fx1 - fx0) * e, fy0 + (fy1 - fy0) * e
    # crop window: 1080x1920 frame mapped onto the plate at zoom z (z=1 means the plate's 1/1.18 window)
    cw = 1080 * (pl.height / (1920 * 1.18)) / z * 1.0
    ch = cw * 1920 / 1080
    cx = min(max(cw / 2, fx * pl.width), pl.width - cw / 2)
    cy = min(max(ch / 2, fy * pl.height), pl.height - ch / 2)
    return pl.resize((W, H), Image.BICUBIC, box=(cx - cw / 2, cy - ch / 2, cx + cw / 2, cy + ch / 2)).convert("RGBA")


# ---- text --------------------------------------------------------------------------------------------------
HOOK = R.white_text("Bhok lagyo... kaha jane?", 86, width=W - 60)
HOOKE = R.white_text("Hungry... but where do we go?", 46, "Bold", fill=(255, 236, 214))
HOOKN = R.deva_line("भोक लाग्यो... कहाँ जाने?", 52, (255, 222, 196))
BILL1 = R.white_text("Ani bill aayo...", 96)
BILL2 = R.white_text("Kasle kati tirne?", 96, fill=(255, 214, 120))
BILLN = R.deva_line("अनि बिल आयो... कसले कति तिर्ने?", 50, (255, 236, 220))
FIN = R.white_text("Hisab sapha.", 118)
FIN2 = R.white_text("Sathi najik.", 118, fill=(255, 214, 120))
FINN = R.deva_line("हिसाब सफा, साथी नजिक।", 56, (255, 255, 255))


def scene_lake(t):
    p = t / T_APP1
    img = camera("lake", p, 1.00, 1.10, 0.5, 0.42, 0.47, 0.55)
    R.shade(img, top=150, bottom=70, reach=0.6)
    R.reveal(img, HOOK, 470, t, 0.5, 1.0, out_at=T_APP1 - 0.6, out_len=0.5)
    R.reveal(img, HOOKN, 590, t, 1.6, 1.0, out_at=T_APP1 - 0.6, out_len=0.5)
    R.reveal(img, HOOKE, 680, t, 2.6, 1.0, out_at=T_APP1 - 0.6, out_len=0.5)
    if t < 0.5:
        img.alpha_composite(Image.new("RGBA", (W, H), (0, 0, 0, int(255 * (1 - E.ease(t / 0.5))))))
    return img


def scene_bill(t):
    u = t - T_BILL
    img = camera("bill", u / (T_APP2 - T_BILL), 1.00, 1.14, 0.5, 0.55, 0.55, 0.68)
    R.shade(img, top=225, bottom=60, reach=0.62)
    R.reveal(img, BILL1, 420, u, 0.5, 0.9, out_at=T_APP2 - T_BILL - 0.6, out_len=0.5)
    R.reveal(img, BILL2, 545, u, 0.5 + 2 * BEAT * 2, 0.9, out_at=T_APP2 - T_BILL - 0.6, out_len=0.5)
    R.reveal(img, BILLN, 670, u, 0.5 + 3 * BEAT * 2, 0.9, out_at=T_APP2 - T_BILL - 0.6, out_len=0.5)
    if u < 0.7:
        img = R.slide_up(app(T_BILL - 0.001), img, u / 0.7)
    return img


def scene_fin(t):
    u = t - T_FIN
    img = camera("lake", u / (T_END - T_FIN), 1.18, 1.26, 0.44, 0.56, 0.45, 0.58)   # close on the laughing friends
    R.shade(img, top=235, bottom=40, reach=0.62)
    R.reveal(img, FIN, 380, u, 0.3, 0.8)
    R.reveal(img, FIN2, 515, u, 0.3 + 2 * BEAT, 0.8)
    R.reveal(img, FINN, 650, u, 0.3 + 3.5 * BEAT, 0.8)
    if u < 0.7:
        img = R.slide_up(app(T_FIN - 0.001), img, u / 0.7)
    return img


WORD = R.mark_text(170)
ENDN = R.deva_line("साथीहरूसँगको हिसाब, अब सजिलो", 52, (255, 240, 228))
SUB = R.white_text("Free · Explore · Split bills · Plan trips", 34, "Bold")


def scene_end(t):
    u = t - T_END
    img = camera("bill", 1, 1.14, 1.14, 0.55, 0.68, 0.55, 0.68).filter(ImageFilter.GaussianBlur(18))
    img.alpha_composite(Image.new("RGBA", (W, H), (22, 10, 26, 150)))
    E.paste_center(img, R.logo(210), W / 2, 640, min(1, u * 2.5), 0.88 + 0.12 * E.ease(u / 0.7))
    R.reveal(img, WORD, 850, u, 0.2, 0.7, rise=16)
    R.reveal(img, ENDN, 990, u, BEAT, 0.7)
    R.reveal(img, R.BTN, 1150, u, 2 * BEAT, 0.7)
    R.reveal(img, SUB, 1290, u, 2.5 * BEAT, 0.7)
    if u < 0.8:
        img = R.crossfade(scene_fin(T_END - 0.001), img, u / 0.8)
    f = (t - (TOTAL - 0.8)) / 0.8
    if f > 0:
        img.alpha_composite(Image.new("RGBA", (W, H), (6, 4, 12, int(255 * min(1, f) ** 2))))
    return img


# ---- app chapters (same calm card handover as reel 1) -----------------------------------------------------------
APPS = [
    (T_APP1, T_BILL, "Just ask Jhamgat", "कहाँ जाने? झमगटलाई सोध्नुहोस्", PINK, "Explore",
     [("st_a00_home", (20, 340, 1060, 960), 0), ("st_c03_answer_top", (0, 365, 1000, 585), 6)]),
    (T_APP2, T_FIN, "Who owes what? Sorted.", "कसले कति तिर्ने, सबै स्पष्ट", TEAL, "Money",
     [("st_money", (36, 340, 1044, 620), 0), ("st_money", (0, 850, 1080, 1160), 6)]),
]


def app(t):
    s0, s1, en, ne, color, pill, steps = [a for a in APPS if a[0] <= t + 1e-9][-1]
    local, CHL = t - s0, s1 - s0
    img = R.paper(pill).copy()
    starts = [s[2] * BEAT for s in steps]
    k = max(j for j, s in enumerate(starts) if s <= local + 1e-9)
    shot, box, _ = steps[k]
    sl = local - starts[k]
    enter = 1 - E.ease(local / 1.0)
    leave = E.ease((local - (CHL - 0.5)) / 0.5)
    ph = E.phone(shot, 1180)
    if k > 0 and sl < 0.5:
        ph = Image.blend(E.phone(steps[k - 1][0], 1180), ph, E.ease(sl / 0.5))
    cstart = 0.7 if k == 0 else 0.0
    showing = sl > cstart
    pa = (1 - 0.6 * E.ease((sl - cstart) / 0.5) if k == 0 else 0.4) if showing else 1.0
    E.paste_center(img, ph, W / 2 + enter * 520 - leave * 520, 1215 + math.sin(t * 0.9) * 4, pa * (1 - 0.5 * leave))
    if showing:
        c = E.callout(shot, box, color, 940)
        u = sl - cstart
        if k > 0 and u < 0.45:
            E.paste_center(img, E.callout(steps[k - 1][0], steps[k - 1][1], color, 940), W / 2, 1180, 1 - E.ease(u / 0.45))
            E.paste_center(img, c, W / 2, 1180 + (1 - E.ease(u / 0.45)) * 30, E.ease(u / 0.45))
        else:
            fi = min(1, u / 0.45) if k == 0 else 1
            E.paste_center(img, c, W / 2 - leave * 300, 1180 + ((1 - E.ease(u / 0.6)) * 50 if k == 0 else 0), fi * (1 - leave),
                           0.94 + 0.06 * E.ease(u / 0.6) if k == 0 else 1.0)
    R.headline(img, en, ne, color, local, CHL)
    return img


def app_entry(t, prev_fn, prev_t):
    img = app(t)
    u = t - [a for a in APPS if a[0] <= t + 1e-9][-1][0]
    if u < 0.7:
        img = R.slide_up(prev_fn(prev_t), img, u / 0.7)
    return img


def frame(n):
    t = n / FPS
    if t < T_APP1:
        img = scene_lake(t)
    elif t < T_BILL:
        img = app_entry(t, scene_lake, T_APP1 - 0.001)
    elif t < T_APP2:
        img = scene_bill(t)
    elif t < T_FIN:
        img = app_entry(t, scene_bill, T_APP2 - 0.001)
    elif t < T_END:
        img = scene_fin(t)
    else:
        img = scene_end(t)
    return R.grain(img, n)


def build_audio(path):
    sr = 48000
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", SONG, "-ac", "2", "-ar", str(sr), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    full = np.frombuffer(raw, np.float32).reshape(-1, 2)
    xf = int(0.04 * sr)
    A = full[:int(JUMP_FROM * sr) + xf // 2]
    B = full[int(JUMP_TO * sr) - xf // 2:int(SONG_END * sr)]
    r = np.linspace(0, 1, xf)[:, None]
    a = np.concatenate([A[:-xf], A[-xf:] * np.cos(r * np.pi / 2) + B[:xf] * np.sin(r * np.pi / 2), B[xf:]]).copy()
    n = int(round(TOTAL * sr))
    a = a[:n] if len(a) >= n else np.pad(a, ((0, n - len(a)), (0, 0)))
    fo = int(0.6 * sr)
    a[-fo:] *= np.linspace(1, 0, fo)[:, None]
    tmp = path.replace(".wav", "_raw.wav")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())
    rr = subprocess.run(["ffmpeg", "-hide_banner", "-i", tmp, "-af", "loudnorm=I=-14:TP=-1.0:LRA=11:print_format=json", "-f", "null", "-"],
                        capture_output=True, text=True).stderr
    m = json.loads(rr[rr.rindex("{"):rr.rindex("}") + 1])
    af = ("loudnorm=I=-14:TP=-1.0:LRA=11:linear=true:measured_I={input_i}:measured_TP={input_tp}:measured_LRA={input_lra}:"
          "measured_thresh={input_thresh}:offset={target_offset}").format(**m)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-af", af, "-ar", "48000", path], check=True)


def main():
    os.makedirs(BUILD, exist_ok=True)
    only = os.environ.get("FRAMES")
    if only:
        for f in only.split(","):
            frame(int(f)).save(os.path.join(BUILD, f"{NAME}_{f}.png"))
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
