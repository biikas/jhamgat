"""Jhamgat feature stories: 1080x1920 cards for the official account's story row, one per feature.

Real app screens (training-film clips and the Stories ad recordings) sit in a phone; big English headline with a
Nepali line. The story viewer draws its header over the top ~180 px and a note at the bottom, so both stay clear.
Run: python3 render.py -> build/01-welcome.jpg ...
"""
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
BRAND = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(BRAND, "bill-scan-film"))
import render as R  # noqa: E402  fonts, Devanagari, wrap

W, H = 1080, 1920
BUILD = os.path.join(HERE, "build")
TRAIN = os.path.join(BRAND, "training-film", "clips")
REC = os.environ.get("REC", "/tmp/claude-501/tv")
MINT, CREAM = R.MINT, R.CREAM

# (file, headline, Nepali, line, (clip, seconds) or None, colour)
CARDS = [
    ("01-welcome", "Welcome to Jhamgat", "नमस्ते! झमगटमा स्वागत छ", "Plan with friends, split bills fairly and know who's paid. Tap to see how ›", None, (8, 104, 93)),
    ("02-plan", "Plan an outing", "साथीहरूसँग भेट्ने योजना", "What, when and where. Friends tap Going, Maybe or Not going.", (f"{TRAIN}/seg6_plan.mp4", 30.9), (122, 90, 248)),
    ("03-chat", "Chat with your group", "समूहमा गफ गर्नुहोस्", "Plans and bills show up right in the chat.", (f"{TRAIN}/seg3_chat.mp4", 23.9), (47, 107, 255)),
    ("04-scan", "Scan the bill", "बिल स्क्यान गर्नुहोस्", "Jhamgat reads every item. Tap who had what.", (f"{TRAIN}/seg5_bill.mp4", 48.8), (255, 107, 61)),
    ("05-split", "Everyone pays their share", "सबैको भाग, ठीक हिसाब", "Equal or different amounts. VAT and service charge shared fairly.", (f"{TRAIN}/seg5_bill.mp4", 81.4), (230, 57, 155)),
    ("06-pay", "Pay back with a QR", "QR स्क्यान गरेर तिर्नुहोस्", "Scan your friend's QR in your bank app, then tap I've paid.", (f"{TRAIN}/seg8_pay.mp4", 17.2), (8, 143, 120)),
    ("07-paid", "Know who's paid", "कसले तिर्यो, थाहा पाउनुहोस्", "Your friend confirms the money arrived. No awkward reminders.", (f"{TRAIN}/seg8_pay.mp4", 37.7), (18, 183, 106)),
    ("08-dashboard", "Your Dashboard", "के बाँकी छ, एकै नजरमा", "Money to get back, money to pay, and what needs you.", (f"{TRAIN}/seg2_dashboard.mp4", 7.0), (10, 143, 120)),
    ("09-mymoney", "My Money", "मेरो पैसा, मेरो हिसाब", "A private tracker for cash, bank and wallets. Only you can see it.", (f"{TRAIN}/seg7_mymoney.mp4", 66.1), (59, 91, 219)),
    ("10-stories", "New! Stories", "तपाईंको दिन, तपाईंको कथा", "Photos and 10-second videos for 24 hours, with filters, Nepali stickers and polls.", (f"{REC}/sH.mp4", 3.3), (230, 57, 155)),
    ("11-seen", "See who watched", "कसले हेर्यो, कति बजे हेर्यो", "Reactions and replies arrive in your chat.", (f"{REC}/sH.mp4", 8.3), (122, 90, 248)),
    ("12-themes", "48 chat themes", "दशैंदेखि ग्यालेक्सीसम्म", "Pick a theme; everyone in the chat sees it.", (f"{REC}/sI.mp4", 4.5), (94, 53, 177)),
    ("13-invite", "Bring your friends", "साथीहरूलाई पनि बोलाउनुहोस्", "Chats › add people, or share jhamgat.com. Free voice calls and PIN chat lock too.", None, (8, 104, 93)),
]

SCREEN_H = 1000
SCREEN_W = int(SCREEN_H * 1080 / 2400)
BEZEL = 14


def lighten(c, k):
    return tuple(int(v + (255 - v) * k) for v in c)


def darken(c, k):
    return tuple(int(v * (1 - k)) for v in c)


def background(c):
    g = np.linspace(0, 1, H)[:, None]
    top, bot = np.array(lighten(c, 0.12)), np.array(darken(c, 0.35))
    arr = (top * (1 - g) + bot * g)[:, None, :].repeat(W, axis=1).reshape(H, W, 3)
    img = Image.fromarray(arr.astype("uint8")).convert("RGBA")
    deco = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(deco)
    d.ellipse((-360, 1180, 560, 2100), fill=lighten(c, 0.35) + (40,))
    d.ellipse((640, -280, 1420, 500), fill=(255, 255, 255, 30))
    d.ellipse((760, 1500, 1260, 2000), fill=(255, 255, 255, 18))
    img.alpha_composite(deco.filter(ImageFilter.GaussianBlur(2)))
    return img


def grab(clip, t):
    out = "/tmp/claude-501/tv/fs_frame.png"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(t), "-i", clip, "-frames:v", "1", out], check=True)
    return Image.open(out).convert("RGB")


def phone(shot):
    pad = 60
    pw, ph = SCREEN_W + 2 * BEZEL, SCREEN_H + 2 * BEZEL
    img = Image.new("RGBA", (pw + 2 * pad, ph + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 24, pad + pw, pad + ph + 24), radius=62, fill=(0, 0, 0, 110))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(30)))
    ImageDraw.Draw(img).rounded_rectangle((pad, pad, pad + pw, pad + ph), radius=60, fill=(22, 24, 32, 255))
    scr = shot.resize((SCREEN_W, SCREEN_H), Image.LANCZOS)
    mask = Image.new("L", (SCREEN_W, SCREEN_H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN_W, SCREEN_H), radius=48, fill=255)
    img.paste(scr, (pad + BEZEL, pad + BEZEL), mask)
    return img


def soft(img, box, radius, alpha):
    """A translucent white rounded box (ImageDraw on its own doesn't blend)."""
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle(box, radius=radius, fill=(255, 255, 255, alpha))
    img.alpha_composite(layer)


def centered_text(img, y, text, f, fill, width=940, gap=10):
    d = ImageDraw.Draw(img)
    lines = R.wrap(text, f, width)
    for j, line in enumerate(lines):
        d.text((W / 2, y + j * (f.size + gap)), line, font=f, fill=fill, anchor="mt")
    return y + len(lines) * (f.size + gap)


def card(i, name, en, ne, line, src, c):
    img = background(c)
    d = ImageDraw.Draw(img)
    # Brand row and the step, under the viewer's header.
    logo = Image.open(f"{BRAND}/png/jhamgat-symbol-1024.png").convert("RGBA").resize((54, 54), Image.LANCZOS)
    img.alpha_composite(logo, (W // 2 - 175, 204))
    d.text((W // 2 - 110, 231), "Jhamgat", font=R.font("display", 40), fill="white", anchor="lm")
    soft(img, (W // 2 + 85, 210, W // 2 + 195, 252), 21, 60)
    d.text((W // 2 + 140, 231), f"{i + 1}/{len(CARDS)}", font=R.font("bold", 24), fill="white", anchor="mm")
    hero = src is None
    y = 330 if not hero else 640
    y = centered_text(img, y, en, R.font("display", 104 if hero or len(en) < 18 else 86), "white")
    nimg = R.deva.text_img(ne, 52 if not hero else 60, fill=MINT)
    img.alpha_composite(nimg.convert("RGBA"), ((W - nimg.width) // 2, y + 10))
    y += nimg.height + 34
    if hero:
        if i == 0:
            icon = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((260, 260), Image.LANCZOS)
            img.alpha_composite(icon, ((W - 260) // 2, 330))
            for k, (emo, txt) in enumerate([("🎉", "Plan"), ("🧾", "Split"), ("✅", "Paid")]):
                x = W / 2 + (k - 1) * 300
                soft(img, (x - 125, y + 40, x + 125, y + 150), 30, 45)
                d.text((x, y + 95), txt, font=R.font("bold", 40), fill="white", anchor="mm")
            y += 200
        else:
            icon = Image.open(f"{BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((260, 260), Image.LANCZOS)
            img.alpha_composite(icon, ((W - 260) // 2, 330))
            d.rounded_rectangle((W / 2 - 300, y + 30, W / 2 + 300, y + 140), radius=55, fill=MINT)
            d.text((W / 2, y + 85), "jhamgat.com", font=R.font("bold", 46), fill=darken(c, 0.4), anchor="mm")
            y += 190
        centered_text(img, y + 20, line, R.font("demi", 40), CREAM, width=860)
        return img.convert("RGB")
    ph = phone(grab(*src))
    top = y - 30
    img.alpha_composite(ph, ((W - ph.width) // 2, top))
    by = top + ph.height - 40
    # The line under the phone, on a soft pill so it reads over the background circles.
    f = R.font("demi", 34)
    lines = R.wrap(line, f, 880)
    hh = len(lines) * (f.size + 8) + 36
    pill = Image.new("RGBA", (W, hh), (0, 0, 0, 0))
    ImageDraw.Draw(pill).rounded_rectangle((70, 0, W - 70, hh), radius=hh // 2 if len(lines) == 1 else 34, fill=(0, 0, 0, 70))
    img.alpha_composite(pill, (0, by))
    centered_text(img, by + 18, line, f, "white", width=880, gap=8)
    return img.convert("RGB")


def main():
    os.makedirs(BUILD, exist_ok=True)
    only = os.environ.get("ONLY")
    for i, (name, en, ne, line, src, c) in enumerate(CARDS):
        if only and only not in name:
            continue
        img = card(i, name, en, ne, line, src, c)
        img.save(os.path.join(BUILD, name + ".jpg"), quality=90)
        print("wrote", name)


if __name__ == "__main__":
    main()
