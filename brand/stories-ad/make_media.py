"""Demo photos and a kite video for the Stories ad footage (flat illustrated style, 1080 wide)."""
import math, os, random, subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "media")
random.seed(7)


def vgrad(w, h, stops):
    ys = np.linspace(0, 1, h)
    cols = np.zeros((h, 3))
    for i in range(len(stops) - 1):
        (p0, c0), (p1, c1) = stops[i], stops[i + 1]
        m = (ys >= p0) & (ys <= p1)
        t = ((ys[m] - p0) / max(p1 - p0, 1e-6))[:, None]
        cols[m] = np.array(c0) * (1 - t) + np.array(c1) * t
    return Image.fromarray(np.repeat(cols[:, None, :], w, axis=1).astype("uint8"))


def ridge(w, base, amp, seed, rough=6):
    rnd = random.Random(seed)
    pts, x = [], 0
    phase = [rnd.random() * 6 for _ in range(rough)]
    for x in range(0, w + 20, 20):
        y = base
        for k in range(rough):
            y -= amp / (k + 1) * abs(math.sin(x / (260 / (k + 1)) + phase[k]))
        pts.append((x, y))
    return pts


def himal():
    w, h = 1080, 1440
    img = vgrad(w, h, [(0, (40, 30, 90)), (0.35, (200, 90, 120)), (0.6, (255, 170, 90)), (1, (255, 210, 150))]).convert("RGBA")
    d = ImageDraw.Draw(img)
    sun = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sun).ellipse((640, 520, 900, 780), fill=(255, 236, 180, 255))
    img.alpha_composite(sun.filter(ImageFilter.GaussianBlur(4)))
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((520, 400, 1020, 900), fill=(255, 220, 160, 90))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(60)))
    # snow peaks
    peaks = [(0, 980), (180, 760), (300, 840), (470, 560), (560, 650), (700, 520), (860, 760), (1000, 690), (1080, 760), (1080, h), (0, h)]
    d.polygon(peaks, fill=(120, 90, 150))
    snow = [(380, 690), (470, 560), (560, 650), (610, 600), (700, 520), (780, 640), (720, 620), (650, 680), (590, 660), (520, 640), (450, 700)]
    d.polygon(snow, fill=(255, 240, 245))
    for layer, (base, amp, col) in enumerate([(1060, 160, (90, 60, 120)), (1180, 120, (60, 40, 90)), (1320, 90, (34, 24, 60))]):
        pts = ridge(w, base, amp, layer + 3)
        d.polygon(pts + [(w, h), (0, h)], fill=col)
    # prayer flags
    flags = [(70, 130, 255), (255, 255, 255), (230, 50, 60), (60, 180, 90), (255, 210, 40)]
    for k in range(13):
        x = 40 + k * 82
        y = 210 + 70 * math.sin(k / 12 * math.pi)
        d.polygon([(x, y), (x + 60, y + 6), (x + 54, y + 74), (x - 4, y + 68)], fill=flags[k % 5])
    d.line([(0, 200)] + [(40 + k * 82, 210 + 70 * math.sin(k / 12 * math.pi)) for k in range(13)] + [(w, 200)], fill=(60, 40, 60), width=4)
    return img.convert("RGB")


def momo():
    w, h = 1080, 1440
    img = vgrad(w, h, [(0, (120, 72, 40)), (1, (90, 52, 28))]).convert("RGBA")
    d = ImageDraw.Draw(img)
    for y in range(0, h, 90):  # wooden planks
        d.line([(0, y), (w, y)], fill=(70, 40, 20), width=5)
    sh = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse((110, 330, 990, 1210), fill=(0, 0, 0, 120))
    img.alpha_composite(sh.filter(ImageFilter.GaussianBlur(30)))
    d.ellipse((90, 290, 990, 1190), fill=(250, 248, 240))
    d.ellipse((150, 350, 930, 1130), fill=(240, 236, 226))
    rnd = random.Random(3)
    spots = [(540, 740)] + [(540 + 230 * math.cos(a), 740 + 230 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)]
    for cx, cy in spots:
        r = 92
        m = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        md = ImageDraw.Draw(m)
        md.ellipse((cx - r + 6, cy - r + 14, cx + r + 6, cy + r + 14), fill=(0, 0, 0, 60))
        img.alpha_composite(m.filter(ImageFilter.GaussianBlur(8)))
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(252, 244, 228))
        d.ellipse((cx - r + 18, cy - r + 10, cx + r - 30, cy + r - 40), fill=(255, 251, 240))
        for k in range(9):
            a = k / 9 * 2 * math.pi
            d.line([(cx, cy - 6), (cx + 70 * math.cos(a), cy + 70 * math.sin(a))], fill=(225, 210, 185), width=4)
        d.ellipse((cx - 14, cy - 20, cx + 14, cy + 8), fill=(235, 220, 195))
    # achar bowl
    d.ellipse((760, 1130, 1040, 1410), fill=(250, 248, 240))
    d.ellipse((790, 1160, 1010, 1380), fill=(214, 70, 30))
    for _ in range(40):
        x, y = rnd.randint(810, 990), rnd.randint(1180, 1360)
        d.ellipse((x, y, x + 8, y + 8), fill=(240, 120, 60))
    # chopsticks
    d.line([(60, 1300), (560, 1420)], fill=(40, 30, 25), width=16)
    d.line([(80, 1260), (600, 1380)], fill=(40, 30, 25), width=16)
    return img.convert("RGB")


def lake():
    w, h = 1080, 1440
    img = vgrad(w, h, [(0, (120, 190, 240)), (0.45, (200, 230, 250)), (0.5, (70, 150, 170)), (1, (20, 80, 110))]).convert("RGBA")
    d = ImageDraw.Draw(img)
    d.polygon([(0, 640), (160, 420), (300, 560), (520, 300), (700, 520), (880, 380), (1080, 600), (1080, 720), (0, 720)], fill=(40, 110, 80))
    d.polygon([(420, 380), (520, 300), (610, 390), (560, 370)], fill=(240, 250, 255))
    d.rectangle((0, 700, w, 724), fill=(30, 90, 70))
    refl = img.crop((0, 300, w, 720)).transpose(Image.FLIP_TOP_BOTTOM).filter(ImageFilter.GaussianBlur(3))
    refl.putalpha(90)
    img.alpha_composite(refl, (0, 724))
    for k in range(30):
        y = 760 + k * 22
        d.line([(random.randint(0, 600), y), (random.randint(500, w), y)], fill=(255, 255, 255, 50), width=2)
    # boat
    bx, by = 380, 940
    d.polygon([(bx, by), (bx + 300, by), (bx + 250, by + 50), (bx + 40, by + 50)], fill=(230, 60, 70))
    d.polygon([(bx + 30, by), (bx + 270, by), (bx + 255, by + 14), (bx + 45, by + 14)], fill=(250, 200, 60))
    d.line([(bx + 150, by - 10), (bx + 230, by - 120)], fill=(80, 50, 30), width=7)
    d.ellipse((bx + 120, by - 70, bx + 170, by - 20), fill=(60, 40, 40))
    return img.convert("RGB")


def kites():
    w, h, fps, secs = 720, 1280, 30, 12
    sky = vgrad(w, h, [(0, (70, 150, 240)), (0.7, (170, 215, 250)), (1, (240, 220, 180))]).convert("RGBA")
    hills = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hills)
    hd.polygon(ridge(w, 1180, 120, 9) + [(w, h), (0, h)], fill=(70, 140, 80))
    hd.polygon(ridge(w, 1240, 70, 4) + [(w, h), (0, h)], fill=(45, 110, 60))
    clouds = [(random.randint(0, w), random.randint(80, 700), random.randint(90, 160)) for _ in range(6)]
    ks = [((230, 50, 70), (255, 210, 60), 0.0, 180, 300), ((40, 120, 230), (255, 255, 255), 1.7, 470, 420),
          ((250, 140, 30), (120, 40, 160), 3.1, 330, 640), ((40, 170, 110), (250, 240, 90), 4.4, 560, 230)]
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{w}x{h}", "-r", str(fps), "-i", "-",
                          "-f", "lavfi", "-i", "anoisesrc=color=pink:amplitude=0.02", "-t", str(secs),
                          "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-c:a", "aac", "-shortest", os.path.join(OUT, "kites.mp4")], stdin=subprocess.PIPE)
    for n in range(fps * secs):
        t = n / fps
        img = sky.copy()
        cl = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        cd = ImageDraw.Draw(cl)
        for k, (x, y, r) in enumerate(clouds):
            xx = (x + t * (12 + k * 3)) % (w + 300) - 150
            for j in range(4):
                cd.ellipse((xx + j * r * 0.45 - r / 2, y - r / 3 + (j % 2) * 12, xx + j * r * 0.45 + r / 2, y + r / 3), fill=(255, 255, 255, 210))
        img.alpha_composite(cl.filter(ImageFilter.GaussianBlur(3)))
        img.alpha_composite(hills)
        d = ImageDraw.Draw(img)
        for (c1, c2, ph, x0, y0) in ks:
            x = x0 + 70 * math.sin(t * 0.9 + ph)
            y = y0 + 40 * math.sin(t * 1.4 + ph * 2)
            a = 0.25 * math.sin(t * 1.8 + ph)
            s = 70
            pts = [(0, -s), (s * 0.75, 0), (0, s * 1.15), (-s * 0.75, 0)]
            rot = [(x + px * math.cos(a) - py * math.sin(a), y + px * math.sin(a) + py * math.cos(a)) for px, py in pts]
            d.line([rot[2], (x0 * 0.6 + 120, h + 40)], fill=(80, 80, 80), width=2)
            d.polygon(rot, fill=c1)
            d.polygon([rot[0], rot[1], (x, y)], fill=c2)
            d.polygon([rot[2], rot[3], (x, y)], fill=c2)
            tail = [(rot[2][0] + 10 * math.sin(t * 5 + q + ph) * q / 3, rot[2][1] + q * 22) for q in range(6)]
            d.line([rot[2]] + tail, fill=c2, width=4)
        p.stdin.write(img.convert("RGB").tobytes())
    p.stdin.close()
    p.wait()


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    himal().save(os.path.join(OUT, "himal-sunset.jpg"), quality=92)
    momo().save(os.path.join(OUT, "momo-night.jpg"), quality=92)
    lake().save(os.path.join(OUT, "phewa-lake.jpg"), quality=92)
    kites()
    print("ok")
