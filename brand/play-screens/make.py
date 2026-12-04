"""Play Store phone screenshots (1080x2160): headline + Nepali line over the brand teal, the real app screen in a
phone frame. Screens are Jhamgat Web at phone size on demo data (brand/web-ad/capture). The first one shows
Jhamgat Web on a laptop. Run: python3 make.py -> ../../dist/play-store/screenshots-v2/
"""
import bisect
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "bill-scan-film"))
import render as R  # noqa: E402

W, H = 1080, 2160
OUT = os.path.join(HERE, "..", "..", "dist", "play-store", "screenshots-v2")
SCREENS = os.path.join(HERE, "screens")
TEAL, DEEP, MINT = (8, 104, 93), (2, 66, 65), (139, 234, 196)

SHOTS = [
    ("web", "Now on your computer too", "अब कम्प्युटरमा पनि: web.jhamgat.com", (255, 214, 102)),
    ("chat", "Chat, GIFs and stickers", "च्याट, GIF र नेपाली स्टिकर", MINT),
    ("money", "Split every bill fairly", "बिल बराबर बाँड्नुहोस्, सजिलै", (255, 168, 120)),
    ("dashboard", "Know who owes what", "कसले कति तिर्न बाँकी, एकै नजरमा", MINT),
    ("feed", "Share moments with friends", "साथीहरूसँग पल बाँड्नुहोस्", (255, 160, 205)),
    ("panel", "Stickers for every festival", "दसैं, तिहारका नेपाली स्टिकर", (255, 214, 102)),
    ("mymoney", "My Money, privately", "आफ्नो पैसाको हिसाब, गोप्य रूपमा", (190, 180, 255)),
    ("activity", "Never miss a payment", "कुनै भुक्तानी नछुटोस्", MINT),
]


def background(accent):
    img = Image.new("RGB", (W, H), DEEP)
    top = Image.linear_gradient("L").resize((W, H))
    img = Image.composite(Image.new("RGB", (W, H), DEEP), Image.new("RGB", (W, H), TEAL), top).convert("RGBA")
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((-200, 1100, 1300, 2500), fill=accent + (60,))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(160)))
    return img


def rounded_mask(size, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), r, fill=255)
    return m


def phone(screen, width=760):
    bez = 22
    sw = width - 2 * bez
    sh = int(sw * screen.height / screen.width)
    body = Image.new("RGBA", (width, sh + 2 * bez), (0, 0, 0, 0))
    ImageDraw.Draw(body).rounded_rectangle((0, 0, width - 1, sh + 2 * bez - 1), 86, fill=(16, 18, 24, 255))
    s = screen.convert("RGBA").resize((sw, sh), Image.LANCZOS)
    s.putalpha(rounded_mask((sw, sh), 66))
    body.alpha_composite(s, (bez, bez))
    return body


def shadow_of(layer, blur=40, alpha=120):
    a = layer.getchannel("A").point(lambda v: alpha if v else 0)
    sh = Image.new("RGBA", layer.size, (0, 15, 14, 0))
    sh.putalpha(a)
    pad = blur * 3
    out = Image.new("RGBA", (layer.width + 2 * pad, layer.height + 2 * pad), (0, 0, 0, 0))
    out.alpha_composite(sh, (pad, pad + 30))
    return out.filter(ImageFilter.GaussianBlur(blur)), pad


def headline(img, en, ne_text, accent):
    f = R.font("display", 108)
    lines = R.wrap(en, f, W - 140)
    d = ImageDraw.Draw(img)
    y = 150
    d.rounded_rectangle((W / 2 - 60, y - 50, W / 2 + 60, y - 36), 7, fill=accent)
    for ln in lines:
        d.text((W / 2, y), ln, font=f, fill=(255, 255, 255), anchor="mt")
        y += f.size + 14
    n = R.deva.text_img(ne_text, 52, fill=accent).convert("RGBA")
    img.alpha_composite(n, ((W - n.width) // 2, y + 14))
    return y + 14 + n.height


def web_frame():
    clip = os.path.join(HERE, "..", "web-ad", "clips", "main")
    fr = json.load(open(os.path.join(clip, "frames.json")))
    t0 = fr[0][1]
    times = [ts - t0 for _, ts in fr]
    i = bisect.bisect_right(times, 31.0) - 1
    return Image.open(os.path.join(clip, os.path.basename(fr[i][0]))).convert("RGB")


def laptop(screen, sw=1000):
    sh = int(sw * screen.height / screen.width)
    bez = 22
    lid = Image.new("RGBA", (sw + 2 * bez, sh + 2 * bez), (0, 0, 0, 0))
    ImageDraw.Draw(lid).rounded_rectangle((0, 0, lid.width - 1, lid.height - 1), 30, fill=(24, 28, 36, 255))
    s = screen.convert("RGBA").resize((sw, sh), Image.LANCZOS)
    s.putalpha(rounded_mask((sw, sh), 8))
    lid.alpha_composite(s, (bez, bez))
    out = Image.new("RGBA", (lid.width + 80, lid.height + 30), (0, 0, 0, 0))
    out.alpha_composite(lid, (40, 0))
    ImageDraw.Draw(out).rounded_rectangle((0, lid.height - 2, out.width - 1, out.height - 1), 14, fill=(205, 211, 222))
    return out


def make(key, en, ne_text, accent):
    img = background(accent)
    bottom = headline(img, en, ne_text, accent)
    if key == "web":
        lap = laptop(web_frame())
        lsh, p = shadow_of(lap)
        y = bottom + 120
        img.alpha_composite(lsh, ((W - lap.width) // 2 - p, y - p))
        img.alpha_composite(lap, ((W - lap.width) // 2, y))
        ph = phone(Image.open(os.path.join(SCREENS, "ps-chat.png")), 430)
        psh, p = shadow_of(ph)
        x, yy = W - ph.width - 40, y + lap.height - 160
        img.alpha_composite(psh, (x - p, yy - p))
        img.alpha_composite(ph, (x, yy))
        pill = R.font("bold", 46)
        d = ImageDraw.Draw(img)
        tw = pill.getlength("web.jhamgat.com")
        d.rounded_rectangle((70, yy + 140, 70 + tw + 80, yy + 240), 50, fill=(255, 255, 255))
        d.text((110, yy + 190), "web.jhamgat.com", font=pill, fill=DEEP, anchor="lm")
        d.text((70, yy + 290), "Scan the QR code with", font=R.font("demi", 40), fill=(220, 245, 236))
        d.text((70, yy + 345), "Chats › Linked devices", font=R.font("demi", 40), fill=(220, 245, 236))
    else:
        ph = phone(Image.open(os.path.join(SCREENS, f"ps-{key}.png")))
        psh, p = shadow_of(ph)
        y = max(bottom + 70, 560)
        img.alpha_composite(psh, ((W - ph.width) // 2 - p, y - p))
        img.alpha_composite(ph, ((W - ph.width) // 2, y))
    return img.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    for k, (key, en, ne_text, accent) in enumerate(SHOTS, 1):
        make(key, en, ne_text, accent).save(os.path.join(OUT, f"{k:02d}-{key}.png"), optimize=True)
        print(k, key)


if __name__ == "__main__":
    main()
