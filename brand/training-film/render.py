"""How to use Jhamgat: a 1920x1080 @30fps training video built from real screen recordings of the app.

Each step: the recording plays in a phone on the right; the left shows the step title, the steps as a checklist
and the narration as a caption. Voice-over is macOS `say` (Aman, Indian English); the music is a calm synthesized
bed (no samples, no licences). Clips come from `adb shell screenrecord` (demo data on the local dev API).

Run: python3 render.py            -> build/Jhamgat-How-to-use.mp4 and build/Jhamgat-How-to-use-no-voice.mp4
     STILL=42 python3 render.py   -> build/still.png (frame at 42 s)
"""
import os
import re
import subprocess
import sys
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(BRAND, "bill-scan-film"))
import music_ad  # noqa: E402  (pad / pluck synths)

W, H, FPS = 1920, 1080, 30
CLIPS = os.environ.get("CLIPS", os.path.join(HERE, "clips"))
BUILD = os.path.join(HERE, "build")
VOICE = os.environ.get("VOICE", "Aman")
F_DISPLAY = f"{BRAND}/fonts/Fredoka-JhamgatWordmark.ttf"
AVENIR = "/System/Library/Fonts/Avenir Next.ttc"
TEAL, TEAL_DEEP, MINT = (8, 104, 93), (2, 66, 65), (139, 234, 196)
INK, INK2 = (17, 24, 39), (91, 100, 117)
ORANGE, BLUE, PURPLE, PINK = (255, 107, 61), (47, 107, 255), (122, 90, 248), (230, 60, 140)

# (title, steps, narration, [(clip, in, out, speed)], accent)
STEPS = [
    ("Sign in", ["Tap Get started", "Enter your mobile number", "Type the 6-digit code", "Pick a photo or avatar"],
     "Open Jhamgat and tap Get started. Enter your mobile number, then type the six digit code we send you by SMS. "
     "Pick a photo, or one of our Nepali avatars, and you are in.",
     [("seg1_signin", 2, 12.5, 1), ("seg1_signin", 17, 30, 1)], TEAL),
    ("Your Dashboard", ["Money you'll get back", "Money you need to pay", "Things that need you", "Upcoming plans"],
     "The Dashboard shows everything at a glance. How much you will get back, how much you need to pay, "
     "the things that need you, and your upcoming plans.",
     [("seg2_dashboard", 0.5, 16.5, 1)], BLUE),
    ("Create a group", ["Chats, then the add-people button", "Add friends by mobile number", "Name the group",
                        "Tap Create group"],
     "To start a group, open Chats and tap the add people button. Add friends by their mobile number, "
     "or allow contacts to find them. Give the group a name, and tap Create group.",
     [("seg0_group", 1, 8, 1), ("seg0_group", 11, 33, 1.15)], PURPLE),
    ("Chat with your group", ["Reply to plans: Going, Maybe, Not going", "Send messages like any chat"],
     "Every group has its own chat. Reply to plans with Going, Maybe, or Not going, "
     "and send messages, just like any chat app.",
     [("seg3_chat", 0, 7, 1), ("seg3_chat", 9, 13, 1), ("seg3_chat", 18.5, 23, 1)], BLUE),
    ("Plan an outing", ["Tap +, then Plan an outing", "Add what, when and where", "Post it to the chat"],
     "To plan an outing, tap plus, then Plan an outing. Add what, when and where, and post it to the chat. "
     "Everyone can tell you if they are coming.",
     [("seg6_plan", 0, 14, 1), ("seg6_plan", 19.5, 30, 1)], PURPLE),
    ("Add a bill: scan it", ["Tap +, then Add a bill", "Scan, or pick the photo", "Tap who had each item",
                              "Check who's in, then Add bill"],
     "Paid for everyone? Tap plus, then Add a bill. Tap Scan, or pick the bill photo from your gallery. "
     "Jhamgat reads every item, with VAT and service charge. Tap who had each item, then Use this split. "
     "Check who is in, and tap Add bill. Everyone is told their share.",
     [("seg5_bill", 1, 12, 1), ("seg5_bill", 17, 20, 1), ("seg5_bill", 23, 34, 1), ("seg5_bill", 34, 62, 1.3),
      ("seg5_bill", 62, 92, 1.1)], ORANGE),
    ("Pay a friend back", ["Open the bill, tap Pay", "Scan their QR in your bank app", "Tap I've paid"],
     "When you owe a friend, open the bill and tap Pay. Scan their QR code in your bank or wallet app, "
     "then come back and tap I have paid. Your friend is asked to confirm.",
     [("seg8_pay", 3, 24, 1.1), ("seg8_pay", 25.5, 40, 1)], TEAL),
    ("Confirm a payment", ["Check your bank or wallet first", "Tap Yes, I got it", "The bill is settled"],
     "When a friend says they paid you, check your bank or wallet first. If the money arrived, "
     "tap Yes, I got it. That's it, the payment is settled.",
     [("seg4_confirm", 0, 18, 1)], TEAL),
    ("My Money", ["Private: only you can see it", "Add cash, bank and wallets", "Record daily expenses",
                  "See where your money goes"],
     "My Money is your private money diary. Only you can see it. Add your cash, bank and wallets, "
     "then record daily expenses in a few taps. Your share of group bills is added for you, "
     "and Stats show where your money goes.",
     [("seg7_mymoney", 0, 18, 1.1), ("seg7_mymoney", 25, 43.6, 1.2), ("seg7_mymoney", 53, 99, 1.15)], BLUE),
    ("Home and Profile", ["Share moments on Home", "Add your payment QR in Profile"],
     "Share moments with your contacts on Home. In Profile, add your payment QR under How friends pay you, "
     "so friends can pay you back in seconds.",
     [("seg9_home", 0, 14, 1), ("seg10_profile", 0, 16, 1)], PINK),
]
INTRO_VO = ("Welcome to Jhamgat. In the next few minutes, you will learn how to split bills, "
            "plan outings, and keep track of your money, with friends.")
OUTRO_VO = "That's it! Split bills fairly, plan together, and know where your money goes. Enjoy Jhamgat!"
# Sign-in shows the dev build's "Dev code" box; blur it (source seconds, screen rows of the 1080x2400 recording).
BLUR = {"seg1_signin": (11.5, 19.5, 1110, 1430)}

LEAD, TAIL = 0.6, 1.0     # silence before / after each step's voice
INTRO_LEN, OUTRO_LEN = 7.0, 7.0

_fonts = {}


def font(kind, size):
    if (kind, size) not in _fonts:
        _fonts[(kind, size)] = ImageFont.truetype(F_DISPLAY, size) if kind == "display" else \
            ImageFont.truetype(AVENIR, size, index={"bold": 0, "demi": 2, "medium": 5, "regular": 7}[kind])
    return _fonts[(kind, size)]


def ease(x):
    x = max(0.0, min(1.0, x))
    return 1 - (1 - x) ** 3


# ---------- voice ----------
def voice(name, text):
    os.makedirs(os.path.join(BUILD, "vo"), exist_ok=True)
    aiff, wav_ = os.path.join(BUILD, "vo", name + ".aiff"), os.path.join(BUILD, "vo", name + ".wav")
    subprocess.run(["say", "-v", VOICE, "-r", "165", "-o", aiff, text], check=True)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", aiff, "-ar", "44100", "-ac", "1", wav_], check=True)
    with wave.open(wav_) as w:
        data = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float32) / 32768
    return data


def sentences(text):
    return [s.strip() for s in re.split(r"(?<=[.!?])\s+", text) if s.strip()]


# ---------- timeline ----------
def clip_len(pieces):
    return sum((b - a) / s for _, a, b, s in pieces)


def build_timeline():
    tl, t = [], 0.0
    vo = {"intro": voice("intro", INTRO_VO)}
    tl.append(dict(kind="intro", t0=t, t1=t + max(INTRO_LEN, len(vo["intro"]) / 44100 + LEAD + TAIL), vo="intro"))
    t = tl[-1]["t1"]
    for i, (title, steps, narr, pieces, acc) in enumerate(STEPS):
        name = f"step{i + 1}"
        vo[name] = voice(name, narr)
        dur = max(clip_len(pieces) + 0.8, len(vo[name]) / 44100 + LEAD + TAIL)
        tl.append(dict(kind="step", i=i, t0=t, t1=t + dur, vo=name))
        t += dur
    vo["outro"] = voice("outro", OUTRO_VO)
    tl.append(dict(kind="outro", t0=t, t1=t + max(OUTRO_LEN, len(vo["outro"]) / 44100 + LEAD + TAIL), vo="outro"))
    return tl, vo


# ---------- video frames from the recordings ----------
SCREEN_H = 940
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 13
PHONE_W, PHONE_H = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
PHONE_X, PHONE_Y = 1290, (H - PHONE_H) // 2


class ClipReader:
    """Streams one step's pieces as 30fps frames at screen size; holds the last frame when they run out."""

    def __init__(self, pieces):
        self.pieces, self.k, self.proc, self.last, self.src_t = list(pieces), -1, None, None, 0.0
        self._next_piece()

    def _next_piece(self):
        if self.proc:
            self.proc.stdout.close()
            self.proc.wait()
            self.proc = None
        self.k += 1
        if self.k >= len(self.pieces):
            return
        name, a, b, s = self.pieces[self.k]
        self.name, self.a, self.s, self.n = name, a, s, 0
        vf = f"setpts=(PTS-STARTPTS)/{s},fps={FPS},scale=1080:2400"
        self.proc = subprocess.Popen(
            ["ffmpeg", "-loglevel", "error", "-ss", str(a), "-to", str(b), "-i", os.path.join(CLIPS, name + ".mp4"),
             "-vf", vf, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)

    def frame(self):
        while self.proc:
            buf = self.proc.stdout.read(1080 * 2400 * 3)
            if len(buf) == 1080 * 2400 * 3:
                img = Image.frombuffer("RGB", (1080, 2400), buf)
                src = self.a + self.n / FPS * self.s
                self.n += 1
                bl = BLUR.get(self.name)
                if bl and bl[0] <= src <= bl[1]:
                    box = (0, bl[2], 1080, bl[3])
                    img = img.copy()
                    img.paste(img.crop(box).filter(ImageFilter.GaussianBlur(26)), box)
                self.last = img.resize((SCREEN_W, SCREEN_H), Image.LANCZOS)
                return self.last
            self._next_piece()
        return self.last

    def close(self):
        if self.proc:
            self.proc.kill()


_frame_cache = {}


def phone_frame():
    if "f" not in _frame_cache:
        pad = 60
        img = Image.new("RGBA", (PHONE_W + 2 * pad, PHONE_H + 2 * pad), (0, 0, 0, 0))
        sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 18, pad + PHONE_W, pad + PHONE_H + 18), radius=58,
                                             fill=(10, 50, 45, 85))
        img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(26)))
        ImageDraw.Draw(img).rounded_rectangle((pad, pad, pad + PHONE_W, pad + PHONE_H), radius=56, fill=(22, 24, 32, 255))
        mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN_W, SCREEN_H), radius=46, fill=255)
        _frame_cache["f"] = (img, pad, mask)
    return _frame_cache["f"]


# ---------- layout ----------
def background():
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array((236, 248, 244)), np.array((249, 251, 255))
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8"))
    d = ImageDraw.Draw(img, "RGBA")
    d.ellipse((1080, -380, 2240, 640), fill=(139, 234, 196, 45))
    d.ellipse((-360, 760, 520, 1560), fill=(8, 104, 93, 16))
    return img


BG = background()
LOGO = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA")


def logo(size):
    k = ("logo", size)
    if k not in _frame_cache:
        _frame_cache[k] = LOGO.resize((size, size), Image.LANCZOS)
    return _frame_cache[k]


def wrap(d, text, f, width):
    lines, cur = [], ""
    for w in text.split():
        test = (cur + " " + w).strip()
        if d.textlength(test, font=f) <= width:
            cur = test
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def header(d, img):
    img.paste(logo(52), (110, 64), logo(52))
    d.text((176, 66), "Jhamgat", font=font("display", 36), fill=INK)
    d.rounded_rectangle((366, 72, 604, 112), radius=20, fill=TEAL)
    d.text((485, 92), "How to use the app", font=font("demi", 20), fill="white", anchor="mm")


def caption(d, text, a):
    if not text or a <= 0:
        return
    f = font("medium", 30)
    lines = wrap(d, text, f, 1000)[:3]
    h = 34 + 44 * len(lines)
    y0 = 1000 - h
    d.rounded_rectangle((100, y0, 1160, 1000), radius=22, fill=(17, 24, 39, int(225 * a)))
    for i, ln in enumerate(lines):
        d.text((132, y0 + 18 + i * 44), ln, font=f, fill=(255, 255, 255, int(255 * a)))


def progress(d, t, tl):
    steps = [s for s in tl if s["kind"] == "step"]
    x0, x1, y = 110, 1160, 1040
    seg = (x1 - x0) / len(steps)
    for k, s in enumerate(steps):
        a, b = x0 + k * seg + 3, x0 + (k + 1) * seg - 3
        d.rounded_rectangle((a, y, b, y + 6), radius=3, fill=(205, 214, 222))
        p = max(0.0, min(1.0, (t - s["t0"]) / (s["t1"] - s["t0"])))
        if p > 0:
            d.rounded_rectangle((a, y, a + (b - a) * p, y + 6), radius=3, fill=TEAL)


def caption_at(text, vo_len, t_in):
    """The sentence being spoken t_in seconds into the voice (sentences timed by length)."""
    ss = sentences(text)
    total = sum(len(s) for s in ss)
    acc = 0.0
    for s in ss:
        span = len(s) / total * vo_len
        if t_in < acc + span:
            return s
        acc += span
    return ss[-1] if t_in < vo_len + 0.8 else ""


def draw_step(t, sc, tl, vo, reader):
    i = sc["i"]
    title, steps, narr, pieces, acc = STEPS[i]
    lt = t - sc["t0"]
    dur = sc["t1"] - sc["t0"]
    img = BG.copy()
    d = ImageDraw.Draw(img, "RGBA")
    header(d, img)
    a = ease(lt / 0.5)
    dy = int((1 - a) * 24)
    d.text((110, 196 + dy), f"STEP {i + 1} OF {len(STEPS)}", font=font("bold", 26), fill=acc + (int(255 * a),))
    tf = font("display", 76)
    tlines = wrap(d, title, tf, 1060)
    for k, ln in enumerate(tlines):
        d.text((106, 236 + k * 86 + dy), ln, font=tf, fill=INK + (int(255 * a),))
    y = 236 + 86 * len(tlines) + 40
    for k, s in enumerate(steps):
        show = (lt - 0.6) / max(0.1, dur - 2.0) * len(steps)
        ak = ease(show - k + 1) if show > k - 1 else 0.0
        done = show > k + 0.85
        if ak <= 0:
            continue
        cx = 136
        if done:
            d.ellipse((cx - 22, y - 22 + 26, cx + 22, y + 22 + 26), fill=acc + (int(255 * ak),))
            d.line((cx - 9, y + 27, cx - 2, y + 34, cx + 11, y + 19), fill=(255, 255, 255, int(255 * ak)), width=5)
        else:
            d.ellipse((cx - 22, y - 22 + 26, cx + 22, y + 22 + 26), outline=acc + (int(255 * ak),), width=4,
                      fill=(255, 255, 255, int(255 * ak)))
            d.text((cx, y + 26), str(k + 1), font=font("bold", 24), fill=acc + (int(255 * ak),), anchor="mm")
        d.text((178, y + 6), s, font=font("demi", 36), fill=(INK if not done else INK2) + (int(255 * ak),))
        y += 74
    vo_len = len(vo[sc["vo"]]) / 44100
    caption(d, caption_at(narr, vo_len, lt - LEAD), ease(lt / 0.4) * ease((dur - lt) / 0.3))
    progress(d, t, tl)
    # phone
    fr, pad, mask = phone_frame()
    pa = ease(lt / 0.45)
    px, py = PHONE_X, PHONE_Y + int((1 - pa) * 40)
    layer = fr.copy()
    scr = reader.frame()
    if scr is not None:
        layer.paste(scr, (pad + BEZEL, pad + BEZEL), mask)
    if pa < 1:
        layer.putalpha(layer.getchannel("A").point(lambda v: int(v * pa)))
    img.paste(layer, (px - pad, py - pad), layer)
    return img


def draw_card(t, sc, tl, vo, outro):
    lt, dur = t - sc["t0"], sc["t1"] - sc["t0"]
    img = BG.copy()
    d = ImageDraw.Draw(img, "RGBA")
    a = ease(lt / 0.7) * ease((dur - lt) / 0.5)
    L = logo(200)
    l2 = L.copy()
    l2.putalpha(L.getchannel("A").point(lambda v: int(v * a)))
    img.paste(l2, ((W - 200) // 2, 170 + int((1 - ease(lt / 0.7)) * 30)), l2)
    d.text((W // 2, 450), "Jhamgat", font=font("display", 110), fill=INK + (int(255 * a),), anchor="mm")
    if outro:
        lines = [("Split bills fairly.", TEAL), ("Plan together.", PURPLE), ("Know where your money goes.", ORANGE)]
        for k, (s, c) in enumerate(lines):
            ak = ease((lt - 0.6 - k * 0.5) / 0.5) * ease((dur - lt) / 0.5)
            d.text((W // 2, 580 + k * 66), s, font=font("demi", 48), fill=c + (int(255 * ak),), anchor="mm")
        ab = ease((lt - 2.4) / 0.6) * ease((dur - lt) / 0.5)
        d.rounded_rectangle((W // 2 - 300, 820, W // 2 + 300, 896), radius=38, fill=TEAL + (int(255 * ab),))
        d.text((W // 2, 858), "Get it on Google Play", font=font("bold", 34), fill=(255, 255, 255, int(255 * ab)), anchor="mm")
        d.text((W // 2, 944), "jhamgat.com", font=font("demi", 30), fill=INK2 + (int(255 * ab),), anchor="mm")
    else:
        d.text((W // 2, 570), "How to use the app", font=font("demi", 54), fill=TEAL + (int(255 * a),), anchor="mm")
        d.text((W // 2, 640), "A quick training guide in 10 short steps",
               font=font("medium", 32), fill=INK2 + (int(255 * a),), anchor="mm")
        vo_len = len(vo[sc["vo"]]) / 44100
        caption_card(d, caption_at(INTRO_VO, vo_len, lt - LEAD), a)
    return img


def caption_card(d, text, a):
    if not text:
        return
    f = font("medium", 30)
    lines = wrap(d, text, f, 1100)[:2]
    h = 34 + 44 * len(lines)
    x0, x1 = (W - 1200) // 2, (W + 1200) // 2
    d.rounded_rectangle((x0, 990 - h, x1, 990), radius=22, fill=(17, 24, 39, int(225 * a)))
    for i, ln in enumerate(lines):
        d.text((W // 2, 990 - h + 18 + i * 44), ln, font=f, fill=(255, 255, 255, int(255 * a)), anchor="ma")


# ---------- audio ----------
def music(total):
    """Calm bed: soft pad chords and a gentle pluck arpeggio at 84 BPM, no drums."""
    sr, beat = music_ad.SR, 60 / 84
    bar = 4 * beat
    n = int((total + 2) * sr)
    buf = np.zeros((2, n))
    chords = [(45, [57, 60, 64, 69]), (41, [53, 57, 60, 65]), (48, [55, 60, 64, 67]), (43, [55, 59, 62, 67])]
    t, b = 0.0, 0
    while t < total:
        root, notes = chords[b % 4]
        music_ad.place(buf, music_ad.pad(notes, bar + 0.4), t, 0.55)
        tt = np.arange(int(bar * sr)) / sr
        music_ad.place(buf, np.sin(2 * np.pi * music_ad.hz(root - 12) * tt) * np.exp(-tt / 1.6) * 0.18, t)
        for k in range(8):
            note = notes[(k * 3) % 4] + (12 if k % 4 == 3 else 0)
            music_ad.place(buf, music_ad.pluck(note, 0.5), t + k * beat / 2, 0.32, pan=0.3 if k % 2 else -0.3)
        t += bar
        b += 1
    buf = buf[:, : int(total * sr)]
    k = int(2.0 * sr)
    buf[:, -k:] *= np.linspace(1, 0, k)
    buf[:, : int(1.0 * sr)] *= np.linspace(0, 1, int(1.0 * sr))
    return buf / max(np.max(np.abs(buf)), 1e-9)


def write_wav(path, st):
    st = np.clip(st, -1, 1).T
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(44100)
        w.writeframes((st * 32767).astype(np.int16).tobytes())


def audio(tl, vo, total):
    sr = 44100
    n = int(total * sr)
    voice_tr = np.zeros(n)
    for sc in tl:
        v = vo[sc["vo"]]
        i = int((sc["t0"] + LEAD) * sr)
        voice_tr[i: i + len(v)] += v[: max(0, n - i)]
    bed = music(total)[:, :n]
    # duck the music under the voice (smoothed envelope)
    env = np.abs(voice_tr)
    win = int(0.25 * sr)
    env = np.convolve(env, np.ones(win) / win, mode="same")
    duck = 1 - 0.6 * np.clip(env / (env.max() * 0.15 + 1e-9), 0, 1)
    vmax = np.max(np.abs(voice_tr)) + 1e-9
    with_voice = bed * 0.16 * duck + (voice_tr / vmax * 0.85)[None, :]
    no_voice = bed * 0.3
    out = {}
    for name, mix in (("voice", with_voice), ("novoice", no_voice)):
        raw = os.path.join(BUILD, f"track_{name}_raw.wav")
        write_wav(raw, mix)
        fin = os.path.join(BUILD, f"track_{name}.wav")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", "loudnorm=I=-16:TP=-1.5:LRA=11",
                        "-ar", "44100", fin], check=True)
        out[name] = fin
    return out


# ---------- main ----------
def main():
    os.makedirs(BUILD, exist_ok=True)
    tl, vo = build_timeline()
    total = tl[-1]["t1"]
    print(f"total {total:.1f} s, {len(tl)} parts")
    still = os.environ.get("STILL")
    if still:
        t = float(still)
        sc = next(s for s in tl if s["t0"] <= t < s["t1"])
        if sc["kind"] == "step":
            r = ClipReader(STEPS[sc["i"]][3])
            for _ in range(int((t - sc["t0"]) * FPS)):
                r.frame()
            img = draw_step(t, sc, tl, vo, r)
            r.close()
        else:
            img = draw_card(t, sc, tl, vo, sc["kind"] == "outro")
        img.convert("RGB").save(os.path.join(BUILD, "still.png"))
        return
    tracks = audio(tl, vo, total)
    silent = os.path.join(BUILD, "video_silent.mp4")
    enc = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                            "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "19",
                            "-pix_fmt", "yuv420p", silent], stdin=subprocess.PIPE)
    nframes = int(total * FPS)
    reader, cur = None, None
    for f in range(nframes):
        t = f / FPS
        sc = next(s for s in tl if s["t0"] <= t < s["t1"] + 1e-9)
        if sc is not cur:
            if reader:
                reader.close()
            reader = ClipReader(STEPS[sc["i"]][3]) if sc["kind"] == "step" else None
            cur = sc
        img = draw_step(t, sc, tl, vo, reader) if sc["kind"] == "step" else draw_card(t, sc, tl, vo, sc["kind"] == "outro")
        enc.stdin.write(img.convert("RGB").tobytes())
        if f % 300 == 0:
            print(f"{t:6.1f} / {total:.1f} s", flush=True)
    enc.stdin.close()
    enc.wait()
    for name, out in (("voice", "Jhamgat-How-to-use.mp4"), ("novoice", "Jhamgat-How-to-use-no-voice.mp4")):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", silent, "-i", tracks[name], "-c:v", "copy",
                        "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart",
                        os.path.join(BUILD, out)], check=True)
    print("done")


if __name__ == "__main__":
    main()
