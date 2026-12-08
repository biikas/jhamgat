import json, os, glob, sys
from PIL import Image
SP = '/private/tmp/claude-501/s/802226170436/scratchpad'
OUT = '/Users/mbank/Desktop/group-expenses/mobile/assets/bhanchha'
os.makedirs(OUT, exist_ok=True)
art = {}
# kitchen
k = json.load(open(f'{SP}/k/kitchen.json'))
Image.open(f'{SP}/k/base.png').convert('RGB').save(f'{OUT}/kitchen.webp', quality=86, method=6)
layers = []
for r, f in sorted(k['layers'].items(), key=lambda kv: int(kv[0])):
    im = Image.open(f'{SP}/k/{f}'); bb = im.getchannel('A').point(lambda a: 255 if a > 6 else 0).getbbox()
    if not bb: continue
    im.crop(bb).save(f'{OUT}/row{r}.webp', quality=90, method=6)
    layers.append({'row': int(r), 'file': f'row{r}.webp', 'x': bb[0], 'y': bb[1]})
art['kitchen'] = {'w': k['w'], 'h': k['h'], 'o': k['o'], 'ex': k['ex'], 'ey': k['ey'], 'ez': k['ez1'], 'map': k['map'], 'layers': layers}
# items atlas
meta = json.load(open(f'{SP}/items/items.json'))
crops = {}
for n, (ax, ay) in meta.items():
    im = Image.open(f'{SP}/items/{n}.png'); bb = im.getchannel('A').point(lambda a: 255 if a > 4 else 0).getbbox()
    bb = (max(0, bb[0] - 2), max(0, bb[1] - 2), min(im.width, bb[2] + 2), min(im.height, bb[3] + 2))
    crops[n] = (im.crop(bb), ax - bb[0], ay - bb[1])
W = 1024; x = y = rowh = 0; place = {}
for n, (im, ax, ay) in sorted(crops.items(), key=lambda kv: -kv[1][0].height):
    if x + im.width > W: x = 0; y += rowh + 2; rowh = 0
    place[n] = (x, y, im.width, im.height, round(ax, 1), round(ay, 1)); x += im.width + 2; rowh = max(rowh, im.height)
atlas = Image.new('RGBA', (W, y + rowh))
for n, (px, py, w, h, ax, ay) in place.items(): atlas.paste(crops[n][0], (px, py))
atlas.save(f'{OUT}/items.webp', quality=92, method=6)
art['items'] = place
# cooks
art['cooks'] = {}
for d in sorted(glob.glob(f'{SP}/cooks/*/')):
    name = os.path.basename(d.rstrip('/')); m = json.load(open(f'{d}/meta.json'))
    frames = {}
    for an, n in m['plan']:
        for kk in range(8):
            for i in range(n): frames[(an, kk, i)] = Image.open(f'{d}/{an}_{kk}_{i}.png')
    bb = None
    for im in frames.values():
        b = im.getchannel('A').point(lambda a: 255 if a > 4 else 0).getbbox()
        bb = b if bb is None else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
    fw, fh = bb[2] - bb[0], bb[3] - bb[1]
    for an, n in m['plan']:
        sheet = Image.new('RGBA', (fw * n, fh * 8))
        for kk in range(8):
            for i in range(n): sheet.paste(frames[(an, kk, i)].crop(bb), (i * fw, kk * fh))
        sheet.save(f'{OUT}/{name}_{an}.webp', quality=90, method=6)
    art['cooks'][name] = {'w': fw, 'h': fh, 'ax': round(m['anchor'][0] - bb[0], 1), 'ay': round(m['anchor'][1] - bb[1], 1), 'anims': {an: n for an, n in m['plan']}}
json.dump(art, open(f'{OUT}/art.json', 'w'))
tot = sum(os.path.getsize(f) for f in glob.glob(f'{OUT}/*.webp'))
print('packed', len(glob.glob(f'{OUT}/*.webp')), 'webp,', round(tot / 1e6, 2), 'MB'); print({k: v for k, v in art['cooks'].items()})
