"""Jhamgat "Get paid back" ad: vertical 1080x1920 @30fps, ~52 s.

Main story: how friends pay you. Opens on a live-action Higgsfield shot (clips/hook_raw.mp4, MiniMax Hailuo 2.3),
then real screen recordings of the app inside a phone:
  1. make a group (training-film seg0_group)
  2. add how friends pay you: eSewa + QR screenshot (clips/receive_add.mp4, recorded for this film)
  3. a friend scans the QR and pays you back (training-film seg8_pay)
  4. manage your accounts in My Money (training-film seg7_mymoney)
then the end card. Music is the synthesized ad track (bill-scan-film/music_ad.py, no samples, no licences).

Run: python3 render.py -> build/Jhamgat-Get-Paid.mp4 (+ poster.png). STILL=12,30 renders single frames.
"""
import os
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(BRAND, "bill-scan-film"))
import music_ad  # noqa: E402

W, H, FPS = 1080, 1920, 30
BUILD = os.path.join(HERE, "build")
TMP = os.path.join(BUILD, "tmp")
CLIPS = os.path.join(HERE, "clips")
TF = os.path.join(BRAND, "training-film", "clips")
F_DISPLAY = f"{BRAND}/fonts/Fredoka-JhamgatWordmark.ttf"
F_BOLD = f"{BRAND}/fonts/Quicksand-Bold.ttf"
AVENIR = "/System/Library/Fonts/Avenir Next.ttc"

TEAL, TEAL_DEEP, MINT, CREAM, INK = (8, 104, 93), (2, 66, 65), (139, 234, 196), (252, 247, 239), (24, 34, 37)
ESEWA, ORANGE, BLUE, PURPLE = (65, 161, 72), (255, 107, 61), (47, 107, 255), (122, 90, 248)
WHITE = (255, 255, 255)

# Phone geometry
SH = 1240
SW = int(SH * 1080 / 2400)
BEZEL = 16
PX, PY = (W - SW) // 2 - BEZEL, 590

# (kind, duration, accent, step, title, [(at, caption)], [(clip, in, out, speed)])
SCENES = [
    ("hook", 5.0, MINT, "", "", [], None),
    ("phone", 8.0, PURPLE, "1", "Make a group",
     [(0.0, "Add friends by mobile number"), (4.6, "Name it. Done.")],
     [(f"{TF}/seg0_group.mp4", 2, 8, 2.5), (f"{TF}/seg0_group.mp4", 18, 21, 2.0),
      (f"{TF}/seg0_group.mp4", 25, 27.5, 1.5), (f"{TF}/seg0_group.mp4", 30.5, 33, 1.0)]),
    ("phone", 18.5, ESEWA, "2", "How friends pay you",
     [(0.0, "In Profile, tap How friends pay you"), (3.0, "Pick eSewa, Khalti, IME Pay, Fonepay or your bank"),
      (6.3, "Upload the QR from your wallet app"), (10.9, "Check it's yours, then Save"),
      (14.5, "Friends who owe you see it first")],
     [(f"{CLIPS}/receive_add.mp4", 0.5, 6.5, 2.0), (f"{CLIPS}/receive_add.mp4", 8.5, 18.5, 3.0),
      (f"{CLIPS}/receive_add.mp4", 18.5, 30, 2.5), (f"{CLIPS}/receive_add.mp4", 36.5, 45.8, 2.5),
      (f"{CLIPS}/receive_add.mp4", 46.8, 50.8, 1.0)]),
    ("phone", 9.5, ORANGE, "3", "Friends pay you back",
     [(0.0, "They open the bill and tap Pay"), (2.0, "Scan your QR in their own bank app"),
      (5.0, "Tap I've paid. You just confirm.")],
     [(f"{TF}/seg8_pay.mp4", 8, 10, 1.0), (f"{TF}/seg8_pay.mp4", 16, 19.5, 1.2),
      (f"{TF}/seg8_pay.mp4", 30, 33.5, 2.0), (f"{TF}/seg8_pay.mp4", 34.2, 37.5, 1.3)]),
    ("phone", 9.5, BLUE, "+", "Manage your accounts",
     [(0.0, "Add cash, bank and wallets"), (6.4, "Every balance in one place. Only you see it.")],
     [(f"{TF}/seg7_mymoney.mp4", 14, 16.5, 1.5), (f"{TF}/seg7_mymoney.mp4", 29, 45.5, 3.5),
      (f"{TF}/seg7_mymoney.mp4", 65.6, 68.8, 1.0)]),
    ("outro", 4.5, MINT, "", "", [], None),
]
STARTS = []
_t = 0.0
for s in SCENES:
    STARTS.append(_t)
    _t += s[1]
TOTAL = _t
NFRAMES = int(round(TOTAL * FPS))
XF = 8  # crossfade frames between scenes


def font(path, size, index=0):
    return ImageFont.truetype(path, size, index=index)


F_TITLE = font(F_DISPLAY, 82)
F_CAP = font(AVENIR, 44, index=2)   # Avenir Next Demi Bold
F_STEP = font(F_DISPLAY, 54)
F_HOOK = font(F_DISPLAY, 104)
F_HOOK2 = font(AVENIR, 50, index=2)


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def wrap(text, f, width):
    words, lines, cur = text.split(), [], ""
    for w_ in words:
        t = (cur + " " + w_).strip()
        if f.getlength(t) <= width or not cur:
            cur = t
        else:
            lines.append(cur)
            cur = w_
    lines.append(cur)
    return lines


def text_layer(lines, f, fill, spacing=1.18, shadow=False, anchor_w=W):
    lh = int(f.size * spacing)
    img = Image.new("RGBA", (anchor_w, lh * len(lines) + 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i, ln in enumerate(lines):
        x = (anchor_w - f.getlength(ln)) / 2
        if shadow:
            d.text((x + 3, i * lh + 4), ln, font=f, fill=(0, 0, 0, 150))
        d.text((x, i * lh), ln, font=f, fill=fill)
    if shadow:
        sh = img.copy()
    return img


def paste(base, layer, xy, alpha=1.0):
    if alpha <= 0:
        return
    if alpha < 1:
        layer = layer.copy()
        a = layer.getchannel("A").point(lambda v: int(v * alpha))
        layer.putalpha(a)
    base.alpha_composite(layer, (int(xy[0]), int(xy[1])))


# ------------------------------------------------------------------ static art


def background(accent):
    """Cream with a soft accent glow at the top and a mint glow behind the phone."""
    y = np.linspace(0, 1, H)[:, None]
    x = np.linspace(0, 1, W)[None, :]
    base = np.array(CREAM, float)
    acc = np.array(accent, float)
    g1 = np.exp(-(((x - 0.5) / 0.55) ** 2 + ((y - 0.05) / 0.22) ** 2))[..., None] * 0.30
    g2 = np.exp(-(((x - 0.5) / 0.45) ** 2 + ((y - 0.68) / 0.3) ** 2))[..., None] * 0.22
    img = base * (1 - g1 - g2) + acc * g1 + np.array(MINT, float) * g2
    return Image.fromarray(img.clip(0, 255).astype(np.uint8)).convert("RGBA")


def round_mask(w, h, r):
    m = Image.new("L", (w * 2, h * 2), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w * 2 - 1, h * 2 - 1], r * 2, fill=255)
    return m.resize((w, h), Image.LANCZOS)


SCREEN_MASK = round_mask(SW, SH, 44)


def phone_shell():
    w, h = SW + 2 * BEZEL, SH + 2 * BEZEL
    pad = 60
    img = Image.new("RGBA", (w + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle([pad + 6, pad + 24, pad + w + 6, pad + h + 24], 62, fill=(2, 40, 38, 110))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(26)))
    ImageDraw.Draw(img).rounded_rectangle([pad, pad, pad + w, pad + h], 60, fill=(22, 28, 30, 255))
    return img, pad


SHELL, SHELL_PAD = phone_shell()
BGS = {}


def step_chip(step, accent):
    s = 96
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, s - 1, s - 1], fill=accent + (255,))
    d.text((s / 2, s / 2 + 2), step, font=F_STEP, fill=WHITE, anchor="mm")
    return img


# ------------------------------------------------------------------ video sources


def prep_screen(i, segs):
    """Trim + speed + concat the scene's recordings to one SWxSH 30 fps file; returns its path."""
    out = os.path.join(TMP, f"scene{i}.mp4")
    if os.path.exists(out):
        return out
    args, parts = ["ffmpeg", "-y", "-loglevel", "error"], []
    for k, (src, a, b, sp) in enumerate(segs):
        args += ["-i", src]
        parts.append(f"[{k}:v]fps={FPS},trim=start={a}:end={b},setpts=(PTS-STARTPTS)/{sp},fps={FPS},scale={SW}:{SH}:flags=lanczos,setsar=1[v{k}]")
    fc = ";".join(parts) + ";" + "".join(f"[v{k}]" for k in range(len(segs))) + f"concat=n={len(segs)}:v=1:a=0[out]"
    subprocess.run(args + ["-filter_complex", fc, "-map", "[out]", "-an", "-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p", out],
                   check=True)
    return out


def prep_hook():
    out = os.path.join(TMP, "hook.mp4")
    if not os.path.exists(out):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", os.path.join(CLIPS, "hook_raw.mp4"), "-vf", f"fps={FPS}",
                        "-an", "-c:v", "libx264", "-crf", "12", "-pix_fmt", "yuv420p", out], check=True)
    return out


class Reader:
    """Sequential raw-frame reader; holds the last frame past the end."""

    def __init__(self, path, w, h):
        self.w, self.h = w, h
        self.p = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-i", path, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                                  stdout=subprocess.PIPE)
        self.last = None
        self.n = -1

    def get(self, n):
        while self.n < n:
            buf = self.p.stdout.read(self.w * self.h * 3)
            if len(buf) < self.w * self.h * 3:
                break
            self.last = Image.frombytes("RGB", (self.w, self.h), buf)
            self.n += 1
        return self.last


def probe_size(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height", "-of", "csv=p=0", path],
                         capture_output=True, text=True, check=True).stdout.strip().split(",")
    return int(out[0]), int(out[1])


# ------------------------------------------------------------------ scene renderers


def render_hook(reader, local, dur):
    src = reader.get(int(local * FPS))
    sw, sh = src.size
    cw = int(sh * 9 / 16)
    p = ease(local / dur)
    cx = sw * (0.40 + 0.33 * p)            # drift towards the friend who takes out his phone
    x0 = int(max(0, min(sw - cw, cx - cw / 2)))
    zoom = 1.0 + 0.06 * p
    ch, cw2 = int(sh / zoom), int(cw / zoom)
    y0 = (sh - ch) // 2
    x0 += (cw - cw2) // 2
    img = src.crop((x0, y0, x0 + cw2, y0 + ch)).resize((W, H), Image.LANCZOS).convert("RGBA")
    # bottom gradient for the words
    grad = np.zeros((H, W, 4), np.uint8)
    a = (np.clip((np.arange(H) - H * 0.45) / (H * 0.55), 0, 1) ** 1.3 * 215).astype(np.uint8)
    grad[..., 3] = a[:, None]
    grad[..., :3] = (2, 30, 28)
    img.alpha_composite(Image.fromarray(grad, "RGBA"))
    t1, t2 = ease((local - 0.5) / 0.5), ease((local - 2.0) / 0.5)
    l1 = text_layer(["Paid for", "everyone?"], F_HOOK, CREAM, spacing=1.05)
    paste(img, l1, (0, 1290 + 40 * (1 - t1)), t1)
    l2 = text_layer(wrap("Here's how friends pay you back, without the awkward ask.", F_HOOK2, 900), F_HOOK2, MINT)
    paste(img, l2, (0, 1540 + 30 * (1 - t2)), t2)
    return img


def render_phone(i, reader, local, dur):
    kind, _, accent, step, title, caps, _ = SCENES[i]
    if i not in BGS:
        BGS[i] = background(accent)
    img = BGS[i].copy()
    # header
    tin = ease(local / 0.45)
    chip = step_chip(step, accent)
    tl = text_layer(wrap(title, F_TITLE, 960), F_TITLE, INK, spacing=1.05)
    paste(img, chip, ((W - chip.width) / 2, 120 - 30 * (1 - tin)), tin)
    paste(img, tl, (0, 240 - 30 * (1 - tin)), tin)
    th = int(F_TITLE.size * 1.05) * len(wrap(title, F_TITLE, 960))
    # caption (cross-fades between beats)
    cur = None
    for k, (at, txt) in enumerate(caps):
        if local >= at:
            cur = (k, at, txt)
    if cur:
        k, at, txt = cur
        a = ease((local - at) / 0.3)
        lay = text_layer(wrap(txt, F_CAP, 900), F_CAP, accent if sum(accent) < 400 else TEAL_DEEP)
        paste(img, lay, (0, 250 + th + 18 + 16 * (1 - a)), a)
    # phone, rising in
    pin = ease(local / 0.55)
    oy = PY + 120 * (1 - pin)
    paste(img, SHELL, (PX - SHELL_PAD, oy - SHELL_PAD), pin)
    scr = reader.get(int(local * FPS)).convert("RGBA")
    scr.putalpha(SCREEN_MASK)
    paste(img, scr, (PX + BEZEL, oy + BEZEL), pin)
    return img


LOGO = Image.open(os.path.join(BRAND, "png", "jhamgat-logo-reverse-transparent-2048.png")).convert("RGBA")
LOGO = LOGO.resize((760, int(LOGO.height * 760 / LOGO.width)), Image.LANCZOS)


def render_outro(local, dur):
    y = np.linspace(0, 1, H)[:, None, None]
    arr = np.array(TEAL, float) * (1 - y) + np.array(TEAL_DEEP, float) * y
    img = Image.fromarray(np.broadcast_to(arr, (H, W, 3)).astype(np.uint8)).convert("RGBA")
    a = ease(local / 0.5)
    k = 0.92 + 0.08 * a
    lg = LOGO.resize((int(LOGO.width * k), int(LOGO.height * k)), Image.LANCZOS)
    paste(img, lg, ((W - lg.width) / 2, 560 - lg.height / 2 + 140), a)
    b = ease((local - 0.7) / 0.5)
    l1 = text_layer(["Split bills.", "Get paid back."], font(F_DISPLAY, 92), CREAM, spacing=1.08)
    paste(img, l1, (0, 1080 + 30 * (1 - b)), b)
    c = ease((local - 1.4) / 0.5)
    pill = Image.new("RGBA", (W, 130), (0, 0, 0, 0))
    d = ImageDraw.Draw(pill)
    txt = "Free on Google Play"
    fw = F_CAP.getlength(txt) + 120
    d.rounded_rectangle([(W - fw) / 2, 10, (W + fw) / 2, 120], 55, fill=MINT)
    d.text((W / 2, 65), txt, font=F_CAP, fill=TEAL_DEEP, anchor="mm")
    paste(img, pill, (0, 1380), c)
    l3 = text_layer(["Jhamgat never moves your money or asks for your bank login."], font(AVENIR, 32), (200, 230, 222))
    paste(img, l3, (0, 1740), c)
    return img


# ------------------------------------------------------------------ main loop


def scene_at(t):
    for i in range(len(SCENES) - 1, -1, -1):
        if t >= STARTS[i] - 1e-9:
            return i
    return 0


READERS = {}


def scene_frame(i, local):
    kind, dur = SCENES[i][0], SCENES[i][1]
    if kind == "hook":
        if i not in READERS:
            p = prep_hook()
            READERS[i] = Reader(p, *probe_size(p))
        return render_hook(READERS[i], local, dur)
    if kind == "phone":
        if i not in READERS:
            READERS[i] = Reader(prep_screen(i, SCENES[i][6]), SW, SH)
        return render_phone(i, READERS[i], local, dur)
    return render_outro(local, dur)


LAST = {}


def frame(n):
    t = n / FPS
    i = scene_at(t)
    local = t - STARTS[i]
    img = scene_frame(i, local)
    LAST[i] = img
    nf = int(local * FPS)
    if i > 0 and nf < XF and (i - 1) in LAST:
        img = Image.blend(LAST[i - 1], img, (nf + 1) / (XF + 1))
    return img.convert("RGB")


def audio(path):
    sr = music_ad.SR
    mix = music_ad.score(TOTAL, drop=STARTS[1], break_at=STARTS[-1] - 1.0, hit_at=STARTS[-1])

    def tone(f, dur, g):
        tt = np.arange(int(dur * sr)) / sr
        return np.sin(2 * np.pi * f * tt) * np.exp(-tt / (dur / 3)) * g

    saved = STARTS[2] + 14.5          # eSewa card appears
    paid = STARTS[3] + 7.2            # "Done! We told Bikash"
    for at, snd in ((saved, tone(1568, 0.25, 0.35)), (saved + 0.12, tone(2093, 0.6, 0.3)),
                    (paid, tone(1568, 0.25, 0.3)), (paid + 0.12, tone(2093, 0.6, 0.28))):
        i = int(at * sr)
        mix[:, i:i + len(snd)] += snd[: mix.shape[1] - i]
    mix = mix[:, : int(TOTAL * sr)]
    fade = int(0.6 * sr)
    mix[:, -fade:] *= np.linspace(1, 0, fade)
    st = (mix / max(np.max(np.abs(mix)), 1e-9) * 0.92).T
    raw = path.replace(".wav", "_raw.wav")
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((st * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-14:TP=-1.0:LRA=9", "-ar", "44100", path], check=True)


def main():
    os.makedirs(TMP, exist_ok=True)
    still = os.environ.get("STILL")
    if still:
        want = sorted(int(float(s) * FPS) for s in still.split(","))
        for n in range(want[-1] + 1):
            f = frame(n)
            if n in want:
                f.save(os.path.join(BUILD, f"still-{n / FPS:.1f}.png"))
        return
    silent = os.path.join(BUILD, "Jhamgat-Get-Paid-silent.mp4")
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", str(FPS),
                          "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", silent],
                         stdin=subprocess.PIPE)
    for n in range(NFRAMES):
        f = frame(n)
        p.stdin.write(f.tobytes())
        if n == int((STARTS[2] + 16) * FPS):
            f.save(os.path.join(BUILD, "poster.png"))
        if n % 150 == 0:
            print(f"{n / FPS:.0f}s / {TOTAL:.0f}s", flush=True)
    p.stdin.close()
    p.wait()
    wav = os.path.join(BUILD, "music.wav")
    audio(wav)
    out = os.path.join(BUILD, "Jhamgat-Get-Paid.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", wav, "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
                    "-shortest", "-movflags", "+faststart", out], check=True)
    print("wrote", out)


if __name__ == "__main__":
    main()
