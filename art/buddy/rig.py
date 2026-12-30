"""Jhamgat Buddies: soft 3D vinyl-toy characters with real expressions, rendered in Blender (Cycles).

Run: Blender -b -P art/buddy/render.py -- <out_dir> [char ...] [--moods a,b] [--size 512] [--samples 96]
Each character is a procedurally shaped body plus a face rig: bead eyes cut by eyelid curves, brows, a mouth
decal shrink-wrapped to the body (with tongue/teeth), blush, and per-mood extras. Transparent PNGs with a soft
contact shadow, so the app can put any background behind them (avatars) or none (stickers).
"""
import bpy, bmesh, math
from mathutils import Vector, Matrix

# ------------------------------------------------------------------ scene

def reset(size=512, samples=96):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    try:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        prefs.compute_device_type = 'METAL'; prefs.get_devices()
        for d in prefs.devices: d.use = True
        s.cycles.device = 'GPU'
    except Exception as e:
        print('GPU?', e)
    s.cycles.samples = samples
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 6
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = size
    s.render.resolution_percentage = 100
    s.view_settings.view_transform = 'AgX'
    try: s.view_settings.look = 'AgX - Punchy'
    except Exception: pass
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True
    bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (0.86, 0.88, 0.95, 1); bg.inputs[1].default_value = 0.18
    # studio: big soft key (upper left), warm fill (right), cool rim (behind), top bounce
    area('key', (-3.2, -4.2, 4.2), 520, 4.5, (1.0, 0.95, 0.9))
    area('fill', (4.0, -3.0, 1.0), 120, 5.0, (1.0, 0.92, 0.86))
    area('rim', (2.6, 3.4, 3.4), 520, 2.5, (0.85, 0.9, 1.0))
    area('rim2', (-3.0, 3.0, 2.0), 260, 2.5, (1.0, 0.9, 0.95))
    # contact shadow
    bpy.ops.mesh.primitive_plane_add(size=12, location=(0, 0, -1.0))
    p = bpy.context.object; p.name = 'ground'; p.is_shadow_catcher = True
    cam = bpy.data.cameras.new('cam'); cam.lens = 85
    co = bpy.data.objects.new('cam', cam); s.collection.objects.link(co); s.camera = co
    co.location = (0, -10.5, 1.1)
    look(co, (0, 0, 0.12))
    return s

def frame(margin=1.32):
    """Fit the camera to everything visible and put the shadow catcher under the lowest point."""
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    lo, hi = Vector((1e9,) * 3), Vector((-1e9,) * 3)
    for o in bpy.context.scene.objects:
        if o.type not in ('MESH', 'CURVE') or o.name == 'ground': continue
        e = o.evaluated_get(dg)
        for c in e.bound_box:
            w = e.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    g = bpy.data.objects['ground']; g.location.z = lo.z + 0.005
    cx, cz = (lo.x + hi.x) / 2, (lo.z + hi.z) / 2 + 0.02
    span = max(hi.x - lo.x, hi.z - lo.z) * margin
    cam = bpy.context.scene.camera
    dist = span / 2 / math.tan(cam.data.angle / 2)
    cam.location = Vector((cx, -dist, cz + dist * 0.09))
    look(cam, (cx, 0, cz))

def area(name, loc, power, size, color):
    l = bpy.data.lights.new(name, 'AREA'); l.energy = power; l.size = size; l.color = color
    o = bpy.data.objects.new(name, l); bpy.context.scene.collection.objects.link(o); o.location = loc
    look(o, (0, 0, 0.2))

def look(o, target):
    d = Vector(target) - o.location
    o.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()

# ------------------------------------------------------------------ materials

def mat(name, color, rough=0.5, sss=0.0, coat=0.0, metal=0.0, bump=0.0, emit=None, alpha_radial=False, spec=0.5):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Roughness'].default_value = rough
    b.inputs['Metallic'].default_value = metal
    b.inputs['Specular IOR Level'].default_value = spec
    if sss:
        b.inputs['Subsurface Weight'].default_value = sss
        b.inputs['Subsurface Radius'].default_value = (1.0, 0.55, 0.35)
        b.inputs['Subsurface Scale'].default_value = 0.08
    if coat:
        b.inputs['Coat Weight'].default_value = coat
        b.inputs['Coat Roughness'].default_value = 0.08
    if emit:
        b.inputs['Emission Color'].default_value = (*emit[0], 1); b.inputs['Emission Strength'].default_value = emit[1]
    if bump:
        n = nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = 38; n.inputs['Detail'].default_value = 6
        bp = nt.nodes.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = 0.02
        nt.links.new(n.outputs['Fac'], bp.inputs['Height']); nt.links.new(bp.outputs['Normal'], b.inputs['Normal'])
    if alpha_radial:
        # soft round decal: alpha falls off from the centre (object space, unit radius)
        tc = nt.nodes.new('ShaderNodeTexCoord'); g = nt.nodes.new('ShaderNodeTexGradient'); g.gradient_type = 'SPHERICAL'
        r = nt.nodes.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = 0.0; r.inputs['From Max'].default_value = 0.85
        nt.links.new(tc.outputs['Object'], g.inputs['Vector']); nt.links.new(g.outputs['Fac'], r.inputs['Value'])
        mm = nt.nodes.new('ShaderNodeMath'); mm.operation = 'MULTIPLY'; mm.inputs[1].default_value = alpha_radial if isinstance(alpha_radial, float) else 0.8
        nt.links.new(r.outputs['Result'], mm.inputs[0]); nt.links.new(mm.outputs['Value'], b.inputs['Alpha'])
        m.blend_method = 'BLEND' if hasattr(m, 'blend_method') else None
    return m

def stripes_mat(name, base, stripe, rough=0.55, sss=0.2, freq=7.0, warp=6.0, axis='Z', width=0.18):
    """Tiger-style stripes: a wavy sine band texture in object space."""
    m = mat(name, base, rough=rough, sss=sss, bump=0.15)
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    tc = nt.nodes.new('ShaderNodeTexCoord')
    wv = nt.nodes.new('ShaderNodeTexWave'); wv.wave_type = 'BANDS'; wv.bands_direction = axis
    wv.inputs['Scale'].default_value = freq; wv.inputs['Distortion'].default_value = warp; wv.inputs['Detail'].default_value = 2.0
    wv.inputs['Detail Scale'].default_value = 1.2
    nt.links.new(tc.outputs['Object'], wv.inputs['Vector'])
    cr = nt.nodes.new('ShaderNodeValToRGB'); e = cr.color_ramp.elements
    e[0].position = 0.0; e[0].color = (*stripe, 1); e[1].position = width; e[1].color = (*base, 1)
    e.new(1.0 - width).color = (*base, 1); e.new(1.0).color = (*stripe, 1)
    nt.links.new(wv.outputs['Fac'], cr.inputs['Fac']); nt.links.new(cr.outputs['Color'], b.inputs['Base Color'])
    return m

# ------------------------------------------------------------------ meshes

def link(obj):
    bpy.context.scene.collection.objects.link(obj); return obj

def sphere_obj(name, fn=None, segs=72, rings=48, m=None, subsurf=2, loc=(0, 0, 0), m2=None, split=None):
    """A deformed sphere. split(x, y, z) -> True puts that face (by its centre on the undeformed sphere) in m2."""
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    if split:
        for f in bm.faces:
            c = f.calc_center_median()
            f.material_index = 1 if split(c.x, c.y, c.z) else 0
    if fn:
        for v in bm.verts: v.co = Vector(fn(v.co.x, v.co.y, v.co.z))
    bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    o = link(bpy.data.objects.new(name, me)); o.location = loc
    if subsurf:
        sm = o.modifiers.new('sub', 'SUBSURF'); sm.levels = sm.render_levels = subsurf
    if m: o.data.materials.append(m)
    if m2: o.data.materials.append(m2)
    return o

def tube(name, pts, radius, m, taper=(1.0, 0.15), res=24):
    """A smooth tapered tube through points (horns, steam wisps)."""
    cu = bpy.data.curves.new(name, 'CURVE'); cu.dimensions = '3D'
    cu.bevel_depth = radius; cu.bevel_resolution = 8; cu.use_fill_caps = True; cu.resolution_u = res
    sp = cu.splines.new('NURBS'); sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        f = i / (len(pts) - 1)
        sp.points[i].co = (*p, 1); sp.points[i].radius = taper[0] + (taper[1] - taper[0]) * f
    sp.use_endpoint_u = True; sp.order_u = min(4, len(pts))
    o = link(bpy.data.objects.new(name, cu)); o.data.materials.append(m)
    return o

def ellipsoid(name, center, radii, m, rot=None, subsurf=1, fn=None, segs=40, rings=24):
    o = sphere_obj(name, fn=fn, segs=segs, rings=rings, m=m, subsurf=subsurf)
    o.scale = radii; o.location = center
    if rot is not None: o.rotation_euler = rot
    return o

def flat_shape(name, pts, m, target, offset=0.004, thick=0.012, z_front=-4.0, cuts=3):
    """A flat 2D outline (x, z), projected onto the body along +Y vertex by vertex (nearest surface point for
    any ray that misses), then given thickness."""
    me = bpy.data.meshes.new(name); bm = bmesh.new()
    vs = [bm.verts.new((x, z_front, z)) for x, z in pts]
    f = bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=[f])
    for _ in range(cuts):
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    te = target.evaluated_get(dg); inv = te.matrix_world.inverted()
    for v in bm.verts:
        ok, loc, nor, *_ = bpy.context.scene.ray_cast(dg, Vector((v.co.x, -6, v.co.z)), Vector((0, 1, 0)))
        if not ok or (hasattr(_[1], 'name') and False):
            okc, lc, nc, _i = te.closest_point_on_mesh(inv @ Vector((v.co.x, -2, v.co.z)))
            loc, nor = te.matrix_world @ lc, (te.matrix_world.to_3x3() @ nc).normalized()
        v.co = loc + nor * offset
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        if f.calc_center_median().y < 0 and f.normal.y > 0: f.normal_flip()
    bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = True
    o = link(bpy.data.objects.new(name, me))
    so = o.modifiers.new('solid', 'SOLIDIFY'); so.thickness = thick; so.offset = 1.0
    o.modifiers.new('smooth', 'SUBSURF').levels = 1
    o.data.materials.append(m)
    return o

def hit(target, x, z):
    """Where a ray from the camera side at (x, z) meets the body: point and normal."""
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, nor, *_ = bpy.context.scene.ray_cast(dg, Vector((x, -6, z)), Vector((0, 1, 0)))
    if not ok: return Vector((x, -0.9, z)), Vector((0, -1, 0))
    return loc, nor

# ------------------------------------------------------------------ 2D outlines

def ellipse_pts(cx, cz, rx, rz, n=48, a0=0, a1=2 * math.pi):
    return [(cx + rx * math.cos(a0 + (a1 - a0) * i / n), cz + rz * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n)]

def arc_band(cx, cz, w, depth, thick, n=40, flip=False, tilt=0.0):
    """A curved stroke (closed smile / frown): a parabola from -w..w sagging by depth, with round ends."""
    s = -1 if flip else 1
    top, bot = [], []
    for i in range(n + 1):
        t = -1 + 2 * i / n
        x = cx + t * w
        z = cz - s * depth * (1 - t * t) + tilt * t
        # thinner at the ends
        k = thick * (0.55 + 0.45 * (1 - t * t))
        top.append((x, z + k / 2)); bot.append((x, z - k / 2))
    cap = lambda p, q, sgn: [((p[0] + q[0]) / 2 + sgn * (thick * 0.25) * math.sin(math.pi * j / 6), (p[1] + q[1]) / 2 + (p[1] - q[1]) / 2 * math.cos(math.pi * j / 6)) for j in range(1, 6)]
    return top + cap(top[-1], bot[-1], 1) + bot[::-1] + cap(bot[0], top[0], -1)[::-1][::-1]

def d_mouth(cx, cz, w, h, top_curve=0.05, n=40):
    """An open smile: a gently curved top edge and a deep round bottom (a 'D' on its back)."""
    pts = []
    for i in range(n + 1):  # top edge left -> right
        t = -1 + 2 * i / n
        pts.append((cx + t * w, cz - top_curve * (1 - t * t)))
    for i in range(1, n):    # bottom arc right -> left
        a = math.pi * i / n
        pts.append((cx + w * math.cos(a), cz - top_curve - h * math.sin(a) ** 0.9))
    return pts

def heart_pts(cx, cz, s, n=64):
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((cx + x * s / 17, cz + z * s / 17))
    return pts[::-1]

# ------------------------------------------------------------------ the face rig

def _cut_eye(o, kind, side):
    """Shape a bead eye by moving vertices: eyelids as curves in the eye's local x/z (z up), before placing it."""
    me = o.data
    for v in me.vertices:
        x, y, z = v.co
        if kind == 'happy':      # ◠ : only a crescent above a downward parabola remains
            lim = 0.15 - 0.95 * x * x
            if z < lim: v.co.z = lim + (z - lim) * 0.04
        elif kind == 'sleepy':   # heavy lids: top cut flat, low
            lim = -0.05 + 0.08 * x * x
            if z > lim: v.co.z = lim + (z - lim) * 0.04
        elif kind == 'angry':    # lids slant down toward the nose
            lim = 0.35 + 0.42 * x * side
            if z > lim: v.co.z = lim + (z - lim) * 0.04
        elif kind == 'sad':      # lids slant down to the outside
            lim = 0.38 - 0.42 * x * side
            if z > lim: v.co.z = lim + (z - lim) * 0.04
        elif kind == 'closed':   # a soft closed arc (wink, bliss)
            lim = -0.25 + 0.95 * x * x
            hi = lim + 0.22
            if z < lim: v.co.z = lim + (z - lim) * 0.04
            if z > hi: v.co.z = hi + (z - hi) * 0.04

def blush_soft(strength):
    """Blush that fades out at the edges: emission-free pink whose alpha follows a radial gradient in UV-less
    object space via the generated coordinates of the flat decal."""
    m = bpy.data.materials.new('blush'); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (1.0, 0.36, 0.42, 1); b.inputs['Roughness'].default_value = 0.8
    tc = nt.nodes.new('ShaderNodeTexCoord'); g = nt.nodes.new('ShaderNodeTexGradient'); g.gradient_type = 'SPHERICAL'
    mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Location'].default_value = (-1, -1, -1); mp.inputs['Scale'].default_value = (2, 2, 2)
    nt.links.new(tc.outputs['Generated'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], g.inputs['Vector'])
    mm = nt.nodes.new('ShaderNodeMath'); mm.operation = 'MULTIPLY'; mm.inputs[1].default_value = 0.85 * strength
    pw = nt.nodes.new('ShaderNodeMath'); pw.operation = 'POWER'; pw.inputs[1].default_value = 0.7
    nt.links.new(g.outputs['Fac'], pw.inputs[0]); nt.links.new(pw.outputs['Value'], mm.inputs[0]); nt.links.new(mm.outputs['Value'], b.inputs['Alpha'])
    return m

def face(body, mood, P, col):
    """Build the face for a mood. P: placement (eye x/z, size, spacing, mouth z…); col: colours."""
    eye_m = mat('eye', (0.02, 0.015, 0.02), rough=0.12, coat=1.0, spec=0.6)
    iris_m = mat('iris', col.get('iris', (0.16, 0.08, 0.04)), rough=0.2, coat=1.0)
    shine_m = mat('shine', (1, 1, 1), rough=0.2, emit=((1, 1, 1), 2.5))
    mouth_m = mat('mouth', (0.22, 0.03, 0.05), rough=0.6)
    tongue_m = mat('tongue', (0.95, 0.38, 0.42), rough=0.45, sss=0.3)
    teeth_m = mat('teeth', (0.98, 0.97, 0.94), rough=0.35)
    brow_m = mat('brow', col['brow'], rough=0.6, sss=0.1)
    blush_m = mat('blush', (1.0, 0.42, 0.45), rough=0.6, alpha_radial=0.55)
    ex, ez, er = P['eye_x'], P['eye_z'], P['eye_r']
    mz, mw = P['mouth_z'], P['mouth_w']
    kind = {'happy': 'round', 'laugh': 'happy', 'cool': 'none', 'sleepy': 'sleepy', 'love': 'heart',
            'angry': 'angry', 'surprised': 'wide', 'sad': 'sad', 'wink': 'wink'}[mood]

    # eyes
    for side in (-1, 1):
        x = ex * side
        loc, nor = hit(body, x, ez)
        rot = nor.to_track_quat('-Y', 'Z').to_euler()
        if kind == 'heart':
            h = flat_shape('heart', heart_pts(x, ez + er * 0.1, er * 1.35), mat('heartred', (0.92, 0.08, 0.2), rough=0.15, coat=1.0, sss=0.2), body, offset=0.01, thick=0.07)
            continue
        if kind == 'none':
            continue
        k = kind
        if kind == 'wink': k = 'closed' if side == 1 else 'round'
        if k in ('happy', 'closed'):
            lid = mat('lid', (0.08, 0.05, 0.05), rough=0.35, coat=0.6)
            flat_shape('closedeye', arc_band(x, ez - er * 0.15, er * 0.95, er * 0.55, er * 0.38, n=32, flip=True), lid, body, offset=0.006, thick=0.05)
            continue
        r = er * (1.22 if kind == 'wide' else 1.0)
        e = ellipsoid('eye', loc, (r * 0.86, r * 0.42, r), eye_m, rot=rot, subsurf=2)
        _cut_eye(e, k, side)
        if k in ('round', 'sad', 'angry', 'sleepy') or kind == 'wide':
            # iris ring and two catch-lights give the bead life
            ir = ellipsoid('iris', loc, (r * 0.62, r * 0.4, r * 0.7), iris_m, rot=rot, subsurf=2)
            _cut_eye(ir, k, side)
            ir.location = loc + nor * (r * 0.06) + Vector((0, 0, -r * 0.12))
            pk = ellipsoid('pupil', loc, (r * 0.38, r * 0.4, r * 0.44), eye_m, rot=rot, subsurf=2)
            _cut_eye(pk, k, side)
            pk.location = loc + nor * (r * 0.1) + Vector((0, 0, -r * 0.12))
            if k != 'sleepy':
                ellipsoid('shine', loc + nor * (r * 0.42) + Vector((-r * 0.32, 0, r * 0.38)), (r * 0.22,) * 3, shine_m, subsurf=1)
                ellipsoid('shine2', loc + nor * (r * 0.42) + Vector((r * 0.28, 0, -r * 0.3)), (r * 0.1,) * 3, shine_m, subsurf=1)
            else:
                ellipsoid('shine', loc + nor * (r * 0.4) + Vector((-r * 0.3, 0, -r * 0.25)), (r * 0.12,) * 3, shine_m, subsurf=1)

    # cool: rounded sunglasses
    if kind == 'none':
        glass = mat('glass', (0.02, 0.02, 0.03), rough=0.05, coat=1.0, metal=0.2, spec=1.0)
        frame = mat('frame', (0.05, 0.05, 0.06), rough=0.3)
        for side in (-1, 1):
            x = ex * side
            pts = []
            for i in range(48):
                a = 2 * math.pi * i / 48
                c, s = math.cos(a), math.sin(a)
                rr = er * 1.55 * (abs(c) ** 3 + abs(s) ** 3) ** (-1 / 3.4)
                pts.append((x + rr * c * 1.08, ez + rr * s * 0.82 - (0.02 if s < 0 else 0)))
            flat_shape('lens', pts, glass, body, offset=0.05, thick=0.035)
        flat_shape('bridge', [(-ex * 0.42, ez + er * 0.5), (ex * 0.42, ez + er * 0.5), (ex * 0.42, ez + er * 0.25), (-ex * 0.42, ez + er * 0.25)], frame, body, offset=0.05, thick=0.035)

    # brows
    bw, bz = er * 1.05, ez + er * P.get('brow_gap', 1.75)
    tilt = {'angry': -0.42, 'sad': 0.38, 'surprised': 0.0, 'cool': -0.12, 'sleepy': 0.06, 'love': 0.12, 'laugh': 0.18, 'happy': 0.1, 'wink': 0.15}[mood]
    lift = {'surprised': er * 0.55, 'sad': er * 0.15, 'angry': -er * 0.2, 'laugh': er * 0.2, 'love': er * 0.15}.get(mood, 0.0)
    if P.get('brows', True):
        for side in (-1, 1):
            cx = ex * side + side * er * 0.05
            pts = arc_band(cx, bz + lift, bw * 0.9, er * 0.2, er * 0.46, n=24, flip=False, tilt=tilt * side * -er * 0.9)
            flat_shape('brow', pts, brow_m, body, offset=0.006, thick=0.03)

    # mouth
    if mood == 'happy':
        flat_shape('mouth', d_mouth(0, mz, mw * 0.85, mw * 0.62), mouth_m, body)
        flat_shape('tongue', ellipse_pts(0, mz - mw * 0.5, mw * 0.5, mw * 0.18), tongue_m, body, offset=0.012)
    elif mood == 'laugh':
        flat_shape('mouth', d_mouth(0, mz + mw * 0.05, mw * 1.05, mw * 0.85, top_curve=0.08), mouth_m, body)
        flat_shape('teeth', d_mouth(0, mz + mw * 0.03, mw * 0.82, mw * 0.14, top_curve=0.07)[:41] + [(mw * 0.8, mz - mw * 0.16), (-mw * 0.8, mz - mw * 0.16)], teeth_m, body, offset=0.012)
        flat_shape('tongue', ellipse_pts(0, mz - mw * 0.62, mw * 0.62, mw * 0.22), tongue_m, body, offset=0.012)
    elif mood == 'cool':
        flat_shape('mouth', arc_band(mw * 0.1, mz + mw * 0.05, mw * 0.55, mw * 0.12, mw * 0.13, tilt=mw * 0.12), mouth_m, body)
    elif mood == 'sleepy':
        flat_shape('mouth', ellipse_pts(0, mz + mw * 0.05, mw * 0.2, mw * 0.24), mouth_m, body)
    elif mood == 'love':
        flat_shape('mouth', arc_band(0, mz + mw * 0.1, mw * 0.55, mw * 0.22, mw * 0.13), mouth_m, body)
    elif mood == 'angry':
        flat_shape('mouth', arc_band(0, mz - mw * 0.05, mw * 0.55, mw * 0.16, mw * 0.36, flip=True), mouth_m, body)
        flat_shape('teeth', arc_band(0, mz - mw * 0.02, mw * 0.42, mw * 0.14, mw * 0.14, flip=True), teeth_m, body, offset=0.012)
    elif mood == 'surprised':
        flat_shape('mouth', ellipse_pts(0, mz - mw * 0.05, mw * 0.3, mw * 0.4), mouth_m, body)
        flat_shape('tongue', ellipse_pts(0, mz - mw * 0.3, mw * 0.18, mw * 0.08), tongue_m, body, offset=0.012)
    elif mood == 'sad':
        flat_shape('mouth', arc_band(0, mz - mw * 0.05, mw * 0.42, mw * 0.16, mw * 0.12, flip=True), mouth_m, body)
        # a glass tear under the outer corner of the right eye
        loc, nor = hit(body, -ex - er * 0.55, ez - er * 1.25)
        tear = mat('tear', (0.65, 0.85, 1.0), rough=0.02, coat=1.0, sss=0.0, spec=1.0)
        ellipsoid('tear', loc + nor * 0.06, (er * 0.32, er * 0.25, er * 0.45), tear, rot=nor.to_track_quat('-Y', 'Z').to_euler(),
                  fn=lambda x, y, z: (x * (1 - 0.6 * max(0, z)), y * (1 - 0.6 * max(0, z)), z))
    elif mood == 'wink':
        flat_shape('mouth', d_mouth(0, mz + mw * 0.05, mw * 0.8, mw * 0.45), mouth_m, body)
        # tongue sticking out over the lower lip: a real 3D tongue
        loc, nor = hit(body, mw * 0.18, mz - mw * 0.42)
        ellipsoid('tongue3d', loc + nor * 0.03, (mw * 0.3, mw * 0.16, mw * 0.34), tongue_m, rot=nor.to_track_quat('-Y', 'Z').to_euler(), subsurf=2)

    # blush
    bs = {'love': 1.0, 'laugh': 0.85, 'happy': 0.7, 'wink': 0.75, 'sleepy': 0.5, 'sad': 0.4, 'surprised': 0.5, 'cool': 0.3, 'angry': 0.0}[mood]
    if bs and P.get('blush', True):
        for side in (-1, 1):
            loc, nor = hit(body, side * (ex + er * 0.55), ez - er * 1.45)
            flat_shape('blush', ellipse_pts(side * (ex + er * 0.45), ez - er * 1.4, er * 0.7, er * 0.42), blush_soft(bs), body, offset=0.002, thick=0.004)
    if False:
        loc, nor = hit(body, ex + er * 1.6, ez + er * 2.4)
        vm = mat('vein', (0.85, 0.1, 0.12), rough=0.4)
        for a in range(4):
            ang = math.pi / 4 + a * math.pi / 2
            c = loc + Vector((math.cos(ang) * er * 0.35, 0, math.sin(ang) * er * 0.35)) + nor * 0.02
            ellipsoid('vein', c, (er * 0.28, er * 0.08, er * 0.08), vm, rot=(0, -ang + math.pi / 2, 0), subsurf=1)
