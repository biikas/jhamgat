"""Five 4:5 social posts (1080x1350) for Instagram / Facebook / TikTok photo mode, from the real app screens.

Run: python3 posts.py  ->  build/posts/01-ask-the-app.png ... 05-found-planned.png
"""
import os

from PIL import Image, ImageDraw, ImageFilter

import engine as E
import film_ask
from engine import INK, INK2, ORANGE, PINK, BLUE, PURPLE, TEAL, AMBER, CREAM

PW, PH = 1080, 1350
OUT = os.path.join(E.BUILD, "posts")


def base(pill):
    return E.background(PW, PH, pill=pill)


def title(img, en, ne, color, y=250, size=92, width=PW - 120):
    while size > 66 and len(E.wrap(en, E.font("Black", size), width)) > 1:
        size -= 2
    f = E.font("Black", size)
    lines = E.wrap(en, f, width)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((PW / 2 - 70, y - 40, PW / 2 + 70, y - 28), radius=6, fill=color)
    lh = int(size * 1.08)
    for j, line in enumerate(lines):
        d.text((PW / 2, y + j * lh), line, font=f, fill=INK, anchor="mt")
    y2 = y + len(lines) * lh + 12
    if ne:
        n = E.deva.text_img(ne, 44, fill=color).convert("RGBA")
        img.alpha_composite(n, ((PW - n.width) // 2, y2))
        y2 += n.height + 10
    return y2


def footer(img, line="Free on Google Play"):
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((60, PH - 120, PW - 60, PH - 40), radius=40, fill=(24, 18, 38))
    logo = Image.open(f"{E.BRAND}/png/jhamgat-app-icon-1024.png").convert("RGBA").resize((52, 52), Image.LANCZOS)
    img.alpha_composite(logo, (84, PH - 106))
    d.text((150, PH - 80), "Jhamgat", font=E.font("mark", 34), fill="white", anchor="lm")
    d.text((PW - 90, PH - 80), line, font=E.font("ExtraBold", 30), fill=(255, 190, 150), anchor="rm")


def area(y2):
    """Centre y and usable height between the title and the footer."""
    top, bottom = y2 + 30, PH - 150
    return (top + bottom) / 2, bottom - top


def phone_at(img, shot, cx, cy, h=820, rot=0):
    ph = E.phone(shot, h)
    if rot:
        ph = ph.rotate(rot, resample=Image.BICUBIC, expand=True)
    E.paste_center(img, ph, cx, cy)


def card_at(img, shot, box, color, cx, cy, cw=720, rot=0):
    c = E.callout(shot, box, color, cw)
    if rot:
        c = c.rotate(rot, resample=Image.BICUBIC, expand=True)
    E.paste_center(img, c, cx, cy)


def post1():
    img = base("Ask Jhamgat")
    cy, ah = area(title(img, "Stop asking the group chat.", "ग्रुपमा सोधेर कहिल्यै टुङ्गो लाग्दैन?", ORANGE))
    phone_at(img, "c03_answer_top", 330, cy, int(ah * 0.86), rot=3)
    card_at(img, "c02_answer", (36, 870, 712, 1545), ORANGE, 710, cy + 30, 500, rot=-3)
    footer(img)
    return img


def post2():
    img = base("Ask Jhamgat")
    cy, ah = area(title(img, "8 friends. One answer.", "आठ जना साथी, एउटै जवाफ", PINK))
    chat = Image.new("RGBA", (E.W, E.H), (0, 0, 0, 0))
    film_ask.hook(chat, 3.0)  # the full chat card, all messages in
    chat = chat.crop((40, 660, 1040, 1840))
    k = ah * 0.92 / chat.height
    chat = chat.resize((int(chat.width * k), int(chat.height * k)), Image.LANCZOS).rotate(4, resample=Image.BICUBIC, expand=True)
    E.paste_center(img, chat, 330, cy)
    card_at(img, "c03_answer_top", (40, 365, 1000, 1065), PINK, 720, cy + 40, 520, rot=-3)
    footer(img)
    return img


def post3():
    img = base("Ask Jhamgat")
    y = title(img, "Type it the way you talk.", "जसरी बोल्नुहुन्छ, त्यसरी नै लेख्नुहोस्", AMBER)
    # the real question bubble, big, then the start of the real answer
    card_at(img, "c07_nepali_answer", (180, 240, 1044, 330), AMBER, PW / 2, y + 100, 820)
    card_at(img, "c07_nepali_answer", (36, 360, 1044, 760), AMBER, PW / 2, y + 400, 760)
    d = ImageDraw.Draw(img)
    d.text((PW / 2, PH - 180), "Nepali, English or both. Ask Jhamgat understands.", font=E.font("Bold", 32), fill=INK2, anchor="mm")
    footer(img)
    return img


def post4():
    img = base("Explore")
    cy, ah = area(title(img, "Momo, 400 m. Open now.", "नजिकैको मःम पसल, अहिले खुला", BLUE))
    phone_at(img, "b02_momo_open", 330, cy, int(ah * 0.86), rot=3)
    card_at(img, "b03_place", (0, 0, 1080, 1100), BLUE, 720, cy + 20, 480, rot=-3)
    footer(img)
    return img


def post5():
    img = base("Explore")
    cy, ah = area(title(img, "Found it. Planned it.", "ठाउँ भेटियो, प्लान बन्यो", TEAL))
    phone_at(img, "b03_place", 330, cy, int(ah * 0.86), rot=3)
    card_at(img, "b05_plan_form", (36, 236, 1044, 1215), TEAL, 720, cy + 30, 500, rot=-3)
    footer(img)
    return img


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, fn in [("01-stop-asking-the-group", post1), ("02-eight-friends-one-answer", post2), ("03-type-it-the-way-you-talk", post3),
                     ("04-momo-open-now", post4), ("05-found-it-planned-it", post5)]:
        fn().convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)
        print("wrote", name)
