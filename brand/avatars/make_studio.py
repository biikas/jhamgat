#!/usr/bin/env python3
"""Jhamgat avatar set, "Studio" edition: calm, editorial artwork instead of cartoons.

Writes SVGs to brand/avatars/studio/ and 384 px PNGs to mobile/assets/avatars/, plus index.txt.
Rendering needs rsvg-convert (brew install librsvg).  Run:  python3 brand/avatars/make_studio.py
Every piece is drawn so it still reads inside the round crop the app uses.
"""
import math
import os
import random
import subprocess

ROOT = os.path.dirname(os.path.abspath(__file__))
SVG_DIR = os.path.join(ROOT, 'studio')
OUT = os.path.join(ROOT, '..', '..', 'mobile', 'assets', 'avatars')
S = 384
C = S / 2

# A muted, grown-up palette.
INK = '#1B2533'
SAND = '#EADFCF'
CREAM = '#F6F1E9'

SKIN = ['#F3D2B8', '#E7B995', '#D39A72', '#B97A52', '#93593A', '#6E4129']


def svg(body, defs=''):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 {S} {S}">'
            f'<defs>{defs}</defs>{body}</svg>')


def lin(id_, a, b, x1=0, y1=0, x2=0, y2=1):
    return (f'<linearGradient id="{id_}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">'
            f'<stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>')


def shade(hex_, f):
    """Darken (f<1) or lighten (f>1) a colour."""
    h = hex_.lstrip('#')
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    if f < 1:
        r, g, b = (int(v * f) for v in (r, g, b))
    else:
        r, g, b = (int(v + (255 - v) * (f - 1)) for v in (r, g, b))
    return f'#{r:02X}{g:02X}{b:02X}'


# ---------------------------------------------------------------- people

def portrait(bg, skin, hair, hair_col, shirt, extra=()):
    bg2 = shade(bg, 0.9)
    defs = lin('bg', bg, bg2) + lin('sh', shirt, shade(shirt, 0.82))
    skin_d = shade(skin, 0.86)
    back, front = '', ''
    hc, hd = hair_col, shade(hair_col, 0.8)
    if hair == 'long':
        back = f'<path d="M118 170 C112 100 150 74 192 74 C236 74 272 100 266 170 L272 300 C240 312 144 312 112 300 Z" fill="{hd}"/>'
        front = f'<path d="M130 168 C126 104 160 86 194 86 C232 88 258 112 254 170 C246 132 216 112 180 118 C156 124 138 140 130 168 Z" fill="{hc}"/>'
    elif hair == 'bun':
        back = f'<circle cx="192" cy="84" r="28" fill="{hd}"/>'
        front = f'<path d="M132 166 C128 106 162 90 194 90 C230 90 258 112 252 166 C240 130 214 118 192 118 C166 118 142 132 132 166 Z" fill="{hc}"/>'
    elif hair == 'short':
        front = f'<path d="M132 160 C126 98 166 80 200 86 C240 92 260 122 252 162 C246 138 228 122 196 120 C164 120 142 136 132 160 Z" fill="{hc}"/>'
    elif hair == 'side':
        front = f'<path d="M130 166 C124 100 168 78 206 86 C244 94 262 126 254 160 C232 128 196 118 168 126 C150 134 138 148 130 166 Z" fill="{hc}"/>'
    elif hair == 'curly':
        bumps = ''.join(f'<circle cx="{192 + 62 * math.cos(a):.0f}" cy="{150 + 66 * math.sin(a):.0f}" r="24" fill="{hc}"/>'
                        for a in [math.pi * (1.0 + i / 8) for i in range(9)])
        back = bumps
        front = f'<path d="M136 150 C140 110 170 96 192 96 C220 96 246 112 248 150 C230 132 210 126 192 126 C172 126 152 132 136 150 Z" fill="{hc}"/>'
    elif hair == 'topi':
        # Dhaka topi: a slanted cap with the woven pattern.
        defs += ('<pattern id="dhaka" width="18" height="18" patternUnits="userSpaceOnUse">'
                 '<rect width="18" height="18" fill="#2C3E50"/><path d="M9 1 L17 9 L9 17 L1 9 Z" fill="#C0392B"/>'
                 '<path d="M9 5 L13 9 L9 13 L5 9 Z" fill="#F1C40F"/></pattern>')
        front = (f'<path d="M136 150 C140 120 160 112 192 112 C226 112 246 120 250 150 Z" fill="{hc}"/>'
                 '<path d="M132 122 L140 74 L250 86 L254 126 C214 116 170 114 132 122 Z" fill="url(#dhaka)"/>'
                 '<path d="M132 122 C170 114 214 116 254 126" stroke="#1B2533" stroke-width="4" fill="none" opacity=".35"/>')
    elif hair == 'beanie':
        front = (f'<path d="M128 150 C126 96 160 76 192 76 C226 76 260 96 256 150 Z" fill="{hc}"/>'
                 f'<rect x="124" y="136" width="136" height="26" rx="12" fill="{hd}"/>'
                 f'<circle cx="192" cy="72" r="14" fill="{hd}"/>')
    elif hair == 'scarf':
        back = f'<path d="M112 176 C108 98 150 70 192 70 C236 70 276 98 272 176 L286 330 L98 330 Z" fill="{hd}"/>'
        front = f'<path d="M126 180 C120 108 156 82 192 82 C230 82 264 108 258 180 C250 132 226 112 192 112 C158 112 134 132 126 180 Z" fill="{hc}"/>'
    elif hair == 'bald':
        front = ''

    head = (f'<ellipse cx="134" cy="172" rx="10" ry="15" fill="{skin_d}"/>'
            f'<ellipse cx="250" cy="172" rx="10" ry="15" fill="{skin_d}"/>'
            f'<ellipse cx="192" cy="164" rx="60" ry="68" fill="{skin}"/>')
    neck = (f'<path d="M168 214 L216 214 L220 262 C206 272 178 272 164 262 Z" fill="{skin_d}"/>')
    body = (f'<path d="M58 384 C62 318 98 282 150 270 C170 284 214 284 234 270 C286 282 322 318 326 384 Z" fill="url(#sh)"/>'
            f'<path d="M160 272 C176 292 208 292 224 272" stroke="{shade(shirt, 1.35)}" stroke-width="6" fill="none" stroke-linecap="round"/>')
    acc = ''
    for e in extra:
        if e == 'glasses':
            acc += ('<g fill="none" stroke="#1B2533" stroke-width="5">'
                    '<rect x="146" y="150" width="40" height="30" rx="10"/><rect x="198" y="150" width="40" height="30" rx="10"/>'
                    '<path d="M186 162 L198 162"/></g>')
        if e == 'beard':
            acc += f'<path d="M140 176 C146 230 170 240 192 240 C214 240 238 230 244 176 C236 206 218 214 192 214 C166 214 148 206 140 176 Z" fill="{hd}"/>'
        if e == 'earrings':
            acc += '<circle cx="134" cy="194" r="5" fill="#D9A441"/><circle cx="250" cy="194" r="5" fill="#D9A441"/>'
        if e == 'tika':
            acc += '<ellipse cx="192" cy="136" rx="5" ry="8" fill="#C0392B"/>'
        if e == 'mala':
            acc += ''.join(f'<circle cx="{192 + 46 * math.cos(a):.0f}" cy="{276 + 26 * math.sin(a):.0f}" r="5" fill="#D9A441"/>'
                           for a in [math.pi * (0.1 + 0.8 * i / 10) for i in range(11)])
        if e == 'collar':
            acc += f'<path d="M150 272 L192 318 L234 272 L222 268 L192 300 L162 268 Z" fill="{CREAM}"/>'
    shadow = '<ellipse cx="192" cy="384" rx="170" ry="40" fill="#000" opacity=".06"/>'
    # Zoomed in on the face so it fills the round crop.
    figure = f'<g transform="translate(192 205) scale(1.32) translate(-192 -190)">{back}{neck}{body}{head}{front}{acc}</g>'
    return svg(f'<rect width="{S}" height="{S}" fill="url(#bg)"/>{shadow}{figure}', defs)


PEOPLE = [
    ('maya', dict(bg='#9CB8C9', skin=SKIN[1], hair='long', hair_col='#2B1E16', shirt='#C8643B', extra=('earrings', 'tika'))),
    ('arjun', dict(bg='#D8C3A5', skin=SKIN[3], hair='short', hair_col='#1E1A17', shirt='#2F4858')),
    ('dai-topi', dict(bg='#A7C4A0', skin=SKIN[2], hair='topi', hair_col='#3A2A20', shirt=CREAM, extra=('collar',))),
    ('sita', dict(bg='#E2B4A6', skin=SKIN[2], hair='bun', hair_col='#1E1A17', shirt='#5B3A5E', extra=('mala', 'tika'))),
    ('rohan', dict(bg='#B8C5D6', skin=SKIN[0], hair='side', hair_col='#5A3B24', shirt='#3E6259', extra=('glasses',))),
    ('nima', dict(bg='#C9D6DF', skin=SKIN[1], hair='beanie', hair_col='#B23A48', shirt='#36454F')),
    ('kabir', dict(bg='#E6CFA7', skin=SKIN[4], hair='short', hair_col='#15110E', shirt='#6B8F71', extra=('beard',))),
    ('asha', dict(bg='#CDB4DB', skin=SKIN[3], hair='curly', hair_col='#24170F', shirt='#2F6F6B', extra=('earrings',))),
    ('hajurba', dict(bg='#D5CABD', skin=SKIN[2], hair='topi', hair_col='#D9D4CC', shirt='#7A6A58', extra=('glasses', 'collar'))),
    ('zara', dict(bg='#A9C6C2', skin=SKIN[4], hair='scarf', hair_col='#8C4A5E', shirt='#8C4A5E')),
    ('dev', dict(bg='#F0C987', skin=SKIN[5], hair='bald', hair_col='#1E1A17', shirt='#1D3557', extra=('beard', 'glasses'))),
    ('priya', dict(bg='#B9D4C3', skin=SKIN[0], hair='long', hair_col='#7A4B2A', shirt='#E9C46A', extra=('glasses',))),
    ('tenzing', dict(bg='#AFC0CF', skin=SKIN[2], hair='beanie', hair_col='#E9C46A', shirt='#B23A48', extra=('beard',))),
    ('laxmi', dict(bg='#E8B7A0', skin=SKIN[4], hair='bun', hair_col='#15110E', shirt='#2A9D8F', extra=('earrings', 'tika'))),
    ('sam', dict(bg='#C7C1E0', skin=SKIN[3], hair='side', hair_col='#15110E', shirt='#E76F51')),
    ('hajurama', dict(bg='#E3D5C8', skin=SKIN[1], hair='bun', hair_col='#DAD6CF', shirt='#9B2335', extra=('glasses', 'tika'))),
]


# ---------------------------------------------------------------- Himalaya

def ridge(rng, y, amp, n, peak=None):
    """A mountain ridge path from the left edge to the right, filled down to the bottom."""
    pts = []
    for i in range(n + 1):
        x = S * i / n
        h = y - rng.random() * amp
        if peak and abs(x - peak[0]) < S / n:
            h = peak[1]
        pts.append((x, h))
    d = f'M0 {S} L0 {pts[0][1]:.0f} '
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        mx = (x0 + x1) / 2
        d += f'L{mx:.0f} {min(y0, y1) - amp * 0.25 * rng.random():.0f} L{x1:.0f} {y1:.0f} '
    return d + f'L{S} {S} Z'


def landscape(seed, sky, layers, sun=None, stars=False, snow=False, extra=''):
    rng = random.Random(seed)
    defs = lin('sky', *sky)
    body = f'<rect width="{S}" height="{S}" fill="url(#sky)"/>'
    if stars:
        body += ''.join(f'<circle cx="{rng.random() * S:.0f}" cy="{rng.random() * S * 0.5:.0f}" r="{rng.random() * 1.6 + .4:.1f}" fill="#fff" opacity="{rng.random() * .6 + .3:.2f}"/>'
                        for _ in range(60))
    if sun:
        x, y, r, col = sun
        body += f'<circle cx="{x}" cy="{y}" r="{r * 2.2}" fill="{col}" opacity=".18"/><circle cx="{x}" cy="{y}" r="{r}" fill="{col}"/>'
    for i, (y, amp, n, col) in enumerate(layers):
        d = ridge(rng, y, amp, n)
        body += f'<path d="{d}" fill="{col}"/>'
        if snow and i == 0:
            # Snow caps: the same ridge, clipped to its top band.
            body += (f'<clipPath id="cap{i}"><rect x="0" y="0" width="{S}" height="{y - amp * 0.55:.0f}"/></clipPath>'
                     f'<path d="{d}" fill="#FFFFFF" opacity=".92" clip-path="url(#cap{i})"/>')
    return svg(body + extra, defs)


def fishtail():
    defs = lin('sky', '#F7C59F', '#F4E1D2') + lin('lake', '#A3C4D9', '#7FA7C2')
    body = (f'<rect width="{S}" height="{S}" fill="url(#sky)"/>'
            '<circle cx="290" cy="120" r="70" fill="#FFF3E0" opacity=".5"/>'
            '<path d="M60 250 L150 150 L178 96 L192 60 L204 100 L214 80 L236 150 L330 250 Z" fill="#E8DCD8"/>'
            '<path d="M178 96 L192 60 L204 100 L214 80 L226 124 C210 118 196 128 186 120 C178 116 172 118 166 120 Z" fill="#FFFFFF"/>'
            '<path d="M0 250 L70 196 L120 230 L200 190 L270 226 L330 200 L384 236 L384 270 L0 270 Z" fill="#8A9A8E"/>'
            '<rect y="262" width="384" height="122" fill="url(#lake)"/>'
            '<path d="M60 262 L150 330 L178 356 L192 372 L204 352 L330 262 Z" fill="#FFFFFF" opacity=".18"/>'
            '<path d="M150 312 L230 312 L218 322 L162 322 Z" fill="#C8643B"/><path d="M190 312 L190 286 L206 306 Z" fill="#F6F1E9"/>')
    return svg(body, defs)


def flags_scene():
    defs = lin('sky', '#8FB8DE', '#DCEAF5')
    body = (f'<rect width="{S}" height="{S}" fill="url(#sky)"/>'
            f'<path d="{ridge(random.Random(3), 250, 90, 6)}" fill="#E9EEF3"/>'
            f'<path d="{ridge(random.Random(4), 320, 50, 5)}" fill="#5E7D8C"/>'
            '<path d="M-10 120 Q192 210 394 110" stroke="#4A4A4A" stroke-width="2" fill="none"/>')
    cols = ['#2E6DB4', '#F6F1E9', '#C0392B', '#3E8E5C', '#E9B949']
    for i in range(12):
        t = (i + 0.5) / 12
        x = -10 + 404 * t
        y = (1 - t) ** 2 * 120 + 2 * (1 - t) * t * 210 + t * t * 110
        body += f'<path d="M{x - 11:.0f} {y:.0f} L{x + 11:.0f} {y + 2:.0f} L{x + 9:.0f} {y + 30:.0f} L{x - 13:.0f} {y + 28:.0f} Z" fill="{cols[i % 5]}"/>'
    return svg(body, defs)


# ---------------------------------------------------------------- heritage (line and shape art)

def pagoda():
    defs = lin('bg', '#E07A4F', '#8E3B2E')
    roof = '#2A1B17'
    body = f'<rect width="{S}" height="{S}" fill="url(#bg)"/><circle cx="192" cy="150" r="120" fill="#F7C59F" opacity=".25"/>'
    tiers = [(92, 160), (148, 130), (198, 104), (240, 80)]
    for i, (y, w) in enumerate(tiers[::-1]):
        pass
    y0 = 300
    for i, w in enumerate([170, 136, 104, 74]):
        y = y0 - i * 52
        body += f'<rect x="{192 - w * 0.36:.0f}" y="{y - 26}" width="{w * 0.72:.0f}" height="28" fill="#7A3B26"/>'
        body += f'<path d="M{192 - w / 2 - 14:.0f} {y - 22} Q192 {y - 58} {192 + w / 2 + 14:.0f} {y - 22} L{192 + w / 2:.0f} {y - 30} Q192 {y - 50} {192 - w / 2:.0f} {y - 30} Z" fill="{roof}"/>'
    body += '<path d="M192 62 L200 110 L184 110 Z" fill="#D9A441"/><rect x="100" y="300" width="184" height="14" fill="#3B241C"/><rect x="80" y="314" width="224" height="70" fill="#2A1B17"/>'
    return svg(body, defs)


def stupa():
    defs = lin('bg', '#2F4858', '#1B2533')
    body = (f'<rect width="{S}" height="{S}" fill="url(#bg)"/>'
            '<path d="M70 300 Q192 150 314 300 Z" fill="#F6F1E9"/>'
            '<rect x="58" y="296" width="268" height="20" fill="#DCD3C4"/><rect x="40" y="316" width="304" height="68" fill="#C9BCA7"/>'
            '<rect x="150" y="152" width="84" height="54" fill="#D9A441"/>'
            '<path d="M166 176 Q176 166 186 176 M198 176 Q208 166 218 176" stroke="#1B2533" stroke-width="5" fill="none" stroke-linecap="round"/>'
            '<path d="M192 182 Q186 192 194 196" stroke="#1B2533" stroke-width="4" fill="none" stroke-linecap="round"/>'
            '<path d="M158 152 L192 60 L226 152 Z" fill="#D9A441"/>'
            + ''.join(f'<rect x="{165 + i * 1.5}" y="{140 - i * 12}" width="{54 - i * 3}" height="4" fill="#B38633"/>' for i in range(7)))
    return svg(body, defs)


def mandala(bg, fg, acc):
    body = f'<rect width="{S}" height="{S}" fill="{bg}"/>'
    for ring, (r, n, col, op) in enumerate([(150, 16, fg, .25), (118, 12, fg, .45), (86, 8, acc, .8), (52, 8, fg, .9)]):
        for i in range(n):
            a = 2 * math.pi * i / n
            x, y = C + r * math.cos(a) * 0.55, C + r * math.sin(a) * 0.55
            body += (f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="{r * 0.42:.1f}" ry="{r * 0.16:.1f}" fill="{col}" opacity="{op}" '
                     f'transform="rotate({math.degrees(a):.1f} {x:.1f} {y:.1f})"/>')
    body += f'<circle cx="{C}" cy="{C}" r="20" fill="{acc}"/><circle cx="{C}" cy="{C}" r="8" fill="{bg}"/>'
    return svg(body)


def dhaka():
    defs = ('<pattern id="p" width="64" height="64" patternUnits="userSpaceOnUse">'
            '<rect width="64" height="64" fill="#1B2533"/>'
            '<path d="M32 4 L60 32 L32 60 L4 32 Z" fill="#B23A48"/><path d="M32 16 L48 32 L32 48 L16 32 Z" fill="#E9B949"/>'
            '<path d="M32 26 L38 32 L32 38 L26 32 Z" fill="#1B2533"/>'
            '<path d="M0 0 L8 8 M64 0 L56 8 M0 64 L8 56 M64 64 L56 56" stroke="#2A9D8F" stroke-width="5"/></pattern>')
    return svg(f'<rect width="{S}" height="{S}" fill="url(#p)"/>', defs)


def rhododendron():
    defs = lin('bg', '#F3E3DC', '#E7CFC4')
    body = f'<rect width="{S}" height="{S}" fill="url(#bg)"/>'
    leaves = ''.join(f'<ellipse cx="{C + 105 * math.cos(a):.0f}" cy="{C + 105 * math.sin(a):.0f}" rx="58" ry="20" fill="#3E6259" '
                     f'transform="rotate({math.degrees(a):.0f} {C + 105 * math.cos(a):.0f} {C + 105 * math.sin(a):.0f})"/>'
                     for a in [math.pi * (0.15 + i * 0.4) for i in range(5)])
    petals = ''.join(f'<ellipse cx="{C + 46 * math.cos(a):.0f}" cy="{C + 46 * math.sin(a):.0f}" rx="52" ry="40" fill="#C0392B" '
                     f'transform="rotate({math.degrees(a):.0f} {C + 46 * math.cos(a):.0f} {C + 46 * math.sin(a):.0f})"/>'
                     for a in [2 * math.pi * i / 5 - math.pi / 2 for i in range(5)])
    inner = ''.join(f'<ellipse cx="{C + 30 * math.cos(a):.0f}" cy="{C + 30 * math.sin(a):.0f}" rx="26" ry="18" fill="#E05A47" '
                    f'transform="rotate({math.degrees(a):.0f} {C + 30 * math.cos(a):.0f} {C + 30 * math.sin(a):.0f})"/>'
                    for a in [2 * math.pi * i / 5 - math.pi / 2 + 0.6 for i in range(5)])
    stam = ''.join(f'<line x1="{C}" y1="{C}" x2="{C + 34 * math.cos(a):.0f}" y2="{C + 34 * math.sin(a):.0f}" stroke="#F6E7B0" stroke-width="3"/>'
                   f'<circle cx="{C + 34 * math.cos(a):.0f}" cy="{C + 34 * math.sin(a):.0f}" r="4" fill="#F6E7B0"/>'
                   for a in [2 * math.pi * i / 7 for i in range(7)])
    return svg(body + leaves + petals + inner + stam + f'<circle cx="{C}" cy="{C}" r="8" fill="#7A1E1E"/>', defs)


def prayer_wheel():
    defs = lin('bg', '#5B3A5E', '#2E1F33') + lin('w', '#E9B949', '#B38633', 0, 0, 1, 0)
    body = (f'<rect width="{S}" height="{S}" fill="url(#bg)"/>'
            '<rect x="186" y="40" width="12" height="320" rx="6" fill="#3B241C"/>'
            '<rect x="124" y="110" width="136" height="164" rx="18" fill="url(#w)"/>'
            '<rect x="116" y="100" width="152" height="22" rx="8" fill="#8E6A28"/><rect x="116" y="262" width="152" height="22" rx="8" fill="#8E6A28"/>'
            + ''.join(f'<rect x="{140 + i * 22}" y="150" width="12" height="84" rx="6" fill="#8E6A28" opacity=".6"/>' for i in range(5))
            + '<path d="M268 160 Q312 150 318 200" stroke="#D9A441" stroke-width="4" fill="none"/><circle cx="318" cy="206" r="10" fill="#D9A441"/>')
    return svg(body, defs)


def lotus():
    defs = lin('bg', '#1F4E5A', '#0F2E36')
    body = f'<rect width="{S}" height="{S}" fill="url(#bg)"/><circle cx="{C}" cy="170" r="110" fill="#F7C59F" opacity=".12"/>'
    for i, (a, rx, col) in enumerate([(-50, 34, '#E8A0A8'), (50, 34, '#E8A0A8'), (-25, 34, '#F2BCC2'), (25, 34, '#F2BCC2'), (0, 36, '#FADADD')]):
        body += f'<ellipse cx="{C}" cy="200" rx="{rx}" ry="84" fill="{col}" transform="rotate({a} {C} 270)"/>'
    body += '<path d="M90 284 Q192 250 294 284 Q192 320 90 284 Z" fill="#3E8E7E"/><path d="M40 330 Q192 300 344 330" stroke="#7FB8B0" stroke-width="3" fill="none" opacity=".5"/>'
    return svg(body, defs)


def temple_bell():
    defs = lin('bg', '#D8C3A5', '#BFA47E') + lin('b', '#C99A3B', '#7A5A1E', 0, 0, 1, 0)
    body = (f'<rect width="{S}" height="{S}" fill="url(#bg)"/>'
            '<rect x="70" y="70" width="244" height="16" rx="8" fill="#3B241C"/><rect x="186" y="86" width="12" height="40" fill="#3B241C"/>'
            '<path d="M192 120 C150 120 132 160 132 220 L116 270 L268 270 L252 220 C252 160 234 120 192 120 Z" fill="url(#b)"/>'
            '<rect x="108" y="266" width="168" height="16" rx="8" fill="#6A4E1A"/><circle cx="192" cy="300" r="14" fill="#6A4E1A"/>'
            '<path d="M150 180 L234 180 M146 210 L238 210" stroke="#F6E7B0" stroke-width="3" opacity=".5"/>')
    return svg(body, defs)


# ---------------------------------------------------------------- abstract

def orbs(seed, bg, cols):
    rng = random.Random(seed)
    defs = ''.join(f'<radialGradient id="g{i}"><stop offset="0" stop-color="{c}" stop-opacity="1"/><stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>'
                   for i, c in enumerate(cols))
    body = f'<rect width="{S}" height="{S}" fill="{bg}"/>'
    for i, _ in enumerate(cols):
        body += f'<circle cx="{rng.uniform(60, 324):.0f}" cy="{rng.uniform(60, 324):.0f}" r="{rng.uniform(150, 220):.0f}" fill="url(#g{i})"/>'
    return svg(body, defs)


def arcs(bg, cols):
    body = f'<rect width="{S}" height="{S}" fill="{bg}"/>'
    for i, c in enumerate(cols):
        r = 300 - i * 52
        body += f'<circle cx="{S}" cy="{S}" r="{r}" fill="{c}"/>'
    return svg(body)


def sun_rings(bg, cols):
    body = f'<rect width="{S}" height="{S}" fill="{bg}"/>'
    for i, c in enumerate(cols):
        body += f'<rect x="0" y="{240 + i * 30}" width="{S}" height="30" fill="{c}"/>'
    body += f'<circle cx="{C}" cy="200" r="96" fill="{cols[0]}"/>'
    for i in range(4):
        body += f'<rect x="80" y="{210 + i * 22}" width="224" height="{6 + i * 2}" fill="{bg}"/>'
    return svg(body)


def skyline():
    """Kathmandu at night: temple roofs and houses against the hills, windows lit."""
    rng = random.Random(21)
    defs = lin('sky', '#0F1B2D', '#3B4B6B')
    body = f'<rect width="{S}" height="{S}" fill="url(#sky)"/>'
    body += ''.join(f'<circle cx="{rng.random() * S:.0f}" cy="{rng.random() * 170:.0f}" r="{rng.random() * 1.3 + .4:.1f}" fill="#fff" opacity="{rng.random() * .5 + .3:.2f}"/>' for _ in range(40))
    body += '<circle cx="300" cy="80" r="22" fill="#F6E7B0"/>'
    body += f'<path d="{ridge(random.Random(5), 230, 60, 6)}" fill="#2A3A55"/>'
    x = -10
    while x < S:
        w = rng.randint(34, 60)
        h = rng.randint(60, 120)
        body += f'<rect x="{x}" y="{S - h}" width="{w}" height="{h}" fill="#141E2E"/>'
        for wy in range(S - h + 12, S - 10, 18):
            for wx in range(x + 6, x + w - 8, 14):
                if rng.random() < 0.45:
                    body += f'<rect x="{wx}" y="{wy}" width="6" height="8" fill="#F4C26B" opacity="{rng.uniform(.6, 1):.2f}"/>'
        x += w + 2
    # A pagoda silhouette in the middle.
    for i, w in enumerate([120, 92, 66]):
        y = 300 - i * 34
        body += f'<path d="M{192 - w / 2} {y} Q192 {y - 30} {192 + w / 2} {y} Z" fill="#0B1320"/><rect x="{192 - w * 0.3}" y="{y}" width="{w * 0.6}" height="30" fill="#0B1320"/>'
    body += '<path d="M192 172 L198 200 L186 200 Z" fill="#E9B949"/>'
    return svg(body, defs)


def tea_garden():
    defs = lin('sky', '#DDE9D5', '#F4F8EF')
    body = f'<rect width="{S}" height="{S}" fill="url(#sky)"/><circle cx="90" cy="90" r="40" fill="#FFF6DA" opacity=".8"/>'
    cols = ['#A8C69F', '#8DB386', '#6E9E68', '#55864F', '#3E6B37']
    for i, c in enumerate(cols):
        y = 150 + i * 48
        d = f'M0 {y + 30} C96 {y - 10} 288 {y + 40} 384 {y} L384 384 L0 384 Z'
        body += f'<path d="{d}" fill="{c}"/>'
        for k in range(0, 400, 22):
            yy = y + 30 + (k / 384) * (-30) + 14
            body += f'<ellipse cx="{k}" cy="{yy + 8:.0f}" rx="12" ry="6" fill="{shade(c, 0.85)}"/>'
    return svg(body, defs)


def moon_valley():
    defs = lin('sky', '#1F2A44', '#4A5A7A')
    body = (f'<rect width="{S}" height="{S}" fill="url(#sky)"/><circle cx="192" cy="150" r="64" fill="#EDE6D6"/>'
            '<circle cx="214" cy="136" r="10" fill="#D9D0BC" opacity=".6"/><circle cx="172" cy="170" r="7" fill="#D9D0BC" opacity=".6"/>'
            f'<path d="{ridge(random.Random(8), 250, 70, 5)}" fill="#3A4A68"/>'
            f'<path d="{ridge(random.Random(9), 300, 50, 7)}" fill="#26324B"/>'
            f'<path d="{ridge(random.Random(10), 350, 30, 9)}" fill="#151E30"/>')
    return svg(body, defs)


def grain(bg, a, b):
    defs = (lin('g', a, b, 0, 0, 1, 1) +
            '<filter id="n"><feTurbulence type="fractalNoise" baseFrequency="0.9" numOctaves="2" stitchTiles="stitch"/>'
            '<feColorMatrix values="0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .18 0"/></filter>')
    return svg(f'<rect width="{S}" height="{S}" fill="{bg}"/><rect width="{S}" height="{S}" fill="url(#g)"/>'
               f'<rect width="{S}" height="{S}" filter="url(#n)"/>', defs)


def dharahara():
    defs = lin('bg', '#F2C6A0', '#E7A27A')
    body = (f'<rect width="{S}" height="{S}" fill="url(#bg)"/><circle cx="192" cy="200" r="120" fill="#FCE3CC" opacity=".5"/>'
            '<path d="M168 330 L176 120 L192 60 L208 120 L216 330 Z" fill="#F6F1E9"/>'
            '<path d="M176 120 L208 120 L204 140 L180 140 Z" fill="#DCD3C4"/>'
            '<rect x="140" y="330" width="104" height="54" fill="#5A3E2B"/>'
            '<rect x="0" y="350" width="384" height="34" fill="#3B2A1E"/>')
    return svg(body, defs)


# ---------------------------------------------------------------- the set

def build():
    items = []
    # Illustrated people read as cartoons, so they are not in the app set (portrait() stays for experiments).
    hl = [
        ('everest-night', landscape(11, ('#0F1B2D', '#2B4162'), [(210, 120, 5, '#C9D6E3'), (290, 70, 7, '#3A506B'), (350, 40, 9, '#1C2B3A')], sun=(300, 90, 18, '#F6F1E9'), stars=True)),
        ('annapurna-gold', landscape(12, ('#F4A261', '#F7DDB8'), [(220, 130, 5, '#E9D8C4'), (300, 70, 6, '#9C6644'), (350, 40, 8, '#5A3E2B')], sun=(110, 110, 34, '#FFF1D6'))),
        ('blue-hills', landscape(13, ('#DCE7F0', '#F4F7FA'), [(200, 60, 6, '#9DB4C8'), (250, 60, 7, '#7393B0'), (300, 50, 8, '#4F6F8F'), (350, 40, 9, '#2F4A66')], snow=False)),
        ('green-terraces', landscape(14, ('#E3EFD9', '#F6F9F1'), [(190, 50, 5, '#9BBF8A'), (240, 50, 6, '#7BA56A'), (290, 50, 7, '#5C8A4E'), (340, 40, 8, '#3E6B37')], sun=(290, 90, 26, '#F6E7B0'), snow=False)),
        ('mustang', landscape(15, ('#F2D7B6', '#F8EBDA'), [(200, 90, 5, '#D9A46C'), (270, 70, 6, '#B97A4B'), (330, 40, 8, '#8C5A36')], sun=(280, 100, 28, '#FFF6E6'), snow=False)),
        ('rara-lake', landscape(16, ('#A8D0E6', '#E8F4FA'), [(200, 90, 5, '#DCE9F2'), (260, 50, 7, '#3F6E5A')],
                                extra='<rect y="280" width="384" height="104" fill="#3D7CA8"/><path d="M40 310 L344 310 M80 340 L300 340" stroke="#BFE0F2" stroke-width="3" opacity=".6"/>')),
        ('dusk-range', landscape(17, ('#5B3A5E', '#E8A0A8'), [(220, 120, 5, '#F2D0D8'), (300, 60, 7, '#7A4A6E'), (350, 40, 9, '#3E2440')], sun=(192, 250, 40, '#F7C59F'))),
        ('glacier', landscape(18, ('#CFE3EE', '#F2F8FB'), [(190, 140, 4, '#B9D3E2'), (320, 60, 6, '#6D97B3')])),
        ('fishtail', fishtail()),
        ('prayer-flags', flags_scene()),
        ('kathmandu-night', skyline()),
        ('ilam-tea', tea_garden()),
        ('moon-valley', moon_valley()),
        ('langtang', landscape(19, ('#BFD7EA', '#EAF3F9'), [(200, 110, 4, '#F2F6FA'), (270, 60, 6, '#7F9DB5'), (330, 40, 8, '#40607A')])),
    ]
    items += [('himalaya', k, v) for k, v in hl]
    her = [
        ('pagoda', pagoda()), ('stupa', stupa()), ('dhaka', dhaka()), ('rhododendron', rhododendron()),
        ('prayer-wheel', prayer_wheel()), ('lotus', lotus()), ('temple-bell', temple_bell()),
        ('mandala-saffron', mandala('#F3E3C3', '#C8643B', '#8E3B2E')),
        ('mandala-indigo', mandala('#1B2A4A', '#9CB8C9', '#E9B949')),
        ('dharahara', dharahara()),
        ('mandala-forest', mandala('#14281D', '#9BBF8A', '#E9B949')),
    ]
    items += [('heritage', k, v) for k, v in her]
    ab = [
        ('aurora', orbs(1, '#0F1B2D', ['#2A9D8F', '#5B3A5E', '#3D7CA8'])),
        ('sunrise', orbs(2, '#F6F1E9', ['#F4A261', '#E76F51', '#E9C46A'])),
        ('forest', orbs(3, '#14281D', ['#3E8E5C', '#9BBF8A', '#1F4E5A'])),
        ('rose', orbs(4, '#F3E3DC', ['#E8A0A8', '#CDB4DB', '#F7C59F'])),
        ('arcs-earth', arcs('#EADFCF', ['#C8643B', '#E9B949', '#2F6F6B', '#1B2533', '#F6F1E9'])),
        ('arcs-sea', arcs('#DCE7F0', ['#7393B0', '#3D7CA8', '#1F4E5A', '#0F1B2D', '#9CB8C9'])),
        ('retro-sun', sun_rings('#1B2533', ['#E76F51', '#F4A261', '#E9C46A', '#2A9D8F', '#264653'])),
        ('dawn-sun', sun_rings('#F6F1E9', ['#C8643B', '#D9A441', '#9CB8C9', '#5E7D8C', '#2F4858'])),
        ('grain-ember', grain('#1B2533', '#C8643B', '#5B3A5E')),
        ('grain-ocean', grain('#0F1B2D', '#2A9D8F', '#3D7CA8')),
        ('grain-sand', grain('#EADFCF', '#E9C46A', '#C8643B')),
        ('grain-mint', grain('#DCEFE7', '#8BEAC4', '#2F6F6B')),
    ]
    items += [('abstract', k, v) for k, v in ab]
    return items


def main():
    os.makedirs(SVG_DIR, exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    index = []
    for group, key, doc in build():
        name = f'studio-{key}'
        path = os.path.join(SVG_DIR, f'{name}.svg')
        with open(path, 'w') as f:
            f.write(doc)
        subprocess.run(['rsvg-convert', '-w', str(S), '-h', str(S), path, '-o', os.path.join(OUT, f'{name}.png')], check=True)
        index.append(f'{group}/{name}')
    with open(os.path.join(OUT, 'index.txt'), 'w') as f:
        f.write('\n'.join(index) + '\n')
    print(f'{len(index)} avatars')


if __name__ == '__main__':
    main()
