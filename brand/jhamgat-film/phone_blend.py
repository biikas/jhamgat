# Blender script: renders one shot of 3D phones (RGBA PNG sequence) from a JSON job.
# blender -b -P phone_blend.py -- job.json
import bpy, bmesh, json, sys, math, os
from mathutils import Vector

job = json.load(open(sys.argv[sys.argv.index('--') + 1]))
W, H = job.get('size', [1080, 1920])
N = job['frames']
FIG = job.get('logo', '/Users/mbank/Desktop/group-expenses/brand/png/jhamgat-symbol-1024.png')

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'BLENDER_EEVEE'
sc.render.resolution_x, sc.render.resolution_y = W, H
sc.render.resolution_percentage = job.get('pct', 100)
sc.render.film_transparent = True
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGBA'
sc.view_settings.view_transform = 'Standard'
sc.view_settings.look = 'None'
sc.frame_start, sc.frame_end = 1, N
sc.render.fps = 30
try:
    sc.eevee.taa_render_samples = job.get('samples', 24)
    sc.eevee.use_raytracing = True
except Exception: pass

# world: studio HDRI for reflections, invisible to camera (film transparent)
wd = bpy.data.worlds.new('w'); sc.world = wd; wd.use_nodes = True
nt = wd.node_tree; bg = nt.nodes['Background']
env = nt.nodes.new('ShaderNodeTexEnvironment')
hdr = [p for p in [os.path.join(os.path.dirname(bpy.app.binary_path), '..', 'Resources')] ]
import glob
cands = glob.glob('/Applications/Blender.app/Contents/Resources/*/datafiles/studiolights/world/studio.exr')
env.image = bpy.data.images.load(cands[0])
nt.links.new(env.outputs['Color'], bg.inputs['Color']); bg.inputs['Strength'].default_value = 0.6

def mat_principled(name, color, metal=0.0, rough=0.3, coat=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1)
    b.inputs['Metallic'].default_value = metal
    b.inputs['Roughness'].default_value = rough
    try: b.inputs['Coat Weight'].default_value = coat
    except Exception: pass
    return m

def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16) / 255 for i in (0, 2, 4)]
    return tuple((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

def rounded_rect(bm, w, h, r, seg=16, z=0.0):
    pts = []
    for cx, cy, a0 in [(w/2-r, h/2-r, 0), (-w/2+r, h/2-r, 90), (-w/2+r, -h/2+r, 180), (w/2-r, -h/2+r, 270)]:
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a), z))
    vs = [bm.verts.new(p) for p in pts]
    return bm.faces.new(vs)

# phone dimensions (display 9:20 to match 1080x2400 screens)
PW, PH, PD, PR = 7.44, 16.2, 0.80, 1.05
SW, SH, SR = 6.90, 15.33, 0.82

frame_col = srgb(job.get('frame', '#2B2F36'))
back_col = srgb(job.get('back', '#05352E'))

def make_phone(idx, seq_dir):
    root = bpy.data.objects.new(f'phone{idx}', None); sc.collection.objects.link(root)
    # body
    me = bpy.data.meshes.new('body'); bm = bmesh.new()
    f = rounded_rect(bm, PW, PH, PR, 20, -PD/2)
    ext = bmesh.ops.extrude_face_region(bm, geom=[f])
    bmesh.ops.translate(bm, vec=(0, 0, PD), verts=[v for v in ext['geom'] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    body = bpy.data.objects.new('body', me); sc.collection.objects.link(body); body.parent = root
    bev = body.modifiers.new('bev', 'BEVEL'); bev.width = 0.16; bev.segments = 8; bev.limit_method = 'ANGLE'
    body.data.materials.append(mat_principled('frame', frame_col, metal=1.0, rough=0.22))
    for p in body.data.polygons: p.use_smooth = True
    # front glass (black)
    me = bpy.data.meshes.new('glass'); bm = bmesh.new(); rounded_rect(bm, PW-0.22, PH-0.22, PR-0.1, 20, PD/2+0.002); bm.to_mesh(me); bm.free()
    g = bpy.data.objects.new('glass', me); sc.collection.objects.link(g); g.parent = root
    g.data.materials.append(mat_principled('glassm', (0.004, 0.004, 0.005), rough=0.05, coat=1.0))
    # back panel (brand colour) with logo
    me = bpy.data.meshes.new('back'); bm = bmesh.new(); rounded_rect(bm, PW-0.22, PH-0.22, PR-0.1, 20, -PD/2-0.002); bm.to_mesh(me); bm.free()
    bk = bpy.data.objects.new('back', me); sc.collection.objects.link(bk); bk.parent = root
    bk.data.materials.append(mat_principled('backm', back_col, rough=0.28, coat=0.25))
    # logo decal on back
    bpy.ops.mesh.primitive_plane_add(size=1)
    lg = bpy.context.active_object; lg.parent = root
    lg.scale = (3.0 * 870/1024, 3.0, 1); lg.location = (0, 2.4, -PD/2 - 0.006); lg.rotation_euler = (0, math.pi, 0)
    lm = bpy.data.materials.new('logo'); lm.use_nodes = True; n = lm.node_tree.nodes; l = lm.node_tree.links
    tex = n.new('ShaderNodeTexImage'); tex.image = bpy.data.images.load(FIG)
    pb = n['Principled BSDF']; l.new(tex.outputs['Color'], pb.inputs['Base Color']); l.new(tex.outputs['Alpha'], pb.inputs['Alpha'])
    pb.inputs['Roughness'].default_value = 0.4
    lm.surface_render_method = 'BLENDED' if hasattr(lm, 'surface_render_method') else None
    lg.data.materials.append(lm)
    # camera bump on back
    bpy.ops.mesh.primitive_cylinder_add(radius=0.62, depth=0.14, location=(PW/2-1.35, PH/2-1.35, -PD/2-0.07))
    cam1 = bpy.context.active_object; cam1.parent = root
    cam1.data.materials.append(mat_principled('lens', (0.01, 0.01, 0.012), metal=0.5, rough=0.1, coat=1))
    # screen: emission image sequence
    me = bpy.data.meshes.new('screen'); bm = bmesh.new()
    face = rounded_rect(bm, SW, SH, SR, 20, PD/2+0.004)
    uv = bm.loops.layers.uv.new()
    for lp in face.loops:
        x, y = lp.vert.co.x, lp.vert.co.y
        lp[uv].uv = (x / SW + 0.5, y / SH + 0.5)
    bm.to_mesh(me); bm.free()
    s = bpy.data.objects.new('screen', me); sc.collection.objects.link(s); s.parent = root
    sm = bpy.data.materials.new('scr'); sm.use_nodes = True; n = sm.node_tree.nodes; l = sm.node_tree.links
    for x in list(n): n.remove(x)
    out = n.new('ShaderNodeOutputMaterial'); em = n.new('ShaderNodeEmission'); tx = n.new('ShaderNodeTexImage')
    files = sorted(os.listdir(seq_dir))
    img = bpy.data.images.load(os.path.join(seq_dir, files[0]))
    if len(files) > 1:
        img.source = 'SEQUENCE'
        tx.image_user.frame_duration = len(files); tx.image_user.frame_start = 1; tx.image_user.use_auto_refresh = True
    tx.image = img; tx.interpolation = 'Cubic'
    # mix in a little glossy reflection over the display for realism
    gl = n.new('ShaderNodeBsdfGlossy'); gl.inputs['Roughness'].default_value = 0.3
    fr = n.new('ShaderNodeLayerWeight'); fr.inputs['Blend'].default_value = 0.05
    ad = n.new('ShaderNodeAddShader'); mx = n.new('ShaderNodeMixShader')
    l.new(tx.outputs['Color'], em.inputs['Color']); em.inputs['Strength'].default_value = 1.0
    l.new(fr.outputs['Fresnel'], mx.inputs['Fac']); l.new(em.outputs[0], mx.inputs[1]); l.new(em.outputs[0], ad.inputs[0]); l.new(gl.outputs[0], ad.inputs[1]); l.new(ad.outputs[0], mx.inputs[2])
    l.new(mx.outputs[0], out.inputs['Surface'])
    s.data.materials.append(sm)
    return root

def ease_keys(obj, keys):
    for k in keys:
        fr = k['f']
        obj.location = Vector(k.get('loc', [0, 0, 0])); obj.keyframe_insert('location', frame=fr)
        r = k.get('rot', [0, 0, 0]); obj.rotation_euler = [math.radians(a) for a in r]; obj.keyframe_insert('rotation_euler', frame=fr)
        sc_ = k.get('scale', 1.0); obj.scale = (sc_, sc_, sc_); obj.keyframe_insert('scale', frame=fr)
    ad = obj.animation_data
    if ad and ad.action:
        try:
            fcs = ad.action.fcurves
        except AttributeError:
            fcs = [fc for lay in ad.action.layers for st in lay.strips for cb in st.channelbags for fc in cb.fcurves]
        for fc in fcs:
            for kp in fc.keyframe_points:
                kp.interpolation = 'BEZIER'; kp.handle_left_type = kp.handle_right_type = 'AUTO_CLAMPED'
                kp.easing = 'AUTO'

for i, ph in enumerate(job['phones']):
    root = make_phone(i, ph['seq'])
    ease_keys(root, ph['keys'])

# camera
cd = bpy.data.cameras.new('cam'); cd.lens = job.get('lens', 70); cd.sensor_fit = 'VERTICAL'; cd.sensor_height = 36
cam = bpy.data.objects.new('cam', cd); sc.collection.objects.link(cam); sc.camera = cam
cam.location = job.get('cam', [0, 0, 46]); cam.rotation_euler = (0, 0, 0)
if job.get('dof'):
    cd.dof.use_dof = True; cd.dof.focus_distance = cam.location.z; cd.dof.aperture_fstop = job['dof']

# lights: big soft key, two rim strips
def area(name, loc, rot, size, energy, shape='RECTANGLE', sx=None, sy=None):
    ld = bpy.data.lights.new(name, 'AREA'); ld.energy = energy; ld.shape = shape
    ld.size = sx or size; 
    if shape == 'RECTANGLE': ld.size_y = sy or size
    o = bpy.data.objects.new(name, ld); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = [math.radians(a) for a in rot]
    return o
area('key', (-18, 14, 40), (-15, -25, 0), 20, 5000)
area('rimL', (-22, 0, 6), (0, -75, 0), 0, 6000, 'RECTANGLE', 2, 40)
area('rimR', (22, 4, 4), (0, 75, 0), 0, 6000, 'RECTANGLE', 2, 40)
area('top', (0, 26, 10), (-70, 0, 0), 0, 3000, 'RECTANGLE', 30, 2)

if job.get('only'):
    for f in job['only']:
        sc.frame_set(f); sc.render.filepath = job['out'].rstrip('/') + f'/{f:04d}.png'; bpy.ops.render.render(write_still=True)
else:
    sc.render.filepath = job['out'].rstrip('/') + '/'
    bpy.ops.render.render(animation=True)
