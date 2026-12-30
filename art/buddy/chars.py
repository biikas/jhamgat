"""The Buddy cast. Each returns (body object, face placement, colours) after building its body and extras."""
import math
from mathutils import Vector
from rig import mat, sphere_obj, ellipsoid, flat_shape, stripes_mat, ellipse_pts, hit, tube

def sstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a))); return t * t * (3 - 2 * t)

# ------------------------------------------------------------------ Momo: a steamed dumpling with pleats
def momo():
    def fn(x, y, z):
        z *= 0.82
        if z < -0.4: z = -0.4 + (z + 0.4) * 0.22
        t = sstep(0.12, 0.82, z)
        ang = math.atan2(y, x) + t * 1.1
        r = math.hypot(x, y)
        pleat = (abs(math.sin(ang * 6)) - 0.5) * 2
        r *= (1 - 0.78 * t ** 1.2) * (1 + 0.2 * t ** 0.7 * pleat) * (1 + 0.06 * (1 - t) * max(0, 1 - abs(z)))
        z += 0.16 * t ** 2
        return (r * math.cos(ang), r * math.sin(ang), z)
    dough = mat('dough', (0.98, 0.88, 0.7), rough=0.42, sss=0.45, bump=0.08)
    body = sphere_obj('body', fn, segs=96, rings=64, m=dough)
    # the gathered knot on top
    ellipsoid('knot', (0, 0, 0.86), (0.1, 0.1, 0.09), dough, subsurf=2)
    return body, dict(eye_x=0.37, eye_z=-0.02, eye_r=0.15, mouth_z=-0.27, mouth_w=0.25, brow_gap=1.55), dict(brow=(0.36, 0.22, 0.13))

# ------------------------------------------------------------------ Yeti: shaggy white fur, blue-grey face
def yeti():
    import random
    rnd = random.Random(3)
    tufts = [(rnd.uniform(-math.pi, math.pi), rnd.uniform(-1.2, 1.4)) for _ in range(90)]
    def fn(x, y, z):
        z *= 1.08
        ang = math.atan2(y, x); el = math.atan2(z, math.hypot(x, y))
        bump = 0.0
        for a, e in tufts:
            d = math.hypot((ang - a) * math.cos(el), el - e)
            if d < 0.22: bump += 0.06 * (1 - d / 0.22) ** 2
        k = 1 + bump
        if z < -0.85: z = -0.85 + (z + 0.85) * 0.3
        return (x * k, y * k, z * k)
    fur = mat('fur', (0.95, 0.96, 0.98), rough=0.75, sss=0.25, bump=0.5)
    body = sphere_obj('body', fn, segs=96, rings=64, m=fur)
    skin = mat('skin', (0.6, 0.68, 0.8), rough=0.5, sss=0.3)
    # face patch: a smooth oval that bulges out of the fur
    ellipsoid('facepatch', (0, -0.62, -0.08), (0.62, 0.5, 0.55), skin, subsurf=2)
    face_target = __import__('bpy').data.objects['facepatch']
    # little horns
    horn = mat('horn', (0.9, 0.82, 0.66), rough=0.4)
    for s in (-1, 1):
        ellipsoid('horn', (s * 0.62, -0.05, 0.98), (0.11, 0.11, 0.26), horn, rot=(0, s * -0.55, 0), subsurf=2,
                  fn=lambda x, y, z: (x * (1 - 0.7 * max(0, z)), y * (1 - 0.7 * max(0, z)), z))
    return face_target, dict(eye_x=0.24, eye_z=0.02, eye_r=0.085, mouth_z=-0.3, mouth_w=0.17, brow_gap=1.6), dict(brow=(0.42, 0.48, 0.6), iris=(0.1, 0.2, 0.35))

# ------------------------------------------------------------------ Red panda: rust fur, white face marks, round ears
def redpanda():
    def fn(x, y, z):
        z *= 0.92
        x *= 1.08
        if z < -0.8: z = -0.8 + (z + 0.8) * 0.3
        return (x, y, z)
    rust = mat('rust', (0.78, 0.3, 0.1), rough=0.6, sss=0.2, bump=0.35)
    body = sphere_obj('body', fn, m=rust)
    white = mat('white', (0.98, 0.96, 0.92), rough=0.6, sss=0.2, bump=0.2)
    dark = mat('dark', (0.22, 0.09, 0.05), rough=0.6, bump=0.2)
    # white muzzle and cheek patches, eye "tear" marks, brow spots
    flat_shape('muzzle', ellipse_pts(0, -0.36, 0.34, 0.26), white, body, offset=0.008, thick=0.06)
    for s in (-1, 1):
        flat_shape('cheek', ellipse_pts(s * 0.6, -0.18, 0.2, 0.26), white, body, offset=0.008, thick=0.05)
        flat_shape('brow_spot', ellipse_pts(s * 0.26, 0.38, 0.1, 0.07), white, body, offset=0.008, thick=0.03)
    nose = mat('nose', (0.08, 0.05, 0.05), rough=0.25, coat=0.6)
    loc, nor = hit(body, 0, -0.24)
    ellipsoid('nose', loc + nor * 0.06, (0.08, 0.05, 0.055), nose, subsurf=2)
    for s in (-1, 1):
        ellipsoid('ear', (s * 0.68, 0.05, 0.78), (0.3, 0.12, 0.3), rust, rot=(0, s * -0.5, 0), subsurf=2)
        ellipsoid('earin', (s * 0.66, -0.06, 0.76), (0.2, 0.06, 0.2), white, rot=(0, s * -0.5, 0), subsurf=2)
    return body, dict(eye_x=0.28, eye_z=0.08, eye_r=0.095, mouth_z=-0.43, mouth_w=0.15, brows=False), dict(brow=(0.3, 0.12, 0.06))

# ------------------------------------------------------------------ Himal: a little snow-capped mountain
def himal():
    def fn(x, y, z):
        t = (z + 1) / 2
        ang = math.atan2(y, x)
        h = math.hypot(x, y)
        r = 1.25 * (1 - t) ** 0.85
        r *= 1 + 0.08 * math.sin(ang * 5 + t * 3) * (1 - t) + 0.05 * math.sin(ang * 11) * t
        r = max(r, 0.0) + 0.06 * math.sin(math.pi * min(1, t * 1.05))
        z2 = -0.92 + 2.0 * t ** 0.95
        if t < 0.05: z2 = -0.92 + (t - 0.05) * 0.4
        k = r / max(h, 1e-6)
        return (x * k * h / max(h, 1e-6) * h if False else x / max(h, 1e-6) * r * h, y / max(h, 1e-6) * r * h, z2)
    rock = mat('rock', (0.32, 0.42, 0.6), rough=0.65, sss=0.1, bump=0.3)
    snow = mat('snow', (0.97, 0.98, 1.0), rough=0.5, sss=0.45, bump=0.15)
    body = sphere_obj('body', fn, segs=96, rings=64, m=rock, m2=snow,
                      split=lambda x, y, z: z > 0.12 + 0.1 * math.sin(math.atan2(y, x) * 7) + 0.05 * math.sin(math.atan2(y, x) * 13))
    return body, dict(eye_x=0.3, eye_z=-0.3, eye_r=0.12, mouth_z=-0.56, mouth_w=0.2), dict(brow=(0.16, 0.22, 0.34))

# ------------------------------------------------------------------ Chiya: a clay kulhad of milk tea, steam above
def chiya():
    """A clay kulhad cup: a lathe profile (narrow foot, wide mouth), milky tea inside, steam above."""
    TOP = 0.9
    def prof(h):          # h: -1 (foot) .. 1 (rim)
        t = (h + 1) / 2
        return 0.62 + 0.3 * t ** 1.3 + 0.04 * math.sin(math.pi * t)
    def fn(x, y, z):
        ang = math.atan2(y, x)
        if abs(z) <= TOP:
            h = z / TOP; r = prof(h); zz = h * 0.95
        else:
            k = (1 - abs(z)) / (1 - TOP)          # 0 at the pole, 1 at the cap edge
            h = 1 if z > 0 else -1
            r = prof(h) * k * (0.9 if z > 0 else 1.0)
            zz = 0.95 * h - (0.12 * (1 - k) if z > 0 else -0.0)   # tea sits a little below the rim
        return (r * math.cos(ang), r * math.sin(ang), zz)
    clay = mat('clay', (0.74, 0.36, 0.2), rough=0.78, sss=0.12, bump=0.4)
    tea = mat('tea', (0.66, 0.45, 0.28), rough=0.15, coat=0.6, sss=0.35)
    body = sphere_obj('body', fn, segs=96, rings=72, m=clay, m2=tea, split=lambda x, y, z: z > TOP + 0.02)
    import bpy
    bpy.ops.mesh.primitive_torus_add(major_radius=0.9, minor_radius=0.055, major_segments=96, minor_segments=16, location=(0, 0, 0.95))
    tor = bpy.context.object; tor.data.materials.append(clay)
    for p in tor.data.polygons: p.use_smooth = True
    steam = mat('steam', (1, 1, 1), rough=0.9, emit=((1, 1, 1), 0.3))
    steam.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = 0.42
    for i, x0 in enumerate((-0.28, 0.02, 0.3)):
        pts = [(x0 + 0.09 * math.sin(k * 1.7 + i), 0.0, 1.08 + k * 0.17) for k in range(6)]
        tube('steam', pts, 0.05 - 0.008 * i, steam, taper=(0.6, 0.05))
    return body, dict(eye_x=0.3, eye_z=0.12, eye_r=0.13, mouth_z=-0.22, mouth_w=0.22), dict(brow=(0.36, 0.15, 0.07))

# ------------------------------------------------------------------ Bagh: a tiger cub with stripes
def bagh():
    def fn(x, y, z):
        x *= 1.1; z *= 0.95
        if z < -0.8: z = -0.8 + (z + 0.8) * 0.3
        return (x, y, z)
    fur = mat('tiger', (0.97, 0.56, 0.15), rough=0.6, sss=0.2, bump=0.25)
    body = sphere_obj('body', fn, m=fur)
    ink = mat('stripe', (0.14, 0.08, 0.05), rough=0.6, bump=0.2)
    def wedge(x0, z0, ang, length, w):
        # a tapered brush stroke
        ca, sa = math.cos(ang), math.sin(ang)
        pts = []
        for i in range(13):
            t = i / 12; ww = w * (1 - t) ** 0.8
            pts.append((x0 + ca * length * t - sa * ww, z0 + sa * length * t + ca * ww))
        for i in range(12, -1, -1):
            t = i / 12; ww = w * (1 - t) ** 0.8
            pts.append((x0 + ca * length * t + sa * ww, z0 + sa * length * t - ca * ww))
        return pts
    for x0, z0, a, l, w in [(0, 0.86, -math.pi / 2, 0.22, 0.06), (-0.16, 0.8, -math.pi / 2 - 0.25, 0.17, 0.045), (0.16, 0.8, -math.pi / 2 + 0.25, 0.17, 0.045)]:
        flat_shape('stripe', wedge(x0, z0, a, l, w), ink, body, offset=0.004, thick=0.01)
    for sd in (-1, 1):
        for k, (z0, l) in enumerate([(0.05, 0.26), (-0.12, 0.22)]):
            flat_shape('stripe', wedge(sd * 1.02, z0, math.pi if sd > 0 else 0.0, l, 0.05), ink, body, offset=0.004, thick=0.01)
    white = mat('white', (0.98, 0.95, 0.9), rough=0.6, sss=0.25, bump=0.2)
    flat_shape('muzzle', [(x * 1.0, z) for x, z in ellipse_pts(0, -0.36, 0.4, 0.27)], white, body, offset=0.008, thick=0.06)
    nose = mat('nose', (0.85, 0.42, 0.45), rough=0.3, coat=0.5)
    loc, nor = hit(body, 0, -0.22)
    ellipsoid('nose', loc + nor * 0.05, (0.1, 0.05, 0.06), nose, subsurf=2, fn=lambda x, y, z: (x * (1 - 0.35 * max(0, -z)), y, z))
    for s in (-1, 1):
        ellipsoid('ear', (s * 0.7, 0.1, 0.78), (0.26, 0.12, 0.24), fur, rot=(0, s * -0.45, 0), subsurf=2)
        ellipsoid('earin', (s * 0.68, -0.0, 0.76), (0.16, 0.06, 0.15), white, rot=(0, s * -0.45, 0), subsurf=2)
    return body, dict(eye_x=0.3, eye_z=0.1, eye_r=0.1, mouth_z=-0.46, mouth_w=0.15, brows=False), dict(brow=(0.15, 0.08, 0.05), iris=(0.45, 0.3, 0.05))

# ------------------------------------------------------------------ Gaida: the one-horned rhino of Chitwan
def gaida():
    def fn(x, y, z):
        x *= 1.12; z *= 0.9
        if z < -0.78: z = -0.78 + (z + 0.78) * 0.3
        # muzzle pushes forward and down
        if y < 0 and z < 0.1:
            k = sstep(0.1, -0.6, z) * sstep(0, -1, y)
            y -= 0.18 * k
        return (x, y, z)
    hide = mat('hide', (0.58, 0.6, 0.66), rough=0.7, sss=0.15, bump=0.5)
    body = sphere_obj('body', fn, m=hide)
    horn = mat('horn', (0.86, 0.8, 0.7), rough=0.4, sss=0.2)
    loc, nor = hit(body, 0, -0.18)
    ellipsoid('horn', loc + Vector((0, -0.08, 0.2)), (0.17, 0.15, 0.4), horn, rot=(-0.3, 0, 0), subsurf=2,
              fn=lambda x, y, z: (x * (1 - 0.85 * (z + 1) / 2), y * (1 - 0.85 * (z + 1) / 2) - 0.25 * ((z + 1) / 2) ** 2, z))
    for s in (-1, 1):
        ellipsoid('ear', (s * 0.62, 0.15, 0.82), (0.14, 0.09, 0.24), hide, rot=(0, s * -0.4, 0), subsurf=2)
    return body, dict(eye_x=0.36, eye_z=0.22, eye_r=0.085, mouth_z=-0.5, mouth_w=0.16), dict(brow=(0.32, 0.33, 0.38))

# ------------------------------------------------------------------ Chauri: a fluffy yak with horns
def chauri():
    import random
    rnd = random.Random(9)
    tufts = [(rnd.uniform(-math.pi, math.pi), rnd.uniform(-1.3, 1.3)) for _ in range(110)]
    def fn(x, y, z):
        ang = math.atan2(y, x); el = math.atan2(z, math.hypot(x, y))
        bump = 0.0
        for a, e in tufts:
            d = math.hypot((ang - a) * math.cos(el), el - e)
            if d < 0.2: bump += 0.07 * (1 - d / 0.2) ** 2
        k = 1 + bump
        x *= 1.08
        if z < -0.82: z = -0.82 + (z + 0.82) * 0.3
        return (x * k, y * k, z * k)
    fur = mat('yakfur', (0.3, 0.2, 0.15), rough=0.8, sss=0.15, bump=0.55)
    body = sphere_obj('body', fn, segs=96, rings=64, m=fur)
    cream = mat('cream', (0.93, 0.86, 0.74), rough=0.55, sss=0.25)
    ellipsoid('muzzle', (0, -0.78, -0.38), (0.42, 0.32, 0.3), cream, subsurf=2)
    face_target = __import__('bpy').data.objects['body']
    nose = mat('nose', (0.12, 0.08, 0.08), rough=0.3, coat=0.5)
    for s in (-1, 1):
        ellipsoid('nostril', (s * 0.12, -1.08, -0.36), (0.05, 0.03, 0.04), nose, subsurf=1)
        horn = mat('horn', (0.95, 0.9, 0.8), rough=0.35, sss=0.15)
        tube('horn', [(s * 0.62, 0.0, 0.62), (s * 1.05, -0.05, 0.75), (s * 1.3, -0.08, 1.0), (s * 1.28, -0.1, 1.32)], 0.13, horn, taper=(1.0, 0.12))
    return face_target, dict(eye_x=0.34, eye_z=0.12, eye_r=0.09, mouth_z=-0.52, mouth_w=0.15), dict(brow=(0.15, 0.1, 0.08))

CAST = {'momo': momo, 'yeti': yeti, 'redpanda': redpanda, 'himal': himal, 'chiya': chiya, 'bagh': bagh, 'gaida': gaida, 'chauri': chauri}
MOODS = ['happy', 'laugh', 'cool', 'sleepy', 'love', 'angry', 'surprised', 'sad', 'wink']
