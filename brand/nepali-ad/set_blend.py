"""Momo-restaurant set for the Nepali ad (vertical 1080x1920).

Run: blender -b -P brand/nepali-ad/set_blend.py -- <out_dir>
Writes bg.png (wall, bokeh lights, prayer flags; no table) and fg.png (table, plates of momo, glasses;
transparent elsewhere). The Buddies are composited between the two layers.
"""
import bpy, bmesh, math, sys, os, random
from mathutils import Vector
sys.path.insert(0, '/Users/mbank/Desktop/group-expenses/art/buddy')
import rig
from rig import mat, sphere_obj, ellipsoid, link, look, area

OUT = sys.argv[sys.argv.index('--') + 1]
os.makedirs(OUT, exist_ok=True)
rnd = random.Random(7)


def scene():
    SAMPLES = int(sys.argv[sys.argv.index('--') + 2]) if len(sys.argv) > sys.argv.index('--') + 2 else 160
    s = rig.reset(size=1080, samples=SAMPLES)
    s.render.resolution_x, s.render.resolution_y = 1080, 1920
    for o in list(bpy.data.objects):
        if o.type == 'LIGHT' or o.name == 'ground': bpy.data.objects.remove(o)
    w = s.world.node_tree.nodes['Background']; w.inputs[0].default_value = (0.08, 0.05, 0.035, 1); w.inputs[1].default_value = 0.6
    cam = s.camera; cam.data.lens = 30
    cam.location = (0, -10.0, 3.4); look(cam, (0, 0, 1.0))
    cam.data.dof.use_dof = True; cam.data.dof.focus_distance = 10.4; cam.data.dof.aperture_fstop = 1.4
    # warm key from above-left like a pendant lamp, soft fill, rim from the back
    area('key', (-2.0, -3.0, 5.5), 900, 3.0, (1.0, 0.82, 0.6))
    area('fill', (3.5, -5.0, 2.0), 260, 5.0, (1.0, 0.9, 0.8))
    area('rim', (0.0, 4.0, 4.0), 700, 4.0, (1.0, 0.7, 0.45))
    return s


def plane(name, size, loc, rot, m):
    bpy.ops.mesh.primitive_plane_add(size=1, location=loc, rotation=rot)
    o = bpy.context.object; o.name = name; o.scale = (size[0], size[1], 1); o.data.materials.append(m); return o


def wood():
    m = bpy.data.materials.new('wood'); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (0.6, 6.0, 1.0)
    wv = nt.nodes.new('ShaderNodeTexWave'); wv.wave_type = 'BANDS'; wv.inputs['Scale'].default_value = 3.2
    wv.inputs['Distortion'].default_value = 7.0; wv.inputs['Detail'].default_value = 4
    cr = nt.nodes.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].color = (0.16, 0.075, 0.035, 1); cr.color_ramp.elements[1].color = (0.36, 0.18, 0.08, 1)
    nt.links.new(tc.outputs['Object'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], wv.inputs['Vector'])
    nt.links.new(wv.outputs['Fac'], cr.inputs['Fac']); nt.links.new(cr.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = 0.32; b.inputs['Coat Weight'].default_value = 0.5; b.inputs['Coat Roughness'].default_value = 0.12
    return m


def background():
    wall = mat('wall', (0.26, 0.11, 0.05), rough=0.85, bump=0.15)
    plane('wall', (40, 20), (0, 9.0, 4), (math.pi / 2, 0, 0), wall)
    # bokeh: warm emissive bulbs far behind (they blur into discs)
    for i in range(34):
        x = rnd.uniform(-8.5, 8.5); z = rnd.uniform(2.0, 12.0); y = rnd.uniform(5.5, 8.5)
        c = rnd.choice([(1.0, 0.72, 0.38), (1.0, 0.6, 0.3), (1.0, 0.85, 0.55), (0.95, 0.45, 0.25)])
        e = mat(f'bulb{i}', c, emit=(c, rnd.uniform(2.2, 4.5)))
        ellipsoid(f'bulb{i}', (x, y, z), (0.22, 0.22, 0.22), e, subsurf=1)
    # prayer flags (lungta) on a sagging string, blurred behind the friends
    cols = [(0.1, 0.3, 0.85), (0.95, 0.95, 0.92), (0.85, 0.1, 0.1), (0.1, 0.6, 0.25), (0.95, 0.75, 0.1)]
    n = 22
    for i in range(n):
        t = i / (n - 1); x = -6.0 + 12 * t; z = 6.2 - 1.0 * math.sin(math.pi * t)
        m = mat(f'flag{i}', cols[i % 5], rough=0.8, sss=0.2)
        f = plane(f'flag{i}', (0.42, 0.5), (x, 6.2, z - 0.32), (math.pi / 2, 0, rnd.uniform(-0.08, 0.08)), m)
        f.rotation_euler.x += rnd.uniform(-0.15, 0.15)


def momo_piece(name, loc, s, m):
    def fn(x, y, z):
        z *= 0.78
        if z < -0.35: z = -0.35 + (z + 0.35) * 0.2
        t = max(0.0, min(1.0, (z - 0.1) / 0.7)); t = t * t * (3 - 2 * t)
        ang = math.atan2(y, x) + t * 1.0; r = math.hypot(x, y)
        pleat = (abs(math.sin(ang * 6)) - 0.5) * 2
        r *= (1 - 0.8 * t ** 1.2) * (1 + 0.18 * t ** 0.7 * pleat)
        z += 0.14 * t ** 2
        return (r * math.cos(ang), r * math.sin(ang), z)
    o = sphere_obj(name, fn, segs=48, rings=32, m=m, subsurf=1, loc=loc)
    o.scale = (s, s, s); o.rotation_euler.z = rnd.uniform(0, 6.28); return o


def table():
    top_h = 0.0
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -3.0, top_h - 0.09))
    t = bpy.context.object; t.name = 'table'; t.scale = (16, 8.0, 0.18)
    bv = t.modifiers.new('bev', 'BEVEL'); bv.width = 0.04; bv.segments = 4
    t.data.materials.append(wood())
    brass = mat('brass', (0.83, 0.6, 0.28), rough=0.26, metal=1.0)
    dough = mat('dough', (0.98, 0.9, 0.74), rough=0.45, sss=0.45, bump=0.06)
    achar = mat('achar', (0.85, 0.28, 0.06), rough=0.35, sss=0.3)
    glass = bpy.data.materials.new('glass'); glass.use_nodes = True
    gb = glass.node_tree.nodes['Principled BSDF']; gb.inputs['Transmission Weight'].default_value = 1.0
    gb.inputs['Roughness'].default_value = 0.02; gb.inputs['IOR'].default_value = 1.45
    soda = bpy.data.materials.new('soda'); soda.use_nodes = True
    sb = soda.node_tree.nodes['Principled BSDF']; sb.inputs['Transmission Weight'].default_value = 1.0
    sb.inputs['Base Color'].default_value = (0.95, 1.0, 0.75, 1); sb.inputs['Roughness'].default_value = 0.05
    lemon = mat('lemon', (0.95, 0.85, 0.2), rough=0.5, sss=0.4)

    def thali(cx, cy, r, count):
        bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=r, depth=0.05, location=(cx, cy, top_h + 0.03))
        p = bpy.context.object; p.data.materials.append(brass)
        bv = p.modifiers.new('bev', 'BEVEL'); bv.width = 0.02; bv.segments = 3
        bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.04, location=(cx, cy, top_h + 0.07))
        bpy.context.object.data.materials.append(brass)
        ring = [(0, 0)] + [(0.55 * r * math.cos(a), 0.55 * r * math.sin(a)) for a in [i * 2 * math.pi / (count - 1) for i in range(count - 1)]]
        for k, (dx, dy) in enumerate(ring):
            momo_piece(f'm{cx}{k}', (cx + dx, cy + dy, top_h + 0.2), 0.2, dough)
        # small bowl of achar on the plate's edge
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.22, location=(cx + r * 0.95, cy - r * 0.5, top_h + 0.1))
        bw = bpy.context.object; bw.scale.z = 0.5; bw.data.materials.append(brass)
        ellipsoid(f'ach{cx}', (cx + r * 0.95, cy - r * 0.5, top_h + 0.16), (0.18, 0.18, 0.05), achar)

    thali(-1.35, -3.3, 0.82, 7)
    thali(1.45, -2.6, 0.78, 7)

    def tumbler(x, y):
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=0.26, depth=0.95, location=(x, y, top_h + 0.48))
        g = bpy.context.object; g.data.materials.append(glass)
        sd = g.modifiers.new('sol', 'SOLIDIFY'); sd.thickness = 0.02
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=0.235, depth=0.7, location=(x, y, top_h + 0.38))
        bpy.context.object.data.materials.append(soda)
        bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.2, depth=0.03, location=(x + 0.05, y, top_h + 0.78), rotation=(1.2, 0, 0.3))
        bpy.context.object.data.materials.append(lemon)

    tumbler(-2.7, -1.6); tumbler(2.9, -1.3); tumbler(0.15, -1.2)


def render(name, hide=(), show_only=None, transparent=False):
    s = bpy.context.scene; s.render.film_transparent = transparent
    for o in s.objects:
        if o.type in ('MESH',):
            vis = (o.name.split('.')[0] in show_only) if show_only is not None else True
            for h in hide:
                if o.name.startswith(h): vis = False
            o.hide_render = not vis
    s.render.filepath = os.path.join(OUT, name); bpy.ops.render.render(write_still=True)


s = scene()
background()
names_bg = {o.name for o in s.objects}
table()
fg = {o.name for o in s.objects} - names_bg
# bg: wall, bulbs and flags only
for o in s.objects:
    if o.type == 'MESH': o.hide_render = o.name in fg
s.render.film_transparent = False; s.render.filepath = os.path.join(OUT, 'bg.png'); bpy.ops.render.render(write_still=True)
# fg: table and food, with the background still lighting/reflecting but not seen by the camera
for o in s.objects:
    if o.type == 'MESH':
        o.hide_render = False
        o.visible_camera = o.name in fg
s.render.film_transparent = True; s.render.filepath = os.path.join(OUT, 'fg.png'); bpy.ops.render.render(write_still=True)
print('SET DONE')
