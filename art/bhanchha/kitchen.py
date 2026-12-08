import bpy, sys, math, json, os, random
sys.path.insert(0, sys.argv[sys.argv.index('--')+1])
from common import *
from foods import *
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
OUT = sys.argv[-1]; os.makedirs(OUT, exist_ok=True)
MAP = [
  '#DV#BB#OO#SS#',
  '#...........#',
  'P...........W',
  '#...#####...#',
  'C...#####...#',
  '#...........X',
  '#...........#',
  '#M#T##B##S###',
]
COLS, ROWS = len(MAP[0]), len(MAP)
random.seed(7)
s = reset()
s.cycles.samples = 16 if os.environ.get('FAST') else 160
W_PX, H_PX = 2560, 1152
def G(x, y, z=0.0): return Vector((x * 2.0, -y * 2.0, z))   # game tile coords -> blender

rows = {}   # object -> row
def tag(objs, r):
    for o in objs: rows[o.name] = r
    return objs

steel = mat('steel', srgb('#B8BEC4'), rough=0.3); steel.node_tree.nodes['Principled BSDF'].inputs['Metallic'].default_value = 0.8
dark = mat('rubber', srgb('#2B2F33'), rough=0.9)
def cube(loc, size, m, bevel=0.03):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o = bpy.context.object
    o.scale = size; bpy.ops.object.transform_apply(scale=True)
    if bevel: b = o.modifiers.new('b', 'BEVEL'); b.width = bevel; b.segments = 3
    o.data.materials.append(m); return o

def counter_rot(x, y):
    if y == 0: return 0
    if y == ROWS - 1: return 180
    if x == 0: return 90
    if x == COLS - 1: return -90
    return 180 if y == 3 else 0

# ---------------------------------------------------------------- floor + ground
fl = bpy.data.materials.new('floor'); fl.use_nodes = True
nt = fl.node_tree; bsdf = nt.nodes['Principled BSDF']; bsdf.inputs['Roughness'].default_value = 0.55
ch = nt.nodes.new('ShaderNodeTexChecker'); ch.inputs['Scale'].default_value = 1.0
ch.inputs['Color1'].default_value = (*srgb('#EFDDBF'), 1); ch.inputs['Color2'].default_value = (*srgb('#D8B98E'), 1)
tc = nt.nodes.new('ShaderNodeNewGeometry'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (0.5, 0.5, 0.5); mp.inputs['Location'].default_value = (0.001, 0.001, 0)
nt.links.new(tc.outputs['Position'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], ch.inputs['Vector']); nt.links.new(ch.outputs['Color'], bsdf.inputs['Base Color'])
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 0, 0)); fo = bpy.context.object
fo.scale = (COLS * 2, ROWS * 2, 1); fo.location = (COLS, -ROWS, 0.0); bpy.ops.object.transform_apply(scale=True)
fo.data.materials.append(fl)
cube((COLS, -ROWS, -0.26), (COLS * 2 + 0.3, ROWS * 2 + 0.3, 0.5), mat('slab', srgb('#7A4B2E'), rough=0.8), 0.05)
ground = mat('ground', srgb('#5A4636'), rough=0.95)
bpy.ops.mesh.primitive_plane_add(size=200, location=(13, -8, -0.5)); bpy.context.object.data.materials.append(ground)
# stone paving outside: scattered flat slabs for texture
stone = [mat(f'stone{i}', srgb(c), rough=0.95) for i, c in enumerate(['#6B5644', '#625040', '#715B48'])]
for gx in range(-8, 21):
    for gy in range(-3, 11):
        if 0 <= gx < COLS and 0 <= gy < ROWS: continue
        cube((gx * 2 + 1 + random.uniform(-.08, .08), -(gy * 2 + 1) + random.uniform(-.08, .08), -0.47), (1.86, 1.86, 0.06), random.choice(stone), 0.06)

# ---------------------------------------------------------------- back wall
for i in range(7):
    piece = ['wall', 'wall', 'wall_window_open', 'wall', 'wall', 'wall_window_open', 'wall'][i]
    imp(f'{REST}/{piece}.gltf', G(0, 0) + Vector((i * 4 + 1, 0.45, 0)))
# cabinets above the left part, hood above the stoves
for x in (1.5, 4.5, 5.5):
    imp(f'{REST}/kitchencabinet.gltf', G(x, 0.5) + Vector((0, 1.0, 0)))
for x in (7.5, 8.5):
    imp(f'{REST}/extractorhood.gltf', G(x, 0.5) + Vector((0, 0.6, 0)))

# ---------------------------------------------------------------- stations
F = lambda n: f'{FOOD}/{n}.glb'
for y, row in enumerate(MAP):
    for x, t in enumerate(row):
        if t == '.': continue
        rot = counter_rot(x, y)
        top = G(x + 0.5, y + 0.5, 1.0)
        objs = []
        if t == 'D':
            objs += imp(f'{REST}/crate.gltf', G(x + 0.5, y + 0.5), rot)
            for dx, dy in [(-0.45, 0.4), (0.0, 0.45), (0.45, 0.38), (-0.45, -0.05), (0.02, 0.0), (0.46, -0.04), (-0.42, -0.45), (0.03, -0.45), (0.45, -0.46)]:
                objs.append(dough(top + Vector((dx, dy, -0.32)), 0.25))
        elif t == 'V': objs += imp(f'{REST}/crate_lettuce.gltf', G(x + 0.5, y + 0.5), rot)
        elif t == 'X':
            bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.62, depth=1.25, location=G(x + 0.5, y + 0.5, 0.625))
            b = bpy.context.object; b.data.materials.append(steel); objs.append(b)
            bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=0.68, depth=0.1, location=G(x + 0.5, y + 0.5, 1.28))
            l = bpy.context.object; l.data.materials.append(dark); objs.append(l)
            objs.append(cube(G(x + 0.5, y + 0.5, 1.38), (0.5, 0.12, 0.08), dark))
        else:
            name = 'kitchencounter_straight_B' if y != 3 and y != 4 else 'kitchencounter_straight_A'
            objs += imp(f'{REST}/{name}.gltf', G(x + 0.5, y + 0.5), rot)
            if t == 'M':
                for i, (dx, dy) in enumerate([(-0.4, 0.2), (0.05, 0.35), (0.42, 0.05)]):
                    objs += imp(F('carton'), top + Vector((dx, dy, 0)), random.uniform(-20, 20), 1.7)
            elif t == 'T':
                objs += imp(f'{REST}/bowl.gltf', top + Vector((0, 0.05, 0)), 0, 1.6)
                objs += leaves(top + Vector((0, 0.05, 0.16)), 0.5, 110)
                objs += imp(f'{REST}/jar_C_medium.gltf', top + Vector((0.62, 0.6, 0)), 0, 0.8)
            elif t == 'P':
                for i in range(4): objs += imp(f'{REST}/plate.gltf', top + Vector((0, 0, i * 0.09)), 0, 1.0)
            elif t == 'C':
                for dx, dy in [(-0.38, 0.25), (0.25, 0.3), (-0.05, -0.25), (0.42, -0.25)]:
                    objs += imp(F('cup'), top + Vector((dx, dy, 0)), random.uniform(0, 360), 3.0)
            elif t == 'B':
                objs += imp(f'{REST}/cuttingboard.gltf', top, 90 if x in (0, COLS - 1) else 0, 1.0)
                objs += imp(f'{REST}/knife.gltf', top + Vector((0.55, -0.15, 0.15)), 60, 1.0)
            elif t in 'OS':
                objs += imp(f'{REST}/stove_single_countertop.gltf', G(x + 0.5, y + 0.5), 0)
                if t == 'S':
                    objs += imp(F('steamer'), top + Vector((0, 0, 0.22)), 0, 2.3)
            elif t == 'W':
                objs.append(cube(top + Vector((0, 0, 0.03)), (1.6, 1.6, 0.06), steel, 0.02))
                objs += imp(f'{REST}/menu.gltf', top + Vector((0.55, 0.55, 0.06)), -90, 1.0)
        tag(objs, y)

# ---------------------------------------------------------------- outside: customers on the right, deliveries on the left
for i, (gx, gy) in enumerate([(15.2, 1.6), (15.4, 4.6), (17.6, 3.0)]):
    imp(f'{REST}/table_round_A.gltf', G(gx, gy, -0.5))
    for dx, dy in [(-0.35, 0.1), (0.3, -0.2)]:
        imp(F('cup-tea'), G(gx + dx * 0.5, gy + dy * 0.5, 1.0) , random.uniform(0, 360), 2.2)
    imp(f'{REST}/plate.gltf', G(gx + 0.12, gy + 0.22, 1.0))
    for a in range(4): momo(G(gx + 0.12, gy + 0.22, 1.06) + Vector((math.cos(a * 1.57) * 0.22, math.sin(a * 1.57) * 0.22, 0)), 0.14, 'steamed', a)
    for a in range(3):
        ang = a * 120 + 30
        imp(f'{REST}/chair_stool.gltf', G(gx + math.cos(math.radians(ang)) * 0.75, gy + math.sin(math.radians(ang)) * 0.75, -0.5))
for (gx, gy, n, r) in [(-1.4, 1.0, 'crate_potatoes', 10), (-1.6, 2.3, 'crate_onions', -8), (-2.8, 1.5, 'crate', 30), (-1.5, 5.8, 'crate_tomatoes', 5), (-2.6, 6.4, 'crate_carrots', -15), (-2.7, 3.6, 'crate_lid', 20)]:
    imp(f'{REST}/{n}.gltf', G(gx, gy, -0.5), r)
imp(F('barrel'), G(-1.3, 3.9, -0.5), 0, 2.8)
imp(F('barrel'), G(14.0, 6.6, -0.5), 0, 2.8)

# ---------------------------------------------------------------- prayer flags across the top
cols = [srgb(c) for c in ['#2D6FD6', '#F4F1E8', '#D7342C', '#2E9E52', '#F2C230']]
fm = [mat(f'flag{i}', c, rough=0.85) for i, c in enumerate(cols)]
for k in range(2):
    x0, x1 = -1.0 + k * 14, 13.0 + k * 14
    n = 16
    for i in range(n):
        u = (i + 0.5) / n
        X = x0 + (x1 - x0) * u
        Z = 4.6 - math.sin(u * math.pi) * 0.9
        bpy.ops.mesh.primitive_plane_add(size=1, location=(X, -0.25, Z - 0.42))
        f = bpy.context.object; f.scale = (0.75, 0.85, 1); f.rotation_euler = (math.radians(90), 0, math.radians(random.uniform(-6, 6)))
        f.data.materials.append(fm[i % 5])
    # the string
    bpy.ops.curve.primitive_bezier_curve_add(location=(0, 0, 0))
    c = bpy.context.object; sp = c.data.splines[0]
    sp.bezier_points[0].co = (x0, -0.25, 4.6); sp.bezier_points[0].handle_left = (x0 - 1, 0.02, 4.6); sp.bezier_points[0].handle_right = (x0 + 3, 0.02, 3.4)
    sp.bezier_points[1].co = (x1, -0.25, 4.6); sp.bezier_points[1].handle_left = (x1 - 3, 0.02, 3.4); sp.bezier_points[1].handle_right = (x1 + 1, 0.02, 4.6)
    c.data.bevel_depth = 0.015; c.data.materials.append(dark)

# ---------------------------------------------------------------- warm lamp light inside
for x in (3, 10):
    L = bpy.data.lights.new('lamp', 'POINT'); L.energy = 900; L.color = (1, 0.82, 0.6); L.shadow_soft_size = 2
    lo = bpy.data.objects.new('lamp', L); s.collection.objects.link(lo); lo.location = G(x, 3.5, 7)

# ---------------------------------------------------------------- camera + projection
cam = camera(s, G(6.5, 3.55, 1.0), W_PX, H_PX, W_PX / PPU)
bpy.context.view_layer.update()
def px(p):
    v = world_to_camera_view(s, cam, p); return (v.x * W_PX, (1 - v.y) * H_PX)
o = px(G(0, 0, 0)); ex = px(G(1, 0, 0)); ey = px(G(0, 1, 0)); ez = px(G(0, 0, 1.0))
proj = {'w': W_PX, 'h': H_PX, 'o': o, 'ex': [ex[0]-o[0], ex[1]-o[1]], 'ey': [ey[0]-o[0], ey[1]-o[1]], 'ez1': [ez[0]-o[0], ez[1]-o[1]], 'map': MAP}
s.render.filepath = f'{OUT}/base.png'
bpy.ops.render.render(write_still=True)

if os.environ.get('FAST'):
    json.dump(proj, open(f'{OUT}/kitchen.json', 'w'), indent=1); print('PROJ', proj); sys.exit(0)
# ---------------------------------------------------------------- per-row occluder layers
s.cycles.samples = 96
layers = {}
for r in range(ROWS):
    names = {n for n, rr in rows.items() if rr == r}
    if not names: continue
    for ob in bpy.data.objects:
        if ob.type in ('MESH', 'CURVE'): ob.is_holdout = ob.name not in names
    s.render.filepath = f'{OUT}/row{r}.png'
    bpy.ops.render.render(write_still=True)
    layers[r] = f'row{r}.png'
proj['layers'] = layers
json.dump(proj, open(f'{OUT}/kitchen.json', 'w'), indent=1)
print('PROJ', proj)
