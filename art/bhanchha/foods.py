import bpy, bmesh, math, random
from mathutils import Vector
from common import *

_M = {}
def M(name, hexc, rough=0.6, sss=0.0, metal=0.0):
    if name in _M: return _M[name]
    m = mat(name, srgb(hexc), rough)
    b = m.node_tree.nodes['Principled BSDF']
    if sss: b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Radius'].default_value = (0.2, 0.15, 0.1); b.inputs['Subsurface Scale'].default_value = 0.05
    if metal: b.inputs['Metallic'].default_value = metal
    _M[name] = m; return m

def link(o):
    for c in list(o.users_collection): c.objects.unlink(o)
    bpy.context.scene.collection.objects.link(o)
    return o

def momo(loc, r=0.2, kind='steamed', rot=0.0):
    """A pleated Nepali dumpling: round body, twisted pleats gathered to a top knot."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=24, radius=1.0)
    for v in bm.verts:
        x, y, z = v.co
        az = math.atan2(y, x)
        polar = math.acos(max(-1, min(1, z)))          # 0 at top
        if z < -0.35: z = -0.35 - (z + 0.35) * 0.15     # flat bottom
        rr = math.sqrt(x * x + y * y)
        if polar < 1.25:                                 # pleats on the upper half
            t = 1 - polar / 1.25
            pleat = 0.11 * math.sin(az * 9 + t * 2.2) * (1 - t) * t * 4
            rr *= (1 + pleat) * (1 - 0.55 * t ** 1.4)
            z += 0.25 * t ** 2
        k = rr / max(1e-6, math.sqrt(x * x + y * y))
        v.co = Vector((x * k, y * k, z))
    me = bpy.data.meshes.new('momo'); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new('momo', me); link(o)
    for p in me.polygons: p.use_smooth = True
    o.scale = (r, r, r * 0.95); o.location = Vector(loc) + Vector((0, 0, r * 0.35)); o.rotation_euler.z = rot
    o.data.materials.append({'raw': M('momo_raw', '#F6F2EA', 0.9, 0.15), 'steamed': M('momo', '#F2E1BC', 0.28, 0.45), 'burnt': M('momo_burnt', '#3A2A22', 0.9)}[kind])
    return o

def dough(loc, r=0.3):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=20, radius=r, location=Vector(loc) + Vector((0, 0, r * 0.62)))
    o = bpy.context.object; o.scale = (1.08, 1.0, 0.68); bpy.ops.object.shade_smooth()
    d = o.modifiers.new('d', 'DISPLACE'); tex = bpy.data.textures.new('dn', 'CLOUDS'); tex.noise_scale = 0.25; d.texture = tex; d.strength = 0.02
    o.data.materials.append(M('dough', '#F1E2C4', 0.8, 0.2)); return o

def wrappers(loc, r=0.3, n=5):
    out = []
    for i in range(n):
        bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=r * (1 - 0.02 * i), depth=0.035, location=Vector(loc) + Vector((random.uniform(-.02, .02), random.uniform(-.02, .02), 0.02 + i * 0.04)))
        o = bpy.context.object; b = o.modifiers.new('b', 'BEVEL'); b.width = 0.015; b.segments = 2
        o.data.materials.append(M('wrapper', '#F6EBD3', 0.7, 0.3)); bpy.ops.object.shade_smooth(); out.append(o)
    return out

def leaves(loc, r=0.45, n=70, hexc='#3F5A2A', seed=3):
    rnd = random.Random(seed); out = []
    m1 = M('leaf1', hexc, 0.7); m2 = M('leaf2', '#5B4A2A', 0.8)
    for i in range(n):
        a = rnd.uniform(0, math.tau); d = r * math.sqrt(rnd.random())
        h = (1 - d / r) * r * 0.45
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=0.06, location=Vector(loc) + Vector((math.cos(a) * d, math.sin(a) * d, h + 0.03)))
        o = bpy.context.object; o.scale = (1.4, 0.6, 0.35); o.rotation_euler = (rnd.uniform(0, 1), rnd.uniform(0, 1), rnd.uniform(0, 6))
        o.data.materials.append(m1 if rnd.random() < 0.7 else m2); out.append(o)
    return out

def chopped(loc, r=0.32, n=60, seed=5):
    rnd = random.Random(seed); out = []
    ms = [M('cab1', '#B8D86B', 0.6), M('cab2', '#8DBF4A', 0.6), M('cab3', '#E8F0B8', 0.6)]
    for i in range(n):
        a = rnd.uniform(0, math.tau); d = r * math.sqrt(rnd.random()); h = (1 - d / r) * 0.16
        bpy.ops.mesh.primitive_cube_add(size=0.075, location=Vector(loc) + Vector((math.cos(a) * d, math.sin(a) * d, h + 0.04)))
        o = bpy.context.object; o.rotation_euler = (rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)); o.scale = (1, 1, 0.5)
        o.data.materials.append(rnd.choice(ms)); out.append(o)
    return out

def liquid(loc, r, hexc, z):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=0.02, location=Vector(loc) + Vector((0, 0, z)))
    o = bpy.context.object; o.data.materials.append(M('liq' + hexc, hexc, 0.15)); return o

def achar(loc):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.1, location=Vector(loc) + Vector((0, 0, 0.05)))
    b = bpy.context.object; b.scale = (1, 1, 0.55); b.data.materials.append(M('bowl_w', '#F4F1EA', 0.4))
    liquid(loc, 0.085, '#E2672A', 0.085)

def tray(loc, r=0.42):
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r, depth=0.06, location=Vector(loc) + Vector((0, 0, 0.03)))
    o = bpy.context.object; b = o.modifiers.new('b', 'BEVEL'); b.width = 0.02; b.segments = 2
    o.data.materials.append(M('bamboo', '#C9A06A', 0.7))
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.035, location=Vector(loc) + Vector((0, 0, 0.07)))
    t = bpy.context.object; t.data.materials.append(M('bamboo2', '#A67C48', 0.7))
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=r * 0.9, depth=0.01, location=Vector(loc) + Vector((0, 0, 0.065)))
    l = bpy.context.object; l.data.materials.append(M('leafbed', '#7FA650', 0.6))
    return [o, t, l]

def momo_tray(loc, kind, r=0.42, mr=0.19):
    out = tray(loc, r)
    for x, y, a in [(-0.17, 0.1, 0.3), (0.18, 0.11, 1.2), (0.0, -0.15, 2.0)]:
        out.append(momo(Vector(loc) + Vector((x * r / 0.42, y * r / 0.42, 0.07)), mr, kind, a))
    return out
