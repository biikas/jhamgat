"""Film 1: "Ask Jhamgat" — 30 s vertical (1080x1920 @30fps).

Hook: the group chat where nobody decides. Then the real app: ask in your own words, it picks and says why,
real places open now, it remembers the follow-up, it understands Romanised Nepali, plan it with the group.
Run: python3 film_ask.py  ->  build/Jhamgat-Ask-Jhamgat.mp4   (FRAMES=45,200 renders stills)
"""
import math

from PIL import Image, ImageDraw, ImageFilter

import engine as E
from engine import W, H, FPS, BEAT, ORANGE, CORAL, PINK, BLUE, PURPLE, TEAL, AMBER, INK, INK2, MINT, CREAM

DROP, BREAK, HIT, TOTAL = 3.0, 24.0, 25.0, 30.0
# (start, end, English, Nepali, shots, callout (shot, box) or None, accent)
SCENES = [
    (0.0, 3.0, "8 friends. No plan.", "कहाँ जाने? कसैलाई थाहा छैन।", "hook", None, ORANGE),
    (3.0, 6.0, "Just ask Jhamgat", "आफ्नै शब्दमा सोध्नुहोस्", ["c00_ask_intro"], ("c00_ask_intro", (0, 560, 1080, 1370)), ORANGE),
    (6.0, 10.0, "It picks. And says why.", "राम्रो ठाउँ छान्छ, किन भनेर पनि भन्छ", ["c03_answer_top"], ("c03_answer_top", (40, 365, 1000, 1065)), PINK),
    (10.0, 13.5, "Real places. Open now.", "नजिकै, अहिले खुला", ["c02_answer"], ("c02_answer", (36, 870, 712, 1545)), BLUE),
    (13.5, 17.0, "Ask again. It remembers.", "फेरि सोध्नुहोस्, कुरा सम्झन्छ", ["c05_followup_top"], ("c05_followup_top", (36, 760, 1044, 1500)), PURPLE),
    (17.0, 20.5, "Type it in Nepali too", "नेपालीमै लेख्नुहोस्, बुझ्छ", ["c06_nepali_typed", "c07_nepali_answer"], ("c07_nepali_answer", (36, 240, 1044, 1080)), AMBER),
    (20.5, 24.0, "Plan it with your group", "साथीहरूसँग एकै ट्यापमा प्लान", ["b03_place", "b05_plan_form"], ("b05_plan_form", (36, 236, 1044, 1215)), TEAL),
    (24.0, 25.0, "", "", ["b05_plan_form"], None, TEAL),
    (25.0, 30.0, "outro", "", None, None, ORANGE),
]
BG = E.background(pill="Ask Jhamgat")

CHAT = [  # (who, text, mine, colour)
    ("Anish", "Saturday dinner? All 8 of us", False, (47, 107, 255)),
    ("Priya", "Kaha jane ta?", False, (236, 72, 153)),
    ("Sujan", "Jaha pani 😅", False, (245, 158, 11)),
    ("You", "Timi nai bhana na", True, None),
    ("Rima", "Same place feri? 🙄", False, (122, 90, 248)),
]
_bubbles = {}


def bubble(i):
    if i in _bubbles:
        return _bubbles[i]
    who, text, mine, col = CHAT[i]
    text = text.replace(" 😅", "").replace(" 🙄", "")  # no colour-emoji font in PIL; keep it clean
    f, nf = E.font("SemiBold", 44), E.font("Bold", 28)
    tw = f.getlength(text)
    bw = int(tw + 64)
    bh = 92 + (0 if mine else 40)
    img = Image.new("RGBA", (bw + 40, bh + 40), (0, 0, 0, 0))
    sh = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((20, 26, 20 + bw, 26 + bh), radius=36, fill=(60, 25, 10, 60))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(12)))
    d = ImageDraw.Draw(img)
    fill = (255, 107, 61) if mine else (255, 255, 255)
    d.rounded_rectangle((20, 20, 20 + bw, 20 + bh), radius=36, fill=fill)
    y = 20 + 18
    if not mine:
        d.text((52, y), who, font=nf, fill=col)
        y += 38
    d.text((52, y), text, font=f, fill="white" if mine else INK)
    _bubbles[i] = img
    return img


def hook(img, t):
    # a phone-sized chat card with messages popping in on the beats
    card = Image.new("RGBA", (900, 1040), (0, 0, 0, 0))
    sh = Image.new("RGBA", card.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((30, 46, 870, 1010), radius=56, fill=(60, 25, 10, 70))
    card.alpha_composite(sh.filter(ImageFilter.GaussianBlur(26)))
    d = ImageDraw.Draw(card)
    d.rounded_rectangle((30, 30, 870, 990), radius=56, fill=(244, 240, 236))
    d.rounded_rectangle((30, 30, 870, 160), radius=56, fill=(255, 255, 255))
    d.rectangle((30, 110, 870, 160), fill=(255, 255, 255))
    d.ellipse((66, 58, 146, 138), fill=ORANGE)
    d.text((106, 98), "WG", font=E.font("Black", 32), fill="white", anchor="mm")
    d.text((166, 66), "Weekend Gang", font=E.font("ExtraBold", 38), fill=INK)
    d.text((166, 112), "Anish, Priya, Sujan, Rima +3", font=E.font("Medium", 26), fill=INK2)
    y = 196
    for i in range(len(CHAT)):
        u = t - (0.15 + i * 0.42)
        b = bubble(i)
        if u > 0:
            mine = CHAT[i][2]
            x = 870 - b.width - 10 if mine else 40
            k = E.back(u / 0.28)
            lay = E.scaled(b, 0.7 + 0.3 * k)
            E.paste(card, lay, (x + (b.width - lay.width) * (1 if mine else 0), y + (b.height - lay.height)), min(1, u * 6))
        y += b.height - 14
    # typing dots after the last message
    u = t - (0.15 + len(CHAT) * 0.42)
    if u > 0:
        for j in range(3):
            r = 9 + 4 * max(0, math.sin((t * 7) - j * 0.9))
            d.ellipse((80 + j * 34 - r, y + 40 - r, 80 + j * 34 + r, y + 40 + r), fill=(150, 145, 160))
    E.paste_center(img, card, W / 2, 1250, min(1, t * 5), 1.04 + 0.06 * E.ease(t / 0.4))


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(SCENES) if s[0] <= t + 1e-9)
    start, end, en, ne, shots, call, color = SCENES[i]
    local, dur = t - start, end - start
    if en == "outro":
        return E.end_card(local, dur, [("Ask.", (255, 190, 150)), ("Pick.", CREAM), ("Go.", (255, 140, 110))],
                          "कहाँ जाने? झमगटलाई सोध्नुहोस्।", "Get it on Google Play", "Free · Ask Jhamgat is in the Explore tab")
    img = BG.copy()
    if shots == "hook":
        hook(img, local)
    else:
        E.shot_scene(img, t, local, dur, shots, call, color, first=(i == 1))
    if en:
        E.headline_on(img, en, ne, color, local, dur)
    if t >= DROP and i != 7:
        E.flash(img, local)
    if i == 7:  # break: slow push-in while the riser builds
        z = 1 + 0.05 * E.ease(local / dur)
        img = E.scaled(img, z).crop((int((W * z - W) / 2), int((H * z - H) / 2), int((W * z - W) / 2) + W, int((H * z - H) / 2) + H))
    return img


if __name__ == "__main__":
    E.render("Jhamgat-Ask-Jhamgat", frame, TOTAL, DROP, BREAK, HIT, poster_t=8.0)
