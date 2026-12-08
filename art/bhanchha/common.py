import bpy, math, os
from mathutils import Vector
SRC = os.path.expanduser('~/Documents/Jhamgat-art/bhanchha-src')
CHAR = SRC + '/adventurers/KayKit_Adventurers_2.0_FREE'
REST = SRC + '/restaurant/KayKit_Restaurant_Bits_1.0_FREE/Assets/gltf'
FOOD = SRC + '/food/Models/GLB format'
PITCH = 50.0          # camera tilt from straight-down, degrees
PPU = 64.0            # pixels per Blender unit (a tile is 2 units = 128 px)

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    try:
        prefs = bpy.context.preferences.addons['cycles'].preferences
        prefs.compute_device_type = 'METAL'; prefs.get_devices()
        for d in prefs.devices: d.use = True
        s.cycles.device = 'GPU'
    except Exception as e: print('GPU?', e)
    s.cycles.samples = 48
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.view_settings.view_transform = 'Standard'
    s.view_settings.look = 'None'
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    w = bpy.data.worlds.new('w'); s.world = w; w.use_nodes = True
    bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (1.0, 0.93, 0.85, 1); bg.inputs[1].default_value = 0.55
    sun = bpy.data.lights.new('sun', 'SUN'); sun.energy = 3.2; sun.angle = math.radians(8); sun.color = (1, 0.96, 0.9)
    so = bpy.data.objects.new('sun', sun); s.collection.objects.link(so)
    so.rotation_euler = (math.radians(38), math.radians(-22), math.radians(-28))
    return s

def camera(s, center, w_px, h_px, ortho_units):
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.ortho_scale = ortho_units
    co = bpy.data.objects.new('cam', cam); s.collection.objects.link(co); s.camera = co
    a = math.radians(PITCH)
    d = Vector((0, math.sin(a), -math.cos(a)))
    co.location = Vector(center) - d * 40
    co.rotation_euler = (a, 0, 0)
    cam.clip_end = 200
    s.render.resolution_x = w_px; s.render.resolution_y = h_px; s.render.resolution_percentage = 100
    return co

def imp(path, loc=(0,0,0), rot=0.0, scale=1.0, coll=None):
    before = set(bpy.data.objects)
    if path.endswith('.fbx'): bpy.ops.import_scene.fbx(filepath=path)
    else: bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None or o.parent not in new]
    for r in roots:
        r.location = Vector(loc) + r.location
        r.rotation_mode = 'XYZ'
        r.rotation_euler.z += math.radians(rot)
        r.scale = r.scale * scale
    if coll is not None:
        for o in new:
            for c in list(o.users_collection): c.objects.unlink(o)
            coll.objects.link(o)
    return new

def mat(name, rgb, rough=0.6, emit=0.0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*rgb, 1); b.inputs['Roughness'].default_value = rough
    return m

def srgb(h):
    h = h.lstrip('#'); c = [int(h[i:i+2], 16)/255 for i in (0, 2, 4)]
    return tuple(((x+0.055)/1.055)**2.4 if x > 0.04045 else x/12.92 for x in c)
