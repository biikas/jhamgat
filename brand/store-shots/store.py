"""Google Play phone screenshots (1080x1920): real app screens in a phone, headline on top.

Screens: ../store-shots/raw (local demo server with sample people) and ../explore-campaign/shots (Explore).
Run: python3 store.py  ->  out/01-....png
"""
import os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "explore-campaign"))
import engine as E
from engine import W, H, ORANGE, PINK, BLUE, PURPLE, TEAL, AMBER, CORAL

RAW = os.path.join(HERE, "raw")
OUT = os.path.join(HERE, "out")


def clean_status_bar(img):
    """A tidy status bar (time, full signal, wifi, battery) instead of the emulator's."""
    img = img.convert("RGB")
    bg = img.getpixel((540, 40))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 1080, 78), fill=bg)
    ink = (17, 24, 39)
    d.text((48, 42), "9:41", font=E.font("SemiBold", 40), fill=ink, anchor="lm")
    x = 860  # signal bars
    for i in range(4):
        h = 12 + i * 7
        d.rounded_rectangle((x + i * 14, 56 - h, x + i * 14 + 9, 56), radius=2, fill=ink)
    cx, cy = 945, 58  # wifi
    for r in (30, 20, 10):
        d.pieslice((cx - r, cy - r, cx + r, cy + r), 225, 315, fill=ink)
        d.pieslice((cx - r + 6, cy - r + 6, cx + r - 6, cy + r - 6), 225, 315, fill=bg) if r > 10 else None
    d.rounded_rectangle((985, 26, 1035, 56), radius=8, fill=ink)  # battery
    d.rounded_rectangle((1037, 35, 1042, 47), radius=2, fill=ink)
    return img


def prepare():
    """Copy screens into the engine's shots folder with a clean status bar."""
    names = {}
    for f in os.listdir(RAW):
        if f.endswith(".png"):
            n = "st_" + f[:-4]
            clean_status_bar(Image.open(os.path.join(RAW, f))).save(os.path.join(E.SHOTS, n + ".png"))
            names[f[:-4]] = n
    for n in ("a00_home", "c03_answer_top", "b03_place"):
        clean_status_bar(Image.open(os.path.join(E.SHOTS, n + ".png"))).save(os.path.join(E.SHOTS, "st_" + n + ".png"))
    return names


SLIDES = [  # (file, screen, English, Nepali, accent, pill)
    ("01-plan-together", "st_chat_pokhara", "Plan it with your group", "साथीहरूसँग सजिलै प्लान बनाउनुहोस्", BLUE, "Chats"),
    ("02-split-bills", "st_bills", "Split bills in seconds", "बिल बाँड्न सेकेन्डमै", TEAL, "Bills"),
    ("03-find-places", "st_a00_home", "Find places near you", "नजिकका ठाउँ, एकै ट्यापमा", ORANGE, "Explore"),
    ("04-ask-jhamgat", "st_c03_answer_top", "Just ask. It picks.", "आफ्नै शब्दमा सोध्नुहोस्", PINK, "Ask Jhamgat"),
    ("05-who-owes", "st_money", "Know who owes what", "कसले कति तिर्नुपर्छ, सबै स्पष्ट", CORAL, "Money"),
    ("06-place-details", "st_b03_place", "Photos, hours, directions", "फोटो, समय र बाटो, एकै ठाउँमा", AMBER, "Explore"),
    ("07-share-moments", "st_post", "Share with your friends", "साथीहरूसँग पल बाँड्नुहोस्", PURPLE, "Community"),
    ("08-fair-and-clear", "st_bill", "Every bill, clear and fair", "हरेक रुपैयाँको हिसाब स्पष्ट", TEAL, "Bills"),
]


def slide(screen, en, ne, color, pill):
    img = E.background(W, H, pill=pill)
    d = ImageDraw.Draw(img)
    y = 210
    d.rounded_rectangle((W / 2 - 60, y - 44, W / 2 + 60, y - 32), radius=6, fill=color)
    head = E.headline(en, ne, color, size=74 if len(en) > 24 else 82 if len(en) > 20 else 92)
    img.alpha_composite(head, (0, y))
    top = y + head.height + 40
    ph = E.phone(screen, 1500)
    # Phone runs off the bottom edge, like most store screenshots: more screen, bigger text.
    img.alpha_composite(ph, ((W - ph.width) // 2, top - 40))
    return img


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    prepare()
    for name, screen, en, ne, color, pill in SLIDES:
        slide(screen, en, ne, color, pill).convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)
        print("wrote", name)
