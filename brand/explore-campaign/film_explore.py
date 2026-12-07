"""Film 2: "Explore" — 29.5 s vertical (1080x1920 @30fps).

Hook: hungry right now? The real Browse-nearby tiles pop in. Then: everything near you, momo 400 m away,
open now and top rated, photos/hours/reviews, ideas for the weekend, directions in one tap.
Run: python3 film_explore.py  ->  build/Jhamgat-Explore.mp4   (FRAMES=45,200 renders stills)
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

import engine as E
from engine import W, H, FPS, BEAT, ORANGE, PINK, BLUE, PURPLE, TEAL, AMBER, CORAL, CREAM

DROP, BREAK, HIT, TOTAL = 3.0, 23.5, 24.5, 29.5
SCENES = [
    (0.0, 3.0, "Hungry right now?", "भोक लाग्यो? नजिकै के छ?", "hook", None, ORANGE),
    (3.0, 6.5, "Everything near you", "नजिकको सबै, एकै ट्यापमा", ["a00_home"], ("a00_home", (0, 1195, 1080, 1512)), ORANGE),
    (6.5, 10.0, "Momo, 400 m away", "मःम पसल, ४०० मिटर पर", ["b01_momo"], ("b01_momo", (36, 350, 1044, 1215)), PINK),
    (10.0, 13.5, "Open now. Top rated.", "अहिले खुला, राम्रो रेटिङ", ["b02_momo_open"], ("b02_momo_open", (0, 222, 1080, 790)), BLUE),
    (13.5, 17.0, "Photos, hours, reviews", "फोटो, समय, समीक्षा, सबै एकै ठाउँमा", ["b03_place"], ("b03_place", (0, 0, 1080, 1345)), PURPLE),
    (17.0, 20.5, "Ideas for your weekend", "यो हप्ता कहाँ घुम्ने?", ["a00_home", "b06_idea"], ("b06_idea", (36, 350, 1044, 1215)), AMBER),
    (20.5, 23.5, "Directions in one tap", "एक ट्यापमा बाटो", ["b03_place"], ("b03_place", (36, 1600, 1044, 2330)), TEAL),
    (23.5, 24.5, "", "", ["b03_place"], None, TEAL),
    (24.5, 29.5, "outro", "", None, None, ORANGE),
]
BG = E.background(pill="Explore")

# the six Browse-nearby tiles, cut from the real home screen
_home = Image.open(os.path.join(E.SHOTS, "a00_home.png")).convert("RGB")
TILES = []
for x1, x2 in [(37, 210), (236, 410), (436, 609), (635, 809), (835, 1008)]:
    TILES.append(_home.crop((x1, 1281, x2, 1507)))


def tile_card(img_tile, k=1.62):
    t = img_tile.resize((int(img_tile.width * k), int(img_tile.height * k)), Image.LANCZOS)
    pad = 30
    card = Image.new("RGBA", (t.width + 2 * pad, t.height + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("RGBA", card.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle((pad, pad + 14, pad + t.width, pad + t.height + 14), radius=40, fill=(60, 25, 10, 70))
    card.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
    mask = Image.new("L", t.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, t.width, t.height), radius=40, fill=255)
    card.paste(t, (pad, pad), mask)
    return card


CARDS = [tile_card(t) for t in TILES]
SPOTS = [(300, 760), (780, 760), (300, 1150), (780, 1150), (540, 1545)]


def hook(img, t):
    for j, (c, (x, y)) in enumerate(zip(CARDS, SPOTS)):
        u = t - (0.2 + j * BEAT * 0.8)
        if u > 0:
            bob = math.sin(t * 2.4 + j) * 8
            E.paste_center(img, c, x, y + bob + (1 - E.ease(u / 0.3)) * 60, min(1, u * 6), 0.6 + 0.4 * E.back(u / 0.32))


def frame(n):
    t = n / FPS
    i = max(k for k, s in enumerate(SCENES) if s[0] <= t + 1e-9)
    start, end, en, ne, shots, call, color = SCENES[i]
    local, dur = t - start, end - start
    if en == "outro":
        return E.end_card(local, dur, [("Find.", (255, 190, 150)), ("Plan.", CREAM), ("Go.", (255, 140, 110))],
                          "नजिकै के छ? झमगटमा हेर्नुहोस्।", "Get it on Google Play", "Free · Explore places near you")
    img = BG.copy()
    if shots == "hook":
        hook(img, local)
    else:
        E.shot_scene(img, t, local, dur, shots, call, color, first=(i == 1))
    if en:
        E.headline_on(img, en, ne, color, local, dur)
    if t >= DROP and i != 7:
        E.flash(img, local)
    if i == 7:
        z = 1 + 0.05 * E.ease(local / dur)
        img = E.scaled(img, z).crop((int((W * z - W) / 2), int((H * z - H) / 2), int((W * z - W) / 2) + W, int((H * z - H) / 2) + H))
    return img


if __name__ == "__main__":
    E.render("Jhamgat-Explore", frame, TOTAL, DROP, BREAK, HIT, poster_t=8.2)
