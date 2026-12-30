"""Turn Blender renders into app assets: soft oval ground shadow that fades inside the frame, 384 px webp.
python3 art/buddy/finish.py <renders dir> <out dir>"""
import sys, glob, os
import numpy as np
from PIL import Image

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
for f in sorted(glob.glob(os.path.join(src, '*.png'))):
    a = np.array(Image.open(f).convert('RGBA')).astype(np.float32) / 255
    h, w = a.shape[:2]
    rgb, al = a[..., :3], a[..., 3]
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    body = (al > 0.97) & (lum > 0.22)
    ys, xs = np.nonzero(body)
    x0, x1, yb = xs.min(), xs.max(), ys.max()
    cx, half = (x0 + x1) / 2, (x1 - x0) / 2
    # an oval pool under the feet: wide as the body, flat, fully inside the frame
    rx = min(half * 1.08, w / 2 - 6)
    ry = min(h * 0.07, (h - 4 - yb) + h * 0.03)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - (yb - ry * 0.25)) / ry) ** 2)
    fall = np.clip((1.15 - d) / 0.55, 0, 1)
    fall = fall * fall * (3 - 2 * fall)
    shadow = (~body) & (lum < 0.22)
    al = np.where(shadow, al * fall * 0.85, al)
    a[..., 3] = al
    im = Image.fromarray((a * 255).round().astype(np.uint8)).resize((384, 384), Image.LANCZOS)
    im.save(os.path.join(out, os.path.basename(f)[:-4] + '.webp'), 'WEBP', quality=86, method=6)
print('done', len(glob.glob(os.path.join(out, '*.webp'))))
