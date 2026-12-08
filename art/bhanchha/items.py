import bpy, sys, math, os, json
sys.path.insert(0, sys.argv[sys.argv.index('--')+1])
from common import *
from foods import *
from foods import _M
from bpy_extras.object_utils import world_to_camera_view
OUT = sys.argv[-1]; os.makedirs(OUT, exist_ok=True)
F = lambda n: f'{FOOD}/{n}.glb'
WPX = 128

def scene_for(builder):
    _M.clear(); s = reset(); s.cycles.samples = 64
    s.render.film_transparent = True
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, 0)); sc = bpy.context.object; sc.is_shadow_catcher = True
    builder()
    cam = camera(s, (0, 0, 0.35), WPX, WPX, WPX / PPU)
    bpy.context.view_layer.update()
    v = world_to_camera_view(s, cam, Vector((0, 0, 0)))
    return s, (v.x * WPX, (1 - v.y) * WPX)

def plate(scale=1.0): return imp(f'{REST}/plate.gltf', (0, 0, 0), 0, scale)

ITEMS = {
  'dough':    lambda: dough((0, 0, 0), 0.34),
  'wrapper':  lambda: wrappers((0, 0, 0), 0.36, 6),
  'veg':      lambda: imp(F('cabbage'), (0, 0, 0), 20, 2.4),
  'filling':  lambda: (imp(f'{REST}/bowl.gltf', (0, 0, 0), 0, 0.95), chopped((0, 0, 0.12), 0.3, 70)),
  'rawMomo':  lambda: (imp(f'{REST}/cuttingboard.gltf', (0, 0, 0), 0, 0.66), [momo((x, y, 0.09), 0.2, 'raw', a) for x, y, a in [(-0.22, 0.08, 0.3), (0.22, 0.1, 1.2), (0.0, -0.15, 2.0)]]),
  'momo':     lambda: momo_tray((0, 0, 0), 'steamed'),
  'burnt':    lambda: momo_tray((0, 0, 0), 'burnt'),
  'milk':     lambda: imp(F('carton'), (0, 0, 0), -20, 1.9),
  'tea':      lambda: (imp(f'{REST}/bowl.gltf', (0, 0, 0), 0, 0.95), leaves((0, 0, 0.1), 0.3, 60)),
  'plate':    lambda: plate(1.0),
  'plateFull':lambda: (plate(1.0), [momo((math.cos(a) * 0.23, math.sin(a) * 0.23 - 0.02, 0.06), 0.15, 'steamed', a * 2) for a in [i * math.tau / 5 + 0.4 for i in range(5)]], achar((0.0, 0.0, 0.06))),
  'cup':      lambda: imp(F('cup'), (0, 0, 0), 30, 3.0),
  'cupFull':  lambda: (imp(F('cup'), (0, 0, 0), 30, 3.0), liquid((0, 0, 0), 0.26, '#C48A55', 0.39)),
  'pot':      lambda: imp(f'{REST}/pot_A.gltf', (0, 0, 0), 0, 1.0),
  'potMilk':  lambda: (imp(f'{REST}/pot_A.gltf', (0, 0, 0), 0, 1.0), liquid((0, 0, 0), 0.4, '#F5F1E6', 0.38)),
  'potChiya': lambda: (imp(f'{REST}/pot_A.gltf', (0, 0, 0), 0, 1.0), liquid((0, 0, 0), 0.4, '#B97E4B', 0.38)),
}
only = os.environ.get('ONLY')
meta = {}
for name, b in ITEMS.items():
    if only and name not in only.split(','): continue
    s, anchor = scene_for(b)
    s.render.filepath = f'{OUT}/{name}.png'
    bpy.ops.render.render(write_still=True)
    meta[name] = anchor
json.dump(meta, open(f'{OUT}/items.json', 'w'))
print('META', meta)
