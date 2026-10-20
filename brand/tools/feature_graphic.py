"""Google Play feature graphic (1024x500): python brand/tools/feature_graphic.py -> dist/play-store/feature-graphic-1024x500.png"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

BR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(BR, "..", "dist", "play-store", "feature-graphic-1024x500.png")
W, H = 1024, 500

yy, xx = np.mgrid[0:H, 0:W]
t = xx / W * 0.6 + yy / H * 0.4
t = (t - t.min()) / (t.max() - t.min())
stops = np.array([(6, 107, 92), (10, 154, 126), (25, 197, 154)], float)
idx = np.clip((t * 2).astype(int), 0, 1)
f = (t * 2 - idx)[..., None]
img = Image.fromarray((stops[idx] * (1 - f) + stops[idx + 1] * f).astype(np.uint8)).convert("RGBA")


def blob(cx, cy, r, c, a, blur):
    l = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(l).ellipse((cx - r, cy - r, cx + r, cy + r), fill=c + (a,))
    img.alpha_composite(l.filter(ImageFilter.GaussianBlur(blur)))


blob(980, 40, 190, (139, 234, 196), 120, 70)
blob(60, 520, 200, (255, 214, 120), 70, 80)
blob(620, 560, 160, (230, 57, 155), 45, 80)
arcs = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(arcs)
for cx, cy, r in ((260, 640, 330), (1010, 690, 300)):
    d.arc((cx - r, cy - r, cx + r, cy + r), 180, 360, fill=(255, 255, 255, 26), width=70)
img.alpha_composite(arcs)

sym = Image.open(f"{BR}/png/jhamgat-symbol-1024.png").convert("RGBA")
sym = sym.crop(sym.getbbox())
h = 170
sym = sym.resize((int(sym.width * h / sym.height), h), Image.LANCZOS)
img.alpha_composite(sym, (64, 92))
F = ImageFont.truetype(f"{BR}/fonts/Fredoka-JhamgatWordmark.ttf", 78)
Q = ImageFont.truetype(f"{BR}/fonts/Quicksand-Bold.ttf", 32)
P = ImageFont.truetype(f"{BR}/fonts/Quicksand-Bold.ttf", 23)
d = ImageDraw.Draw(img)
d.text((56, 285), "Jhamgat", font=F, fill=(252, 247, 239))
d.text((62, 385), "Split Bills & Plan", font=Q, fill=(139, 234, 196))

# Phone showing Home, slightly tilted.
scr = Image.open(f"{BR}/launch-film/shots/home2.png").convert("RGB")
sw, sh = 300, int(300 * 2400 / 1080)
scr = scr.resize((sw, sh), Image.LANCZOS)
bez = 10
ph = Image.new("RGBA", (sw + 2 * bez, sh + 2 * bez), (0, 0, 0, 0))
ImageDraw.Draw(ph).rounded_rectangle((0, 0, ph.width - 1, ph.height - 1), 44, fill=(14, 18, 19, 255))
m = Image.new("L", (sw, sh), 0)
ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, sh - 1), 36, fill=255)
ph.paste(scr, (bez, bez), m)
ph = ph.rotate(-8, resample=Image.BICUBIC, expand=True)
x0, y0 = 610, 70
shadow = Image.new("RGBA", ph.size, (0, 0, 0, 0))
shadow.putalpha(ph.getchannel("A").point(lambda v: int(v * 0.35)))
sl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
sl.alpha_composite(shadow, (x0 + 14, y0 + 22))
img.alpha_composite(sl.filter(ImageFilter.GaussianBlur(18)))
img.alpha_composite(ph, (x0, y0))


def pill(x, y, text, c):
    w = int(P.getlength(text)) + 48
    p = Image.new("RGBA", (w, 50), (0, 0, 0, 0))
    pd = ImageDraw.Draw(p)
    pd.rounded_rectangle((0, 0, w - 1, 49), 25, fill=c + (255,))
    pd.text((24, 10), text, font=P, fill=(255, 255, 255))
    img.alpha_composite(p, (x, y))


pill(430, 110, "Plan together", (122, 90, 248))
pill(470, 225, "Split fairly", (255, 107, 61))
pill(440, 340, "Know who paid", (18, 183, 106))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
img.convert("RGB").save(OUT)
print(OUT)
