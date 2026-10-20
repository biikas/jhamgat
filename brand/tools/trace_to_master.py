"""One-off: convert potrace output (relative commands + flip transform) into the clean master symbol SVG.

The master uses absolute M/L/C/Z commands in a 1000-unit-high box, so it's directly editable in
Figma/Illustrator and its path data can be reused verbatim in Android VectorDrawables.
"""
import re, sys

def parse(d):
    toks = re.findall(r'[MmLlCcZz]|-?\d+(?:\.\d+)?', d)
    out, i, cmd = [], 0, None
    cx = cy = sx = sy = 0.0
    while i < len(toks):
        t = toks[i]
        if t in 'MmLlCcZz':
            cmd = t; i += 1
            if cmd in 'Zz':
                out.append(('Z',)); cx, cy = sx, sy
            continue
        n = {'M': 2, 'm': 2, 'L': 2, 'l': 2, 'C': 6, 'c': 6}[cmd]
        v = [float(x) for x in toks[i:i + n]]; i += n
        rel = cmd.islower()
        if cmd in 'Mm':
            x, y = (cx + v[0], cy + v[1]) if rel else (v[0], v[1])
            out.append(('M', x, y)); cx, cy, sx, sy = x, y, x, y
            cmd = 'l' if rel else 'L'   # implicit lineto after moveto
        elif cmd in 'Ll':
            x, y = (cx + v[0], cy + v[1]) if rel else (v[0], v[1])
            out.append(('L', x, y)); cx, cy = x, y
        else:
            pts = [(cx + v[k], cy + v[k + 1]) if rel else (v[k], v[k + 1]) for k in (0, 2, 4)]
            out.append(('C', *pts[0], *pts[1], *pts[2])); cx, cy = pts[2]
    return out

def load(svg):
    s = open(svg).read()
    m = re.search(r'translate\(([-\d.]+),([-\d.]+)\) scale\(([-\d.]+),([-\d.]+)\)', s)
    tx, ty, kx, ky = map(float, m.groups())
    d = ' '.join(x.replace('\n', ' ') for x in re.findall(r'<path d="([^"]+)"', s, re.S))
    segs = parse(d)
    f = lambda x, y: (tx + kx * x, ty + ky * y)
    res = []
    for s_ in segs:
        if s_[0] == 'Z': res.append(s_); continue
        pts = [f(s_[k], s_[k + 1]) for k in range(1, len(s_), 2)]
        res.append((s_[0], *[c for p in pts for c in p]))
    return res

cream, mint = load(sys.argv[1]), load(sys.argv[2])
allpts = [(s[k], s[k + 1]) for seg in (cream, mint) for s in seg if s[0] != 'Z' for k in range(1, len(s), 2)]
x0 = min(p[0] for p in allpts); x1 = max(p[0] for p in allpts)
y0 = min(p[1] for p in allpts); y1 = max(p[1] for p in allpts)
H = 1000.0; k = H / (y1 - y0); W = round((x1 - x0) * k, 2)

def fmt(segs):
    out = []
    for s in segs:
        if s[0] == 'Z': out.append('Z'); continue
        nums = []
        for j in range(1, len(s), 2):
            nums += ['%.2f' % ((s[j] - x0) * k), '%.2f' % ((s[j + 1] - y0) * k)]
        out.append(s[0] + ' '.join(nums))
    return ' '.join(out)

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H:.0f}" width="{W}" height="{H:.0f}">
  <title>Jhamgat symbol (master)</title>
  <!-- Two people forming a J. Cream: people + J; mint: heads. Use on deep teal #08685D. -->
  <path id="people-j" fill="#FCF7EF" fill-rule="nonzero" d="{fmt(cream)}"/>
  <path id="heads" fill="#8BEAC4" d="{fmt(mint)}"/>
</svg>
'''
open(sys.argv[3], 'w').write(svg)
print(f'master symbol: {W} x {H:.0f} units, {len(cream)} + {len(mint)} segments')
