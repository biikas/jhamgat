"""Jhamgat 60 s Nepali ad (1080x1920 @30).

  python3 film.py prep    -> clip frames (build/clips/*), captions, layers
  python3 film.py render  -> build/picture.mp4 (silent)
  python3 film.py audio   -> build/mix.wav
  python3 film.py final   -> out/Jhamgat-Nepali-Ad-60s.mp4
Real 0.1.48 screens from the Jhamgat_Test emulator (cap/), Blender set (build/set), Buddies from
~/Documents/Jhamgat-art/buddy-out, voices/music/SFX from ElevenLabs.
"""
import os, sys, json, math, glob, random, subprocess, functools
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

ROOT = os.path.dirname(os.path.abspath(__file__))
B = ROOT + '/build/'; CAP = ROOT + '/cap/'; OUT = ROOT + '/out/'
W, H, FPS, DUR = 1080, 1920, 30, 60.0
NF = int(DUR * FPS)
BUD = os.path.expanduser('~/Documents/Jhamgat-art/buddy-out/')
GAMES = ROOT + '/../jhamgat-film/clips/'
ICON = ROOT + '/../png/jhamgat-app-icon-1024.png'
WORDMARK = ROOT + '/../fonts/Fredoka-JhamgatWordmark.ttf'
FIG = ROOT + '/../../mobile/assets/fonts/Figtree-'
TIMING = json.load(open(ROOT + '/timing.json'))
TEAL, ORANGE, INK = (20, 184, 140), (255, 138, 61), (11, 14, 22)

def clamp(x, a=0.0, b=1.0): return max(a, min(b, x))
def ease_out(x): x = clamp(x); return 1 - (1 - x) ** 3
def ease_in_out(x): x = clamp(x); return 3 * x * x - 2 * x ** 3
def ease_back(x, s=1.9): x = clamp(x) - 1; return x * x * ((s + 1) * x + s) + 1
def prog(t, a, d): return clamp((t - a) / d)

# ------------------------------------------------------------------ text (Pango for Devanagari shaping)
@functools.lru_cache(None)
def ptext(text, size, color='#FFFFFF', font='Kohinoor Devanagari Bold', width=None):
    os.makedirs(B + 'txt', exist_ok=True)
    key = abs(hash((text, size, color, font, width))) % 10 ** 12
    f = B + f'txt/{key}.png'
    if not os.path.exists(f):
        cmd = ['pango-view', '--no-display', '--background=transparent', f'--foreground={color}', f'--font={font} {size}',
               '--dpi=72', '--margin=6', '-o', f, '--text', text]
        if width: cmd += [f'--width={width}', '--wrap=word', '--align=center']
        subprocess.check_call(cmd)
    im = Image.open(f).convert('RGBA'); bb = im.getbbox()
    return im.crop(bb) if bb else im

@functools.lru_cache(None)
def ltext(text, size, color=(255, 255, 255), weight='Bold'):
    f = ImageFont.truetype(FIG + f'{weight}.ttf', size)
    tw = int(f.getlength(text)) + 20; asc, desc = f.getmetrics()
    im = Image.new('RGBA', (tw, asc + desc + 10), (0, 0, 0, 0)); ImageDraw.Draw(im).text((10, 0), text, font=f, fill=color)
    return im.crop(im.getbbox())

def paste(dst, src, cx, cy, alpha=1.0, scale=1.0, rot=0.0):
    if scale != 1.0:
        src = src.resize((max(1, int(src.width * scale)), max(1, int(src.height * scale))), Image.LANCZOS)
    if rot: src = src.rotate(rot, resample=Image.BICUBIC, expand=True)
    if alpha < 1.0:
        a = src.getchannel('A').point(lambda v: int(v * alpha)); src = src.copy(); src.putalpha(a)
    dst.alpha_composite(src, (int(cx - src.width / 2), int(cy - src.height / 2)))

def rounded(im, r):
    m = Image.new('L', im.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, im.width - 1, im.height - 1), r, fill=255)
    out = im.convert('RGBA'); out.putalpha(Image.fromarray(np.minimum(np.array(out.getchannel('A')), np.array(m)))); return out

def pill(text_im, pad=(34, 16), fill=(12, 14, 20, 200), r=None):
    w, h = text_im.width + pad[0] * 2, text_im.height + pad[1] * 2
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0)); ImageDraw.Draw(im).rounded_rectangle((0, 0, w - 1, h - 1), r or h // 2, fill=fill)
    im.alpha_composite(text_im, (pad[0], pad[1])); return im

# ------------------------------------------------------------------ backgrounds
@functools.lru_cache(None)
def grain_tiles():
    rnd = np.random.default_rng(3)
    return [Image.fromarray(rnd.normal(128, 22, (H // 2, W // 2)).clip(0, 255).astype(np.uint8)).resize((W, H)) for _ in range(6)]

def add_grain(im, i, amt=0.05):
    g = grain_tiles()[i % 6]
    a = np.array(im.convert('RGB'), dtype=np.float32); n = (np.array(g, dtype=np.float32) - 128) / 128
    a += n[:, :, None] * 255 * amt
    return Image.fromarray(a.clip(0, 255).astype(np.uint8)).convert('RGBA')

@functools.lru_cache(None)
def brand_bg(variant=0):
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    a = np.zeros((H, W, 3), np.float32); a[:] = (10, 12, 20)
    glows = [((0.15, 0.2), TEAL, 0.55), ((0.9, 0.75), (124, 92, 255), 0.5), ((0.5, 1.05), ORANGE, 0.35)]
    if variant == 1: glows = [((0.85, 0.15), ORANGE, 0.5), ((0.1, 0.8), TEAL, 0.5), ((0.6, 0.55), (124, 92, 255), 0.3)]
    if variant == 2: glows = [((0.5, 0.35), TEAL, 0.7), ((0.5, 0.95), ORANGE, 0.35)]
    for (gx, gy), c, s in glows:
        d = np.hypot((x / W - gx), (y / H - gy) * H / W) / 0.75
        k = np.exp(-d * d * 3.2) * s
        a += np.array(c, np.float32)[None, None, :] * k[:, :, None] * 0.55
    return Image.fromarray(a.clip(0, 255).astype(np.uint8)).convert('RGBA')

@functools.lru_cache(None)
def set_layers():
    bg = Image.open(B + 'set/bg.png').convert('RGBA').filter(ImageFilter.GaussianBlur(5))
    fg = Image.open(B + 'set/fg.png').convert('RGBA')
    # warm grade + vignette baked into bg
    a = np.array(bg, np.float32); a[:, :, 0] *= 1.06; a[:, :, 2] *= 0.9
    y, x = np.mgrid[0:H, 0:W].astype(np.float32); v = 1 - 0.55 * np.clip(np.hypot((x - W / 2) / W, (y - H * 0.45) / H) * 1.6, 0, 1) ** 2
    a[:, :, :3] *= v[:, :, None]
    return Image.fromarray(a.clip(0, 255).astype(np.uint8)), fg

# ------------------------------------------------------------------ buddies
CAST = {'milan': ('bagh', 165), 'riya': ('redpanda', 405), 'aashish': ('momo', 670), 'asha': ('yeti', 915)}
EDGE = 1064

@functools.lru_cache(None)
def buddy(char, mood, size):
    im = Image.open(BUD + f'{char}_{mood}.png').convert('RGBA')
    return im.resize((size, size), Image.LANCZOS)

def env_curve(path, start):
    """Per-frame loudness (0..1) of a VO line placed at `start`."""
    out = subprocess.check_output(['ffmpeg', '-v', 'error', '-i', path, '-ac', '1', '-ar', '6000', '-f', 's16le', '-'])
    s = np.frombuffer(out, np.int16).astype(np.float32) / 32768
    hop = 6000 // FPS; n = len(s) // hop
    r = np.array([np.sqrt(np.mean(s[i * hop:(i + 1) * hop] ** 2)) for i in range(n)])
    r = r / (r.max() + 1e-6)
    curve = np.zeros(NF); i0 = int(start * FPS); curve[i0:i0 + n] = r[:max(0, min(n, NF - i0))]
    return curve

@functools.lru_cache(None)
def talk():
    c = {k: np.zeros(NF) for k in ('riya', 'aashish', 'narr')}
    for o in TIMING: c[o['who']] = np.maximum(c[o['who']], env_curve(ROOT + '/' + o['file'], o['start']))
    for k in c:  # smooth
        c[k] = np.convolve(c[k], np.ones(3) / 3, mode='same')
    return c

def moods_at(t, scene):
    if scene == 'hook':
        m = dict(milan='happy', riya='happy', aashish='happy', asha='happy')
        if t >= 1.15: m = dict(milan='surprised', riya='surprised', aashish='surprised', asha='surprised')
        if t >= 2.4: m.update(riya='angry')
        if t >= 4.1: m.update(aashish='laugh')
        if t >= 5.6: m.update(milan='sad', asha='surprised', riya='angry')
        if t >= 7.4: m.update(asha='sleepy')
        return m
    # friends
    m = dict(milan='happy', riya='happy', aashish='cool', asha='happy')
    if t >= 43.0: m.update(milan='wink')
    if t >= 44.5: m.update(riya='laugh', asha='laugh')
    if t >= 46.3: m = dict(milan='love', riya='love', aashish='laugh', asha='love')
    return m

def restaurant(t, scene, fi):
    bg, fg = set_layers(); im = bg.copy()
    tk = talk(); moods = moods_at(t, scene)
    order = ['milan', 'asha', 'riya', 'aashish']
    for who in order:
        char, x = CAST[who]
        size = 330
        bob = math.sin(t * 2.2 + x) * 6
        amp = tk[who][fi] if who in tk else 0.0
        sq = 1 + 0.07 * amp; sx = 1 - 0.035 * amp
        b = buddy(char, moods[who], size)
        b = b.resize((int(size * sx), int(size * sq)), Image.LANCZOS)
        # pop when mood changes
        im.alpha_composite(b, (int(x - b.width / 2), int(EDGE + 12 - b.height + bob)))
    im.alpha_composite(fg)
    return im

# ------------------------------------------------------------------ phone
PH_H = 1330; PH_W = int(PH_H * 1080 / 2400); PH_R = 70

@functools.lru_cache(None)
def phone_shell():
    bez = 22; w, h = PH_W + bez * 2, PH_H + bez * 2
    im = Image.new('RGBA', (w + 120, h + 120), (0, 0, 0, 0))
    sh = Image.new('L', im.size, 0); ImageDraw.Draw(sh).rounded_rectangle((60, 80, 60 + w, 80 + h), PH_R + bez, fill=170)
    im.putalpha(0); shadow = Image.new('RGBA', im.size, (0, 0, 0, 255)); shadow.putalpha(sh.filter(ImageFilter.GaussianBlur(38)))
    body = Image.new('RGBA', im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(body)
    d.rounded_rectangle((60, 60, 60 + w, 60 + h), PH_R + bez, fill=(28, 30, 36, 255))
    d.rounded_rectangle((62, 62, 58 + w, 58 + h), PH_R + bez - 2, outline=(120, 126, 140, 255), width=3)
    d.rounded_rectangle((60 + bez - 4, 60 + bez - 4, 60 + bez + PH_W + 4, 60 + bez + PH_H + 4), PH_R + 4, fill=(0, 0, 0, 255))
    shadow.alpha_composite(body); return shadow, 60 + bez

def phone(screen, cx, cy, scale=1.0, rot=0.0, alpha=1.0, dst=None):
    shell, off = phone_shell()
    scr = screen.convert('RGB').resize((PH_W, PH_H), Image.LANCZOS)
    p = shell.copy(); p.alpha_composite(rounded(scr, PH_R), (off, off))
    # punch-hole camera
    ImageDraw.Draw(p).ellipse((off + PH_W // 2 - 11, off + 18, off + PH_W // 2 + 11, off + 40), fill=(8, 8, 10, 255))
    paste(dst, p, cx, cy, alpha=alpha, scale=scale, rot=rot)

# ------------------------------------------------------------------ clips
CLIPS = {  # name: (source, t0, t1, out_seconds)
    'scanres': (CAP + 'scan.mp4', 7.0, 12.0, 1.0),
    'split': (CAP + 'split.mp4', 0.0, 8.3, 3.1),
    'pay': (CAP + 'paid.mp4', 0.3, 5.0, 2.8),
    'chat_type': (CAP + 'chatfx.mp4', 1.4, 6.6, 2.0),
    'chat_fx': (CAP + 'chatfx.mp4', 11.0, 14.2, 2.2),
    'ludo': (GAMES + 'ludo.mp4', 2.0, 4.0, 1.25),
    'chess': (GAMES + 'chess.mp4', 3.0, 5.0, 1.25),
    'callbreak': (GAMES + 'callbreak.mp4', 4.0, 6.0, 1.3),
    'explore': (CAP + 'explore.mp4', 0.8, 6.8, 3.0),
    'buddy': (CAP + 'buddy.mp4', 1.0, 12.5, 2.5),
}

STOCK_DIR = ROOT + '/stock/'
STOCK = {  # name: (pexels id, src start, seconds, crop-x start, crop-x end) on the 1920x1080 source
    'serve': ('8811079', 0.0, 2.7, 1000, 1080),
    'table': ('8811044', 5.0, 6.95, 900, 1080),
    'cheer': ('8811045', 0.4, 6.6, 860, 900),
}

def prep_stock():
    for k, (pid, t0, d, x0, x1) in STOCK.items():
        out = B + f'stock/{k}'; os.makedirs(out, exist_ok=True)
        for f in glob.glob(out + '/*.jpg'): os.remove(f)
        cw = 608
        xe = f"'{x0 - cw / 2}+({x1 - x0})*(t/{d})'"
        vf = (f'trim=start={t0}:duration={d},setpts=PTS-STARTPTS,fps=30,'
              f'crop={cw}:1080:{xe}:0,scale=1080:1920:flags=lanczos,'
              'unsharp=5:5:0.7:5:5:0.0,eq=contrast=1.06:saturation=1.1:gamma=0.98,'
              'colorbalance=rs=0.03:gs=0.0:bs=-0.03:rm=0.02:bm=-0.02')
        subprocess.check_call(['ffmpeg', '-v', 'error', '-y', '-i', STOCK_DIR + pid + '.mp4', '-vf', vf, '-q:v', '2', out + '/%04d.jpg'])
        print(k, len(glob.glob(out + '/*.jpg')))

@functools.lru_cache(maxsize=48)
def stock_frame(k, i):
    fs = sorted(glob.glob(B + f'stock/{k}/*.jpg'))
    return Image.open(fs[max(0, min(len(fs) - 1, i))]).convert('RGBA')

def stock_at(k, t, t0):
    return stock_frame(k, int((t - t0) * FPS)).copy()

def vignette_img():
    y, x = np.mgrid[0:H, 0:W]; r = np.sqrt(((x - W / 2) / (W * 0.75)) ** 2 + ((y - H / 2) / (H * 0.7)) ** 2)
    a = (np.clip(r - 0.55, 0, 1) * 330).clip(0, 150).astype(np.uint8)
    v = Image.new('RGBA', (W, H), (0, 0, 0, 0)); v.putalpha(Image.fromarray(a)); return v
VIG = None

def hook_frame(t):
    global VIG
    VIG = VIG or vignette_img()
    if t < 2.7:
        im = stock_at('serve', t, 0.0)
        bill_slip(im, t)
    else:
        im = stock_at('table', t, 2.7)
        k = prog(t, 2.7, 0.12)
        if k < 1: im = Image.blend(stock_at('serve', 2.69, 0.0), im, k)
    im.alpha_composite(VIG)
    return im

def prep():
    prep_stock()
    for k, (src, t0, t1, od) in CLIPS.items():
        d = B + f'clips/{k}'; os.makedirs(d, exist_ok=True)
        for f in glob.glob(d + '/*.png'): os.remove(f)
        k_ = od / (t1 - t0)
        subprocess.check_call(['ffmpeg', '-v', 'error', '-y', '-i', src, '-vf',
                               f'fps=30,trim=start={t0}:end={t1},setpts=(PTS-STARTPTS)*{k_:.5f},fps=30,scale=1080:2400',
                               d + '/%04d.png'])
        print(k, len(glob.glob(d + '/*.png')))
    # hide the "sample QR" caption on the QR still
    q = Image.open(CAP + 'qr.png').convert('RGB'); c = q.getpixel((60, 1045))
    ImageDraw.Draw(q).rectangle((150, 1015, 930, 1078), fill=c); q.save(B + 'qr_clean.png')
    # crop screen still (bill photo in the in-app cropper) from the scan clip
    subprocess.check_call(['ffmpeg', '-v', 'error', '-y', '-ss', '0.6', '-i', CAP + 'scan.mp4', '-frames:v', '1', '-vf', 'scale=1080:2400', B + 'crop.png'])

@functools.lru_cache(maxsize=64)
def clip_frame(k, i):
    fs = sorted(glob.glob(B + f'clips/{k}/*.png'))
    return Image.open(fs[max(0, min(len(fs) - 1, i))]).convert('RGB')

def clip_at(k, t, t0):
    return clip_frame(k, int((t - t0) * FPS))

@functools.lru_cache(None)
def still(name):
    p = B + name if os.path.exists(B + name) else CAP + name
    return Image.open(p).convert('RGB').resize((1080, 2400))

# ------------------------------------------------------------------ overlays
CAPTION_OFF = {2, 12, 13}
def captions(im, t):
    for o in TIMING:
        if o['i'] in CAPTION_OFF: continue
        a, e = o['start'], o['start'] + o['dur'] + 0.15
        if a - 0.05 <= t <= e:
            txt = o['text'].split('] ')[-1]
            p = pill(ptext(txt, 46, width=900 * 1024 // 1024 * 1), pad=(36, 18), fill=(8, 10, 16, 190))
            k = ease_out(prog(t, a - 0.05, 0.22)) * (1 - prog(t, e - 0.15, 0.15))
            paste(im, p, W / 2, 1745 + (1 - k) * 30, alpha=k)

def headline(im, t, a, e, text, color='#FFFFFF', y=118, size=50, accent=TEAL):
    if not (a <= t <= e): return
    k = ease_back(prog(t, a, 0.35)) * (1 - prog(t, e - 0.2, 0.2))
    tim = ptext(text, size, color)
    p = pill(tim, pad=(30, 14), fill=(*accent, 235))
    paste(im, p, W / 2, y, alpha=clamp(k), scale=0.85 + 0.15 * k)

def flash(im, t, at, d=0.18, a=0.85):
    k = 1 - prog(t, at, d)
    if 0 < k < 1 and t >= at:
        im.alpha_composite(Image.new('RGBA', (W, H), (255, 255, 255, int(255 * a * k))))

def scan_line(im, t, a, e, box):
    if not (a <= t <= e): return
    x0, y0, x1, y1 = box; k = (math.sin((t - a) * 3.2 - 1.57) + 1) / 2
    y = int(y0 + (y1 - y0) * k)
    g = Image.new('RGBA', (x1 - x0, 90), (0, 0, 0, 0)); d = ImageDraw.Draw(g)
    for i in range(90):
        d.line((0, i, g.width, i), fill=(*TEAL, int(120 * (1 - abs(i - 45) / 45) ** 2)))
    d.line((0, 45, g.width, 45), fill=(170, 255, 225, 255), width=4)
    im.alpha_composite(g, (x0, y - 45))

def chip(im, text, cx, cy, k, fill=(20, 184, 140, 240)):
    if k <= 0: return
    p = pill(ptext(text, 32), pad=(20, 10), fill=fill)
    paste(im, p, cx, cy - (1 - k) * 40, alpha=clamp(k), scale=0.7 + 0.3 * ease_back(k))

@functools.lru_cache(None)
def confetti_parts():
    rnd = random.Random(11); cols = [TEAL, ORANGE, (124, 92, 255), (255, 209, 102), (255, 92, 138), (255, 255, 255)]
    return [(rnd.uniform(0, W), rnd.uniform(-400, -20), rnd.uniform(-120, 120), rnd.uniform(380, 720), rnd.uniform(0, 6.28),
             rnd.uniform(-9, 9), rnd.choice(cols), rnd.uniform(14, 26)) for _ in range(170)]

def confetti(im, t, at):
    if t < at: return
    dt = t - at; d = ImageDraw.Draw(im)
    for x, y, vx, vy, r0, vr, c, s in confetti_parts():
        px = x + vx * dt + math.sin(dt * 3 + r0) * 30; py = y + vy * dt + 160 * dt * dt
        if py > H + 40: continue
        r = r0 + vr * dt; w = s * abs(math.cos(r)); h = s * 0.6
        d.polygon([(px - w, py - h), (px + w, py - h), (px + w * 0.8, py + h), (px - w * 0.8, py + h)], fill=(*c, 255))

def bill_slip(im, t):
    """The bill falls onto the table at the start."""
    if t < 0.35 or t > 2.7: return
    p = slip_img(); k = ease_out(prog(t, 0.35, 0.8))
    y = -300 + (1500 + 300) * k
    rot = (1 - k) * 25 * math.sin(t * 9)
    sy = 1 - 0.3 * k
    s = p.resize((p.width, max(1, int(p.height * sy))), Image.LANCZOS)
    if k >= 1:
        sh = Image.new('RGBA', (s.width + 60, s.height + 60), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rectangle((30, 40, 30 + s.width, 40 + s.height), fill=(0, 0, 0, 110))
        paste(im, sh.filter(ImageFilter.GaussianBlur(14)), W / 2 - 152, y + 10)
    paste(im, s, W / 2 - 160, y, rot=rot - 7 * k)

@functools.lru_cache(None)
def slip_img():
    b = Image.open(CAP + 'bill_photo.jpg').convert('RGB')
    b = b.crop((70, 60, b.width - 70, b.height - 260)).resize((430, 520), Image.LANCZOS)
    return b.convert('RGBA')

def place_cards(im, t, a):
    rows = [('Momo house', '350 m · open now', ORANGE), ('Rooftop café', '600 m · 4.6 ★', (124, 92, 255)), ('Thakali kitchen', '800 m · NPR 400 each', TEAL)]
    for i, (n, sub, c) in enumerate(rows):
        k = ease_back(prog(t, a + i * 0.22, 0.4))
        if k <= 0: continue
        card = Image.new('RGBA', (640, 132), (0, 0, 0, 0)); d = ImageDraw.Draw(card)
        d.rounded_rectangle((0, 0, 639, 131), 34, fill=(24, 27, 38, 245), outline=(*c, 255), width=3)
        d.ellipse((28, 34, 92, 98), fill=(*c, 255))
        card.alpha_composite(ptext(n, 40), (116, 20)); card.alpha_composite(ptext(sub, 30, '#BEC4D2', 'Kohinoor Devanagari Medium'), (116, 78))
        paste(im, card, W / 2 + (1 - k) * 200, 1140 + i * 150, alpha=clamp(k))

# ------------------------------------------------------------------ scenes
def T(i): return TIMING[i]['start']

def frame(fi):
    t = fi / FPS
    if t < 9.46:   # hook
        im = hook_frame(t)
    elif t < 12.0:  # freeze -> title
        base = frame_cache_hook()
        k = prog(t, 9.46, 0.3)
        im = base.filter(ImageFilter.GaussianBlur(14 * k))
        im = Image.blend(im, Image.new('RGBA', (W, H), (8, 8, 14, 255)), 0.55 * k)
        a1 = ease_back(prog(t, 9.55, 0.35))
        q = ptext('हिसाबको टेन्सन?', 96, '#FFFFFF')
        out_k = prog(t, 10.75, 0.2)
        paste(im, q, W / 2, 820 - 40 * out_k, alpha=clamp(a1) * (1 - 0.65 * out_k), scale=0.8 + 0.2 * a1)
        a2 = ease_back(prog(t, 10.8, 0.35))
        if a2 > 0:
            p = pill(ptext('अब छैन।', 110, '#FFFFFF'), pad=(46, 22), fill=(*TEAL, 245), r=40)
            paste(im, p, W / 2, 1010, alpha=clamp(a2), scale=0.6 + 0.4 * a2, rot=(1 - a2) * -8)
        flash(im, t, 11.88, 0.12, 0.5)
    elif t < 41.86:
        im = phones(t)
    elif t < 48.4:
        global VIG
        VIG = VIG or vignette_img()
        im = stock_at('cheer', t, 41.86); im.alpha_composite(VIG)
        for i, name in enumerate(['Milan', 'Riya', 'Asha']):
            k = ease_out(prog(t, 42.3 + i * 0.4, 0.45)) * (1 - prog(t, 46.0, 0.3))
            chip(im, f'{name} ✓', 250 + i * 290, 1480, k)
        k = ease_back(prog(t, 42.0, 0.4)) * (1 - prog(t, 46.0, 0.3))
        if k > 0:
            p = pill(ptext('हिसाब पनि क्लियर ✓', 60), pad=(36, 18), fill=(*TEAL, 240))
            paste(im, p, W / 2, 420, alpha=clamp(k), scale=0.8 + 0.2 * k)
        confetti(im, t, 46.3)
        flash(im, t, 41.86, 0.15, 0.4)
    else:
        im = endcard(t)
    captions(im, t)
    return add_grain(im, fi, 0.035)

@functools.lru_cache(None)
def frame_cache_hook():
    return hook_frame(9.4)

def phones(t):
    # pick screen + background + headline per beat
    segs = [  # (a, e, bg variant, headline)
        (12.0, 16.7, 0, 'बिल स्क्यान'), (16.7, 21.7, 1, 'कसले कति?'), (21.7, 26.3, 2, 'QR बाट भुक्तानी'),
        (26.3, 30.5, 0, 'च्याट + इफेक्ट'), (30.5, 34.4, 1, 'सँगै खेल'), (34.4, 37.6, 2, 'घुम्न कहाँ?'), (37.6, 41.86, 0, 'आफ्नै बडी')]
    a, e, v, head = next(s for s in segs if s[0] <= t < s[1])
    im = brand_bg(v).copy()
    # screen for this moment
    cx, cy = W / 2, 905
    if t < 13.6:
        scr = still('crop.png')
    elif t < 16.7:
        scr = clip_at('split', t, 13.6)
    elif t < 19.0:
        scr = still('whosin.png')
    elif t < 21.7:
        scr = still('bill_detail.png')
    elif t < 23.4:
        scr = still('qr_clean.png')
    elif t < 26.3:
        scr = clip_at('pay', t, 23.4) if t < 26.2 else still('paid_done.png')
    elif t < 28.3:
        scr = clip_at('chat_type', t, 26.3)
    elif t < 30.5:
        scr = clip_at('chat_fx', t, 28.3)
    elif t < 34.4:
        g = 'ludo' if t < 31.75 else ('chess' if t < 33.0 else 'callbreak')
        scr = clip_at(g, t, {'ludo': 30.5, 'chess': 31.75, 'callbreak': 33.0}[g])
    elif t < 37.6:
        scr = clip_at('explore', t, 34.4)
    elif t < 40.0:
        scr = clip_at('buddy', t, 37.6)
    else:
        scr = still('patro.png')
    # entrance: slide/rotate in at each segment start; subtle float
    k = ease_out(prog(t, a, 0.45))
    float_y = math.sin(t * 1.3) * 8
    rot = (1 - k) * (6 if v % 2 else -6) + math.sin(t * 0.9) * 0.6
    scale = 0.9 + 0.1 * k
    if 30.5 <= t < 34.4:  # quick whips between games
        for gs in (30.5, 31.75, 33.0):
            kk = prog(t, gs, 0.18)
            if 0 < kk < 1: rot += (1 - kk) * 7
    phone(scr, cx + (1 - k) * 260 * (1 if v % 2 else -1), cy + float_y, scale=scale, rot=rot, alpha=clamp(k * 1.5), dst=im)
    headline(im, t, a + 0.1, e, head)
    if 12.25 <= t < 13.6: scan_line(im, t, 12.4, 13.6, (int(cx - PH_W / 2 + 40), 380, int(cx + PH_W / 2 - 40), 1220))
    flash(im, t, 12.4, 0.16, 0.7)
    if 34.4 <= t < 37.6: place_cards(im, t, 35.9)
    if 21.7 <= t < 23.4:  # QR pulse ring
        r = 220 + 60 * ((t * 1.6) % 1); al = int(200 * (1 - (t * 1.6) % 1))
        ring = Image.new('RGBA', (2 * int(r) + 20, 2 * int(r) + 20), (0, 0, 0, 0))
        ImageDraw.Draw(ring).ellipse((10, 10, 10 + 2 * r, 10 + 2 * r), outline=(*TEAL, al), width=6)
        paste(im, ring, cx, cy - 300)
    if 26.05 <= t < 26.3: flash(im, t, 26.05, 0.25, 0.25)
    if 29.05 <= t < 29.5: flash(im, t, 29.1, 0.3, 0.55)
    return im

def endcard(t):
    im = brand_bg(2).copy()
    k = ease_back(prog(t, 48.45, 0.6))
    icon = Image.open(ICON).convert('RGBA').resize((300, 300), Image.LANCZOS); icon = rounded(icon, 70)
    paste(im, icon, W / 2, 560 - (1 - k) * 80, alpha=clamp(k), scale=0.6 + 0.4 * k)
    # wordmark
    kw = ease_out(prog(t, 48.9, 0.5))
    f = ImageFont.truetype(WORDMARK, 150); wm = Image.new('RGBA', (900, 220), (0, 0, 0, 0))
    ImageDraw.Draw(wm).text((450, 110), 'Jhamgat', font=f, fill=(255, 255, 255), anchor='mm')
    paste(im, wm.crop(wm.getbbox()), W / 2, 830, alpha=kw)
    kt = ease_out(prog(t, 51.4, 0.5))
    paste(im, ptext('च्याट, हिसाब र खेल', 72, '#FFFFFF'), W / 2, 975, alpha=kt)
    k1 = ease_out(prog(t, 48.7, 0.5)) * (1 - prog(t, 54.2, 0.3))
    paste(im, ptext('साथीहरूको हरेक कुरा, एउटै एपमा।', 54, '#C9D2E3'), W / 2, 1100, alpha=k1)
    kp = ease_back(prog(t, 54.65, 0.45))
    if kp > 0:
        p = pill(ptext('Google Play Store बाट डाउनलोड गर्नुहोस्', 50, '#0B0E16'), pad=(40, 22), fill=(255, 255, 255, 255))
        paste(im, p, W / 2, 1150, alpha=clamp(kp), scale=0.8 + 0.2 * kp)
        q = pill(ptext('निःशुल्क', 52, '#FFFFFF'), pad=(34, 16), fill=(*ORANGE, 255))
        paste(im, q, W / 2, 1290, alpha=clamp(ease_back(prog(t, 56.3, 0.4))), scale=0.8 + 0.2 * clamp(ease_back(prog(t, 56.3, 0.4))))
    # the four friends bouncing along the bottom
    for i, (char, mood) in enumerate([('bagh', 'happy'), ('redpanda', 'love'), ('momo', 'laugh'), ('yeti', 'wink')]):
        kb = ease_back(prog(t, 49.3 + i * 0.15, 0.5))
        if kb <= 0: continue
        x = 180 + i * 240; y = 1650 - abs(math.sin(t * 3.2 + i)) * 26
        paste(im, buddy(char, mood, 250), x, y + (1 - kb) * 300, alpha=clamp(kb))
    fade = prog(t, 59.3, 0.7)
    if fade > 0: im.alpha_composite(Image.new('RGBA', (W, H), (0, 0, 0, int(255 * fade))))
    return im

def render(a=0, b=NF, path=None):
    os.makedirs(B, exist_ok=True)
    path = path or B + 'picture.mp4'
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
                          '-c:v', 'libx264', '-preset', 'medium', '-crf', '16', '-pix_fmt', 'yuv420p', path], stdin=subprocess.PIPE)
    for fi in range(a, b):
        p.stdin.write(frame(fi).convert('RGB').tobytes())
        if fi % 150 == 0: print('frame', fi, flush=True)
    p.stdin.close(); p.wait()

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'prep': prep()
    elif cmd == 'still':
        for s in sys.argv[2:]:
            frame(int(float(s) * FPS)).convert('RGB').save(B + f'still_{s}.jpg', quality=88)
    elif cmd == 'render': render()
