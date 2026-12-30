import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, rig, chars
importlib.reload(rig); importlib.reload(chars)
import bpy

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
out = argv[0]
names, moods, size, samples = [], chars.MOODS, 512, 96
i = 1
while i < len(argv):
    a = argv[i]
    if a == '--moods': moods = argv[i + 1].split(','); i += 2
    elif a == '--size': size = int(argv[i + 1]); i += 2
    elif a == '--samples': samples = int(argv[i + 1]); i += 2
    else: names.append(a); i += 1
names = names or list(chars.CAST)
os.makedirs(out, exist_ok=True)
for n in names:
    for m in moods:
        s = rig.reset(size, samples)
        body, P, col = chars.CAST[n]()
        bpy.context.view_layer.update()
        rig.face(body, m, P, col)
        rig.frame()
        s.render.filepath = os.path.join(out, f'{n}_{m}.png')
        bpy.ops.render.render(write_still=True)
        print('rendered', n, m)
