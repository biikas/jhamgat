# Jhamgat brand film, 60 s vertical (1080x1920 @30).
#   python3 film.py screens   -> per-shot phone screen sequences (build/scr/...)
#   python3 film.py phones    -> Blender renders of the 3D phones (build/ph/...)
#   python3 film.py comp      -> composited picture (build/picture.mp4)
#   python3 music.py          -> build/music.wav ; then python3 film.py final
import os, sys, json, math, random, subprocess, glob, functools
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

ROOT = os.path.dirname(os.path.abspath(__file__))
ST = ROOT + '/stills/'
B = ROOT + '/build/'
W, H, FPS = 1080, 1920, 30
DUR = 60.0
FONT = '/Users/mbank/Desktop/group-expenses/mobile/assets/fonts/'
WORDMARK = '/Users/mbank/Desktop/group-expenses/brand/fonts/Fredoka-JhamgatWordmark.ttf'
EMOJI = '/System/Library/Fonts/Apple Color Emoji.ttc'
ICON = '/Users/mbank/Desktop/group-expenses/brand/png/jhamgat-app-icon-1024.png'

def hexc(h, a=255):
    h = h.lstrip('#'); return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)

# ---------------------------------------------------------------- easing
def clamp(x, a=0.0, b=1.0): return max(a, min(b, x))
def ease_out(x): x = clamp(x); return 1 - (1 - x) ** 3
def ease_out_expo(x): x = clamp(x); return 1 if x >= 1 else 1 - 2 ** (-10 * x)
def ease_in_out(x): x = clamp(x); return 3 * x * x - 2 * x * x * x
def ease_back(x, s=1.7):
    x = clamp(x) - 1; return x * x * ((s + 1) * x + s) + 1
def prog(t, a, d): return clamp((t - a) / d)

# ---------------------------------------------------------------- fonts / text
@functools.lru_cache(None)
def font(name, size):
    p = WORDMARK if name == 'wordmark' else FONT + f'Figtree-{name}.ttf'
    return ImageFont.truetype(p, size)

@functools.lru_cache(None)
def emoji_img(ch, size):
    f = ImageFont.truetype(EMOJI, 160)
    im = Image.new('RGBA', (200, 200), (0, 0, 0, 0))
    ImageDraw.Draw(im).text((10, 10), ch, font=f, embedded_color=True)
    bb = im.getbbox() or (0, 0, 1, 1)
    im = im.crop(bb)
    s = size / 160 * 1.0
    return im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.LANCZOS)

def is_emoji(c): return ord(c) > 0x2100 and c not in '÷×—–…’“”·'

def rich_width(d, text, f, track=0):
    w = 0
    for c in text:
        if is_emoji(c): w += f.size * 1.05
        elif c == '️': continue
        else: w += d.textlength(c, font=f) + track
    return w

def draw_rich(im, xy, text, f, fill, track=0):
    d = ImageDraw.Draw(im); x, y = xy
    if track == 0 and not any(is_emoji(c) for c in text):
        d.text((x, y), text, font=f, fill=fill); return
    for c in text:
        if c == '️': continue
        if is_emoji(c):
            e = emoji_img(c, int(f.size * 0.95))
            im.alpha_composite(e, (int(x), int(y + f.size * 0.12)))
            x += f.size * 1.05
        else:
            d.text((x, y), c, font=f, fill=fill); x += d.textlength(c, font=f) + track

@functools.lru_cache(512)
def text_img(text, fname, size, color, track=0):
    """Tight RGBA image of a single line of text."""
    f = font(fname, size)
    tmp = Image.new('RGBA', (10, 10)); d = ImageDraw.Draw(tmp)
    tw = int(rich_width(d, text, f, track)) + size
    asc, desc = f.getmetrics()
    im = Image.new('RGBA', (tw, asc + desc + size // 3), (0, 0, 0, 0))
    draw_rich(im, (size // 6, 0), text, f, color, track)
    bb = im.getbbox()
    if not bb: return im
    # keep the full line height so lines align, crop only horizontally
    return im.crop((bb[0], 0, bb[2], asc + desc))

def paste_alpha(dst, src, xy, alpha=1.0):
    if alpha <= 0.003: return
    x, y = int(round(xy[0])), int(round(xy[1]))
    if alpha < 0.999:
        a = src.getchannel('A').point(lambda v: int(v * alpha)); src = src.copy(); src.putalpha(a)
    # clip
    if x >= dst.width or y >= dst.height or x + src.width <= 0 or y + src.height <= 0: return
    cx0, cy0 = max(0, -x), max(0, -y)
    cx1, cy1 = min(src.width, dst.width - x), min(src.height, dst.height - y)
    if cx0 or cy0 or cx1 < src.width or cy1 < src.height:
        src = src.crop((cx0, cy0, cx1, cy1)); x += cx0; y += cy0
    dst.alpha_composite(src, (x, y))

def scaled(im, s):
    if abs(s - 1) < 0.002: return im
    return im.resize((max(1, int(im.width * s)), max(1, int(im.height * s))), Image.BICUBIC)

# ---------------------------------------------------------------- text animation
class T:
    """A block of lines that animates in and out.
    lines: list of (text, font, size, color)  anim: rise|slam|fade|type  align: left|center"""
    def __init__(self, t0, t1, lines, x=90, y=200, anim='rise', align='left', gap=0.09, lead=1.0, out='fade', track=0):
        self.t0, self.t1, self.lines, self.x, self.y = t0, t1, lines, x, y
        self.anim, self.align, self.gap, self.lead, self.out, self.track = anim, align, gap, lead, out, track
    def draw(self, im, t):
        if t < self.t0 or t > self.t1 + 0.4: return
        y = self.y
        for i, (txt, fn, sz, col) in enumerate(self.lines):
            li = text_img(txt, fn, sz, col, self.track)
            lh = int(sz * 1.08 * self.lead)
            a0 = self.t0 + i * self.gap
            p = prog(t, a0, 0.55)
            x = self.x if self.align == 'left' else (W - li.width) / 2
            if self.align == 'right': x = W - self.x - li.width
            al = 1.0; s = 1.0; dy = 0
            if t < a0: y += lh; continue
            if self.anim == 'rise':
                e = ease_out_expo(p); dy = (1 - e) * lh * 0.9
                # mask: reveal from baseline
                h = li.height; vis = int(h * min(1, e * 1.4)) if e < 1 else h
                crop = li.crop((0, 0, li.width, h))
                m = Image.new('L', crop.size, 0); ImageDraw.Draw(m).rectangle((0, 0, crop.width, int(h - (1 - e) * h * 0.95) + 8), fill=255)
                c2 = crop.copy(); c2.putalpha(ImageChops.multiply(crop.getchannel('A'), m))
                li = c2; al = clamp(e * 1.6)
            elif self.anim == 'slam':
                e = ease_out_expo(prog(t, a0, 0.28)); s = 1.35 - 0.35 * e; al = clamp(prog(t, a0, 0.12))
            elif self.anim == 'fade':
                al = ease_out(prog(t, a0, 0.4)); dy = (1 - ease_out(prog(t, a0, 0.5))) * 30
            elif self.anim == 'type':
                n = int(len(txt) * clamp((t - a0) / max(0.3, len(txt) * 0.045)))
                if n <= 0: y += lh; continue
                li = text_img(txt[:n], fn, sz, col, self.track)
            # out
            if t > self.t1:
                po = prog(t, self.t1, 0.22)
                if self.out == 'fade': al *= 1 - po; dy -= po * 30
                elif self.out == 'cut': al = 0
            if s != 1.0:
                li2 = scaled(li, s); x2 = x - (li2.width - li.width) / 2; y2 = y + dy - (li2.height - li.height) / 2
                paste_alpha(im, li2, (x2, y2), al)
            else:
                paste_alpha(im, li, (x, y + dy), al)
            y += lh

# ---------------------------------------------------------------- backgrounds
_grain = None
def grain(i):
    global _grain
    if _grain is None:
        rng = np.random.default_rng(7); _grain = []
        for k in range(6):
            n = rng.normal(0, 1, (H // 2, W // 2)).astype(np.float32)
            g = Image.fromarray(np.clip(128 + n * 22, 0, 255).astype(np.uint8)).resize((W, H), Image.BILINEAR)
            _grain.append(g)
    return _grain[i % 6]

@functools.lru_cache(64)
def bg_img(c1, c2, cx=0.5, cy=0.62, r=1.0):
    """Radial gradient: c1 centre glow -> c2 edges."""
    yy, xx = np.mgrid[0:H // 4, 0:W // 4].astype(np.float32)
    dx = (xx / (W / 4) - cx) * (W / H); dy = yy / (H / 4) - cy
    d = np.clip(np.sqrt(dx * dx + dy * dy) / (0.85 * r), 0, 1) ** 1.3
    a, b = np.array(hexc(c1)[:3], np.float32), np.array(hexc(c2)[:3], np.float32)
    rgb = a[None, None] * (1 - d[..., None]) + b[None, None] * d[..., None]
    im = Image.fromarray(rgb.astype(np.uint8)).resize((W, H), Image.BICUBIC).convert('RGBA')
    return im

def apply_grain(im, i, amt=0.06):
    g = grain(i).convert('RGBA')
    return Image.blend(im, ImageChops.overlay(im, g), amt * 4) if amt else im

# ---------------------------------------------------------------- phone screen layers (1080x2400)
SW_, SH_ = 1080, 2400

@functools.lru_cache(64)
def still(name, fix_status=False):
    im = Image.open(ST + name + '.png').convert('RGB')
    if fix_status:   # paint a 9:41 status bar over 6:30 captures
        ref = Image.open(ST + 'explore.png').convert('RGB')
        im.paste(ref.crop((0, 0, SW_, 92)), (0, 0))
    return im

class Clip:
    def __init__(self, name, start=0.0, speed=1.0):
        self.dir = B + 'clips/' + name; self.start = start; self.speed = speed
        if not os.path.isdir(self.dir):
            os.makedirs(self.dir)
            subprocess.run(['ffmpeg', '-v', 'error', '-i', ROOT + f'/clips/{name}.mp4', '-vf', 'fps=30', self.dir + '/%05d.png'], check=True)
        self.n = len(os.listdir(self.dir))
    def frame(self, t):
        i = int((self.start + t * self.speed) * FPS) + 1
        i = max(1, min(self.n, i))
        return Image.open(f'{self.dir}/{i:05d}.png').convert('RGB')

def pops(base, rects, times, t, bg=None):
    """Hide rects in `base` until their time, then pop them in (scale from bottom edge)."""
    im = base.copy()
    for (x0, y0, x1, y1), tt in zip(rects, times):
        p = prog(t, tt, 0.35)
        fillc = bg or base.getpixel((5, (y0 + y1) // 2))
        if p >= 1: continue
        ImageDraw.Draw(im).rectangle((x0, y0, x1, y1), fill=fillc)
        if p <= 0: continue
        crop = base.crop((x0, y0, x1, y1)); e = ease_back(p, 1.4)
        s = 0.6 + 0.4 * e
        c2 = crop.resize((max(1, int(crop.width * s)), max(1, int(crop.height * s))), Image.BICUBIC)
        ax = x1 - c2.width if x0 > SW_ * 0.2 else x0   # anchor right for own bubbles, left for others
        ay = y1 - c2.height + int((1 - ease_out(p)) * 40)
        m = Image.new('L', c2.size, int(255 * clamp(p * 2.5)))
        im.paste(c2, (ax, ay), m)
    return im

def reveal_down(base, y_from, y_to, t, t0, t1, bg=None):
    """Progressively reveal content below a line (simulates replies streaming in)."""
    im = base.copy(); p = ease_out(prog(t, t0, t1 - t0))
    y = int(y_from + (y_to - y_from) * p)
    if y < y_to:
        ImageDraw.Draw(im).rectangle((0, y, SW_, y_to), fill=bg or base.getpixel((5, min(SH_ - 1, y + 4))))
    return im

def push(a, b, p, direction=1):
    """iOS/Android-style push: b slides in from the right over a."""
    e = ease_in_out(p)
    im = a.copy()
    if e > 0:
        dark = Image.new('RGB', a.size, (0, 0, 0))
        im = Image.blend(a, dark, 0.25 * e)
        im = im.crop((0, 0, SW_, SH_)); shifted = Image.new('RGB', a.size)
        shifted.paste(im, (int(-SW_ * 0.3 * e * direction), 0)); im = shifted
        if direction < 0: pass
        im.paste(b, (int(SW_ * (1 - e) * direction), 0))
    return im

def fadeimg(a, b, p): return Image.blend(a, b, ease_in_out(p))

def tap_ring(im, x, y, t, t0):
    p = prog(t, t0, 0.45)
    if p <= 0 or p >= 1: return im
    im = im.convert('RGBA'); ov = Image.new('RGBA', im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    r = 40 + 70 * ease_out(p); a = int(110 * (1 - p))
    d.ellipse((x - r, y - r, x + r, y + r), fill=(120, 120, 140, a))
    im.alpha_composite(ov); return im.convert('RGB')

def scroll_between(a, b, p, dy):
    """Crossfade with a vertical slide (reads as a scroll)."""
    e = ease_in_out(p)
    A = Image.new('RGB', a.size); A.paste(a, (0, int(-dy * e)))
    Bm = Image.new('RGB', b.size); Bm.paste(b, (0, int(dy * (1 - e))))
    return Image.blend(A, Bm, clamp(e * 1.3))

# ---- per-shot screen functions: t is seconds from the shot start
def scr_reveal(t):   return still('chats')

CHAT_BG = None
def scr_chat(t):
    base = still('chat_after2')
    rects = [(450, 1500, 630, 1560), (270, 1599, 1050, 1736), (24, 1758, 444, 1946), (24, 1962, 618, 2152)]
    return pops(base, rects, [0.55, 0.6, 1.55, 2.25], t)

def scr_ask(t):
    a, b, c, d = still('c00_ask_intro', True), still('c01_typed', True), still('c03_answer_top', True), still('c02_answer', True)
    if t < 0.7: return tap_ring(a, 330, 1030, t, 0.35)
    if t < 1.0: return fadeimg(a, b, (t - 0.7) / 0.3)
    if t < 2.0: return b
    if t < 2.35: return fadeimg(b, c, (t - 2.0) / 0.35)
    if t < 3.4: return c
    if t < 3.9: return scroll_between(c, d, (t - 3.4) / 0.5, 260)
    if t < 4.6: return d
    pl = still('b03_place', False)
    if t < 4.95: return push(tap_ring(d, 1890 // 2 - 300, 1050, t, 4.4), pl, (t - 4.6) / 0.35)
    return pl

def scr_plan(t):
    a, b = still('b05_plan_form', True), still('groupchat')
    if t < 1.6: return a
    if t < 1.95: return push(tap_ring(a, 760, 1675, t, 1.3), b, (t - 1.6) / 0.35)
    return b

def scr_split(t):
    a, b = still('bill'), still('bills')
    if t < 2.6: return a
    if t < 2.95: return push(a, b, (t - 2.6) / 0.35)
    return b

def scr_money(t): return still('money')

def scr_games(t):
    # 35.0 hub, 36.0 ludo, 37.5 callbreak, 39.0 chess, 40.5 marriage/hub, 41.5 quests
    if t < 1.0: return still('games')
    if t < 2.5: return CL['ludo'].frame(t - 1.0)
    if t < 4.0: return CL['callbreak'].frame(t - 2.5)
    if t < 5.5: return CL['chess'].frame(t - 4.0)
    return still('games_scrolled')

def scr_ai(t):
    base = still('ai')
    # reveal conversation top-to-bottom in steps
    steps = [(300, 0.0), (790, 0.45), (1010, 1.1), (1370, 1.55), (1580, 2.2), (1880, 2.6)]
    y = 300
    for yy, tt in steps:
        if t >= tt: y = yy
    nxt = [s for s in steps if s[0] > y]
    im = base.copy()
    if y < 1880:
        ImageDraw.Draw(im).rectangle((0, y, SW_, 1600 if False else 1960), fill=base.getpixel((5, 1700)))
    # animate the newest block in
    for yy, tt in steps:
        if 0 <= t - tt < 0.35 and tt > 0:
            prev = max([s[0] for s in steps if s[0] < yy], default=300)
            p = ease_out((t - tt) / 0.35)
            blk = base.crop((0, prev, SW_, yy))
            ImageDraw.Draw(im).rectangle((0, prev, SW_, yy), fill=base.getpixel((5, 1700)))
            m = Image.new('L', blk.size, int(255 * p))
            im.paste(blk, (0, prev + int((1 - p) * 40)), m)
    return im

def scr_community(t): return still('community')
def scr_offline(t): return still('offline')

CL = {}
def load_clips():
    CL['ludo'] = Clip('ludo', 1.2); CL['callbreak'] = Clip('callbreak', 0.4); CL['chess'] = Clip('chess', 1.0, 1.4)

# ---------------------------------------------------------------- shots
# phone keys: (t, loc[x,y,z], rot[x,y,z]) ; units: 1 unit ~ 62 px at z=0, y up
SHOTS = [
 dict(name='hook',     t0=0.0,  t1=6.0),
 dict(name='reveal',   t0=6.0,  t1=10.0, scr=scr_reveal,
      keys=[(0, [0, -16, -6], [70, 180, 20]), (0.9, [0, -4.4, 0], [-6, 200, 0]), (1.6, [0, -4.4, 0], [-4, 352, 2]), (4.0, [0, -4.6, 3], [-3, 368, 2])]),
 dict(name='chat',     t0=10.0, t1=15.0, scr=scr_chat,
      keys=[(0, [2.6, -5.0, 2], [-4, -20, 3]), (5.0, [1.2, -4.6, 4], [-2, -9, 1])]),
 dict(name='ask',      t0=15.0, t1=21.0, scr=scr_ask,
      keys=[(0, [-2.4, -5.2, 2], [-5, 20, -3]), (6.0, [-1.0, -4.6, 4.5], [-2, 8, -1])]),
 dict(name='plan',     t0=21.0, t1=25.0, scr=scr_plan,
      keys=[(0, [2.2, -5.0, 3], [-6, -16, 2]), (4.0, [1.4, -4.6, 4.5], [-3, -6, 0])]),
 dict(name='split',    t0=25.0, t1=32.0, scr=scr_split,
      keys=[(0, [0, -24, 0], [-30, -10, 4]), (1.9, [0, -24, 0], [-30, -10, 4]), (2.7, [0.6, -6.0, 3], [-8, -12, 2]), (7.0, [0.2, -5.8, 5], [-4, -4, 0])]),
 dict(name='money',    t0=32.0, t1=35.0, scr=scr_money,
      keys=[(0, [-2.0, -5.2, 3], [-4, 18, -2]), (3.0, [-1.2, -4.8, 5], [-2, 8, -1])]),
 dict(name='games',    t0=35.0, t1=43.0, scr=scr_games,
      keys=[(0, [0, -5.2, 2], [-8, 14, -3]), (1.0, [0, -5.0, 3], [-4, -12, 3]), (2.5, [0, -5.0, 4], [-4, 12, -3]), (4.0, [0, -5.0, 4.5], [-4, -12, 3]), (5.5, [0, -5.0, 4], [-4, 10, -2]), (8.0, [0, -4.8, 5.5], [-3, 4, 0])]),
 dict(name='ai',       t0=43.0, t1=48.0, scr=scr_ai,
      keys=[(0, [2.2, -5.0, 2], [-4, -18, 2]), (5.0, [1.0, -4.6, 4.5], [-2, -7, 1])]),
 dict(name='community',t0=48.0, t1=51.0, scr=scr_community,
      keys=[(0, [-2.0, -5.0, 2], [-5, 18, -2]), (3.0, [-1.0, -4.8, 4], [-2, 8, -1])]),
 dict(name='offline',  t0=51.0, t1=54.0, scr=scr_offline,
      keys=[(0, [0, -5.0, 0], [-6, -10, 2]), (3.0, [0, -4.8, 3], [-3, -3, 0])]),
 dict(name='finale',   t0=54.0, t1=56.5),
 dict(name='endcard',  t0=56.5, t1=60.0),
]
FINALE_PHONES = [  # screen, x, start-rot y
 ('chats', -11.0, 30), ('c02_answer', -5.5, 18), ('bill', 0.0, 0), ('callbreak', 5.5, -18), ('ai', 11.0, -30)]

def shot_at(t):
    for s in SHOTS:
        if s['t0'] <= t < s['t1']: return s
    return SHOTS[-1]

# ---------------------------------------------------------------- build steps
def build_screens():
    load_clips()
    for s in SHOTS:
        if 'scr' not in s: continue
        d = B + f"scr/{s['name']}/"; os.makedirs(d, exist_ok=True)
        n = int(round((s['t1'] - s['t0']) * FPS))
        for i in range(n):
            p = d + f'{i+1:04d}.jpg'
            if os.path.exists(p): continue
            im = s['scr'](i / FPS)
            im.resize((810, 1800), Image.LANCZOS).save(p, quality=93)
        print('screens', s['name'], n)
    # finale stills
    for name, *_ in FINALE_PHONES:
        d = B + f'scr/fin_{name}/'; os.makedirs(d, exist_ok=True)
        if not os.path.exists(d + '0001.jpg'):
            still(name, name.startswith('c0')).resize((810, 1800), Image.LANCZOS).save(d + '0001.jpg', quality=93)

def build_phones(only=None, frames=None, outdir=None):
    for s in SHOTS:
        if only and s['name'] not in only: continue
        n = int(round((s['t1'] - s['t0']) * FPS))
        out = (outdir or B + 'ph/') + s['name']
        if 'keys' in s:
            keys = [dict(f=int(round(k[0] * FPS)) + 1, loc=[k[1][0] * 0.55, k[1][1] + 1.0 if k[1][1] > -10 else k[1][1], k[1][2] * 0.35 - 1.0], rot=k[2]) for k in s['keys']]
            job = dict(frames=n, out=out, phones=[dict(seq=B + f"scr/{s['name']}", keys=keys)])
        elif s['name'] == 'finale':
            phones = []
            for i, (name, x, ry) in enumerate(FINALE_PHONES):
                z = -abs(x) * 0.55
                d = abs(i - 2)
                keys = [dict(f=1, loc=[x * 1.9, -26 - d * 3, z - 4], rot=[-40, ry * 1.6, ry * 0.2]),
                        dict(f=int(18 + d * 4), loc=[x, -3.2 - d * 0.7, z], rot=[-6, ry, ry * 0.08]),
                        dict(f=n, loc=[x * 1.06, -3.0 - d * 0.7, z + 3], rot=[-4, ry * 0.85, ry * 0.06])]
                phones.append(dict(seq=B + f'scr/fin_{name}', keys=keys))
            job = dict(frames=n, out=out, phones=phones, cam=[0, 0, 56], lens=50)
        else:
            continue
        if frames: job['only'] = frames
        elif os.path.exists(out) and len(os.listdir(out)) >= n: continue
        jp = B + f"job_{s['name']}.json"; json.dump(job, open(jp, 'w'))
        print('blender', s['name'], n, flush=True)
        subprocess.run(['blender', '-b', '-P', ROOT + '/phone_blend.py', '--', jp], check=True, stdout=subprocess.DEVNULL)

@functools.lru_cache(8)
def _shadow_kernel(): return None

def phone_layer(name, i, shade=(0, 0, 0)):
    p = B + f'ph/{name}/{i+1:04d}.png'
    if not os.path.exists(p): return None, None
    ph = Image.open(p).convert('RGBA')
    a = ph.getchannel('A').resize((W // 4, H // 4), Image.BILINEAR).filter(ImageFilter.GaussianBlur(10))
    a = a.point(lambda v: int(v * 0.42)).resize((W, H), Image.BILINEAR)
    sh = Image.new('RGBA', (W, H), shade + (0,)); sh.putalpha(a)
    sh2 = Image.new('RGBA', (W, H), (0, 0, 0, 0)); sh2.alpha_composite(sh, (0, 46))
    return ph, sh2

# ---------------------------------------------------------------- hook (notification storm)
NOTES = [
 ('Asha', 'So… where are we going? 🤔', '#E5484D'), ('Milan', 'Who’s paying this time? 😅', '#F59E0B'),
 ('Riya', 'I’ll send my share later 🙏', '#12A150'), ('Nisha', 'Wait, which group is this?', '#3B82F6'),
 ('Tenzing', 'Location pls 📍', '#8B5CF6'), ('Asha', 'Guys???', '#E5484D'),
 ('Milan', 'Did anyone book a table?', '#F59E0B'), ('Riya', 'Who owes who now? 🤯', '#12A150'),
 ('Nisha', 'My data just died 😩', '#3B82F6'), ('Tenzing', 'Bored. Anyone up for a game?', '#8B5CF6'),
 ('Asha', 'Hello??', '#E5484D'), ('Milan', 'I paid last time 🙄', '#F59E0B'),
]
@functools.lru_cache(32)
def note_card(i):
    who, msg, col = NOTES[i]
    cw, ch = 880, 176
    im = Image.new('RGBA', (cw + 60, ch + 60), (0, 0, 0, 0))
    sh = Image.new('L', im.size, 0); ImageDraw.Draw(sh).rounded_rectangle((30, 40, cw + 30, ch + 40), 44, fill=120)
    sh = sh.filter(ImageFilter.GaussianBlur(16)); im.putalpha(sh); im = Image.new('RGBA', im.size, (0, 0, 0, 0));
    shadow = Image.new('RGBA', im.size, (0, 0, 0, 0)); shadow.putalpha(sh); im.alpha_composite(shadow)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((30, 30, cw + 30, ch + 30), 44, fill=(248, 248, 250, 245))
    d.ellipse((62, 62, 62 + 96, 62 + 96), fill=hexc(col))
    f = font('ExtraBold', 46); d.text((110 - d.textlength(who[0], font=f) / 2, 82), who[0], font=f, fill='white')
    d.text((190, 58), who, font=font('Bold', 40), fill=(16, 24, 40))
    d.text((cw - 50, 62), 'now', font=font('Medium', 32), fill=(130, 136, 150))
    draw_rich(im, (190, 110), msg, font('Medium', 42), (52, 60, 78))
    return im

def draw_hook(im, t, fi):
    # 0-1.0 "Friday, 6:58 PM", 1.0-5.4 storm, 4.1 "Sound familiar?", 5.4 implode, 5.75 black
    if t < 1.15:
        T(0.15, 1.0, [('Friday, 6:58 PM', 'Bold', 64, (235, 238, 245, 255))], y=880, align='center', anim='fade').draw(im, t)
    rnd = random.Random(3)
    times = []; tt = 1.0; gap = 0.5
    for i in range(22):
        times.append(tt); tt += gap; gap = max(0.12, gap * 0.82)
    implode = ease_in_out(prog(t, 5.3, 0.4))
    for i, t_in in enumerate(times):
        if t < t_in: break
        card = note_card(i % len(NOTES))
        p = ease_out_expo(prog(t, t_in, 0.4))
        ang = rnd.uniform(-7, 7) * (1 if i > 3 else 0.3)
        tx = rnd.uniform(-60, 60) if i > 3 else 0
        ty = 260 + (i * 190) % 1380 + rnd.uniform(-30, 30) if i > 3 else 420 + i * 230
        side = rnd.choice([-1, 1])
        x = (W - card.width) / 2 + tx + side * (1 - p) * 500
        s = 0.92 + 0.08 * p
        c = card.rotate(ang * p, resample=Image.BICUBIC, expand=True)
        c = scaled(c, s * (1 - implode * 0.9))
        cx, cy = x + card.width / 2, ty + card.height / 2
        cx += (W / 2 - cx) * implode; cy += (H / 2 - cy) * implode
        paste_alpha(im, c, (cx - c.width / 2, cy - c.height / 2), clamp(p * 1.5) * (1 - implode))
    # shake as it peaks
    if 3.6 < t < 5.3:
        amp = 10 * prog(t, 3.6, 1.6); r = random.Random(fi)
        im2 = Image.new('RGBA', im.size, (8, 10, 16, 255)); im2.alpha_composite(im, (int(r.uniform(-amp, amp)), int(r.uniform(-amp, amp)))); im.paste(im2)
    if 4.05 < t < 5.5:
        dark = Image.new('RGBA', im.size, (5, 7, 12, int(170 * ease_out(prog(t, 4.05, 0.25)) * (1 - prog(t, 5.3, 0.2)))))
        im.alpha_composite(dark)
        T(4.1, 5.25, [('Sound familiar?', 'Black', 132, (255, 255, 255, 255))], y=860, align='center', anim='slam', out='cut').draw(im, t)

# ---------------------------------------------------------------- shot overlays (text + bg)
WHITE = (255, 255, 255, 255); SOFT = (255, 255, 255, 215)
MINT = hexc('#8EEAC8')
def cap(txt, sz=46, col=SOFT): return (txt, 'SemiBold' if os.path.exists(FONT + 'Figtree-SemiBold.ttf') else 'Medium', sz, col)
def big(txt, sz=150, col=WHITE): return (txt, 'Black', sz, col)

TEXTS = {
 'reveal': [T(6.45, 7.85, [big('Meet', 150), big('Jhamgat.', 150, MINT)], y=170, out='fade'),
            T(8.0, 10.0, [('Everything your', 'Black', 112, WHITE), ('group does.', 'Black', 112, WHITE), ('One app.', 'Black', 112, MINT)], y=150, gap=0.12, out='cut')],
 'chat': [T(10.05, 15.0, [big('Chat.', 126)], y=130, anim='slam', out='cut'),
          T(10.55, 15.0, [big('Call.', 126)], y=262, anim='slam', out='cut'),
          T(11.05, 15.0, [big('Share.', 126)], y=394, anim='slam', out='cut')],
 'ask': [T(15.05, 17.4, [big('Kata jane?', 150), cap('Where should we go?', 52)], y=200, out='fade'),
         T(17.55, 21.0, [('Just ask', 'Black', 132, WHITE), ('Jhamgat.', 'Black', 132, WHITE), cap('Real places nearby, picked for your group.', 40)], y=150, out='cut')],
 'plan': [T(21.05, 25.0, [big('Plan it.', 140), big('Everyone’s in.', 140, (255, 255, 255, 170))], y=170, gap=0.5, out='cut')],
 'split': [],  # custom (numbers)
 'money': [T(32.05, 35.0, [('Get paid back.', 'Black', 112, WHITE), ('Without the', 'Black', 112, (255, 255, 255, 150)), ('awkward ask.', 'Black', 112, (255, 255, 255, 150))], y=150, gap=0.1, out='cut')],
 'games': [],  # custom (slams)
 'ai': [T(43.05, 48.0, [('Your own', 'Black', 124, WHITE), ('AI assistant.', 'Black', 124, WHITE), cap('It remembers. It reminds. It gets it done.', 40)], y=160, out='cut')],
 'community': [T(48.05, 51.0, [('See what your', 'Black', 112, WHITE), ('people are up to.', 'Black', 112, WHITE)], y=170, out='cut')],
 'offline': [T(51.05, 54.0, [big('No internet?', 130)], y=170, anim='slam', out='cut'),
             T(52.0, 54.0, [big('Still Jhamgat.', 130, MINT), cap('Games and your money notebook work offline.', 40)], y=330, out='cut')],
}

BG = {  # centre colour, edge colour
 'reveal': ('#0E7A68', '#03241F'), 'chat': ('#3D74FF', '#1238C9'), 'ask': ('#FF8A3D', '#E5480B'),
 'plan': ('#FF6B5E', '#D92D20'), 'split': ('#1DBF84', '#067A50'), 'money': ('#14806E', '#063A33'),
 'ai': ('#6B4BFF', '#2A178F'), 'community': ('#FF4FA0', '#C0105C'), 'offline': ('#26304D', '#080B16'),
}
GAME_BG = [(0, 1.0, ('#8B5CF6', '#4C1D95')), (1.0, 2.5, ('#F2555A', '#B4161B')), (2.5, 4.0, ('#1CA77A', '#075A40')),
           (4.0, 5.5, ('#3A3550', '#0F0C1A')), (5.5, 8.0, ('#D63384', '#7A0F45'))]
GAME_WORDS = [(0.05, 'Game night?'), (1.0, 'LUDO'), (2.5, 'CALLBREAK'), (4.0, 'CHESS'), (5.5, 'Win points.')]

def fmt_npr(v): return f'NPR {int(v):,}'

def draw_split_text(im, t):   # t local to shot (25.0)
    if t < 2.0:
        v = 3200 * ease_out(prog(t, 0.1, 0.8))
        li = text_img(fmt_npr(round(v / 10) * 10), 'Black', 200, WHITE)
        paste_alpha(im, li, ((W - li.width) / 2, 600), clamp(t / 0.15))
        if t > 0.95:
            l2 = text_img('÷ 4 friends', 'Black', 120, (255, 255, 255, 190)); e = ease_out_expo(prog(t, 0.95, 0.3))
            paste_alpha(scaled(im, 1) if False else im, scaled(l2, 1.3 - 0.3 * e), ((W - l2.width * (1.3 - 0.3 * e)) / 2, 860), clamp(e * 2))
        if t > 1.4:
            l3 = text_img('= NPR 800 each', 'Black', 120, MINT); e = ease_out_expo(prog(t, 1.4, 0.3))
            paste_alpha(im, scaled(l3, 1.3 - 0.3 * e), ((W - l3.width * (1.3 - 0.3 * e)) / 2, 1020), clamp(e * 2))
    else:
        T(2.1, 7.0, [big('Split any bill', 120), big('in seconds.', 120)], y=150, out='cut').draw(im, t)
        T(4.7, 7.0, [('Hisab chukta.', 'Black', 84, MINT)], y=430, anim='slam', out='cut').draw(im, t)

def draw_games_text(im, t):
    for i, (tt, w) in enumerate(GAME_WORDS):
        nt = GAME_WORDS[i + 1][0] if i + 1 < len(GAME_WORDS) else 8.0
        if tt <= t < nt:
            if w == 'Win points.':
                T(tt, 8.0, [big('Win points.', 130), big('Top the board.', 130, (255, 255, 255, 170))], y=170, gap=0.45, out='cut').draw(im, t)
            elif w == 'Game night?':
                T(tt, nt, [big(w, 140)], y=200, anim='slam', out='cut').draw(im, t)
            else:
                T(tt, nt, [(w, 'Black', 170, WHITE)], y=180, anim='slam', align='center', track=6, out='cut').draw(im, t)

def draw_finale(im, t, fi):   # t local (54.0)
    bg = bg_img('#13917B', '#04302A'); im.alpha_composite(bg)
    ph, sh = phone_layer('finale', fi)
    if ph: im.alpha_composite(sh); im.alpha_composite(ph)
    words = [(0.0, 'Chat.'), (0.5, 'Plan.'), (1.0, 'Split.'), (1.5, 'Play.')]
    for i, (tt, w) in enumerate(words):
        nt = words[i + 1][0] if i + 1 < len(words) else 2.0
        if tt <= t < nt: T(tt, nt, [(w, 'Black', 190, WHITE)], y=230, anim='slam', align='center', out='cut').draw(im, t)
    if t >= 2.0:
        T(2.0, 2.5, [('All in one app.', 'Black', 120, MINT)], y=250, anim='slam', align='center', out='cut').draw(im, t)

@functools.lru_cache(1)
def icon_img(): return Image.open(ICON).convert('RGBA')

def draw_endcard(im, t):   # t local (56.5)
    im.alpha_composite(bg_img('#0E7A68', '#02221D', cy=0.45))
    # light burst
    p = ease_out(prog(t, 0, 0.6))
    ic = icon_img(); s = 0.42 * ease_back(prog(t, 0.0, 0.55), 2.2) if t < 0.55 else 0.42
    if s > 0.01:
        icn = ic.resize((int(1024 * s), int(1024 * s)), Image.LANCZOS)
        m = Image.new('L', icn.size, 0); ImageDraw.Draw(m).rounded_rectangle((0, 0, icn.width - 1, icn.height - 1), int(icn.width * 0.23), fill=255)
        icn.putalpha(ImageChops.multiply(icn.getchannel('A'), m))
        glow = Image.new('RGBA', (icn.width + 200, icn.height + 200), (0, 0, 0, 0))
        ImageDraw.Draw(glow).rounded_rectangle((100, 130, 100 + icn.width, 130 + icn.height), int(icn.width * 0.23), fill=(0, 0, 0, 120))
        glow = glow.filter(ImageFilter.GaussianBlur(40))
        paste_alpha(im, glow, ((W - glow.width) / 2, 640 - icn.height / 2 - 100))
        paste_alpha(im, icn, ((W - icn.width) / 2, 640 - icn.height / 2))
    if t > 0.45:
        e = ease_out_expo(prog(t, 0.45, 0.6))
        wm = text_img('Jhamgat', 'wordmark', 190, (250, 246, 238, 255))
        paste_alpha(im, wm, ((W - wm.width) / 2, 900 + (1 - e) * 60), clamp(e * 1.5))
    T(1.0, 9, [('Jhamgat garau.', 'Black', 84, MINT)], y=1150, align='center', anim='rise').draw(im, t)
    T(1.25, 9, [('Chat, split bills, plan and play with your people.', 'Medium', 40, (255, 255, 255, 210))], y=1265, align='center', anim='fade').draw(im, t)
    if t > 1.6:
        e = ease_out_expo(prog(t, 1.6, 0.5))
        pill_w, pill_h = 600, 120
        pill = Image.new('RGBA', (pill_w, pill_h), (0, 0, 0, 0)); d = ImageDraw.Draw(pill)
        d.rounded_rectangle((0, 0, pill_w - 1, pill_h - 1), 60, fill=(250, 246, 238, 255))
        tx = 'Free on Google Play'; f = font('ExtraBold', 46)
        d.text(((pill_w - d.textlength(tx, font=f)) / 2, 30), tx, font=f, fill=hexc('#07493F'))
        paste_alpha(im, scaled(pill, 0.9 + 0.1 * e), ((W - pill_w * (0.9 + 0.1 * e)) / 2, 1520), clamp(e * 1.5))

# ---------------------------------------------------------------- frame
def render_frame(fi):
    t = fi / FPS
    im = Image.new('RGBA', (W, H), (8, 10, 16, 255))
    s = shot_at(t); lt = t - s['t0']; name = s['name']
    if name == 'hook':
        im.alpha_composite(bg_img('#1A2033', '#05070C', cy=0.45)); draw_hook(im, t, fi)
    elif name == 'finale':
        draw_finale(im, lt, int(round(lt * FPS)))
    elif name == 'endcard':
        draw_endcard(im, lt)
    else:
        if name == 'games':
            c = next(c for a, b, c in GAME_BG if a <= lt < b)
        else:
            c = BG[name]
        im.alpha_composite(bg_img(*c))
        # flash on the drop
        k = int(round(lt * FPS))
        ph, sh = phone_layer(name, k, tuple(int(v * 0.35) for v in hexc(c[1])[:3]))
        if ph: im.alpha_composite(sh); im.alpha_composite(ph)
        if name == 'split': draw_split_text(im, lt)
        elif name == 'games': draw_games_text(im, lt)
        for tx in TEXTS.get(name, []): tx.draw(im, t)
        if name == 'offline':
            pass
    # drop flashes
    for tf, dur, a in [(6.0, 0.35, 0.9), (54.0, 0.25, 0.5), (56.5, 0.3, 0.6)]:
        if tf <= t < tf + dur:
            im.alpha_composite(Image.new('RGBA', (W, H), (255, 255, 255, int(255 * a * (1 - (t - tf) / dur)))))
    if 5.75 <= t < 6.0: im = Image.new('RGBA', (W, H), (0, 0, 0, 255))
    out = apply_grain(im.convert('RGB').convert('RGBA'), fi, 0.035)
    # fade in from black / out
    return out.convert('RGB')

def comp(a=0.0, b=DUR, path=B + 'picture.mp4'):
    load_clips()
    p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-',
                          '-c:v', 'libx264', '-preset', 'slow', '-crf', '14', '-pix_fmt', 'yuv420p', path], stdin=subprocess.PIPE)
    for fi in range(int(a * FPS), int(b * FPS)):
        p.stdin.write(render_frame(fi).tobytes())
        if fi % 60 == 0: print('frame', fi, flush=True)
    p.stdin.close(); p.wait()

def stills_at(ts, path):
    load_clips()
    ims = [render_frame(int(t * FPS)).resize((270, 480)) for t in ts]
    cols = min(8, len(ims)); rows = (len(ims) + cols - 1) // cols
    sheet = Image.new('RGB', (270 * cols, 480 * rows))
    for i, x in enumerate(ims): sheet.paste(x, ((i % cols) * 270, (i // cols) * 480))
    sheet.save(path)

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'screens': build_screens()
    elif cmd == 'phones': build_phones(sys.argv[2:] or None)
    elif cmd == 'phtest': build_phones(sys.argv[2].split(','), [int(x) for x in sys.argv[3].split(',')], B + 'ph/')
    elif cmd == 'comp': comp(*(float(x) for x in sys.argv[2:4])) if len(sys.argv) > 2 else comp()
    elif cmd == 'sheet': stills_at([float(x) for x in sys.argv[3:]], sys.argv[2])
    elif cmd == 'final':
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', B + 'picture.mp4', '-i', B + 'music.wav', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '256k', '-shortest', ROOT + '/out/Jhamgat-Film-60s.mp4'], check=True)
