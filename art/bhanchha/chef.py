import bpy, math, bmesh, numpy as np
from mathutils import Vector, Matrix
from common import *

def load_anims():
    for f in ['Rig_Medium_MovementBasic.glb', 'Rig_Medium_General.glb']:
        new = imp(f'{CHAR}/Animations/gltf/Rig_Medium/{f}')
        for o in new: bpy.data.objects.remove(o)

def recolor(objs, hue_to, sat=1.0, val=1.0):
    """Shift green-ish clothing pixels of the character atlas to another hue."""
    import colorsys
    imgs = {n.image for o in objs if o.type=='MESH' for m in o.data.materials if m and m.use_nodes for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and n.image}
    for img in imgs:
        px = np.array(img.pixels[:]).reshape(-1, 4)
        rgb = px[:, :3]
        mx = rgb.max(1); mn = rgb.min(1); d = mx - mn + 1e-6
        r, g, b = rgb[:,0], rgb[:,1], rgb[:,2]
        h = np.where(mx==r, ((g-b)/d) % 6, np.where(mx==g, (b-r)/d + 2, (r-g)/d + 4)) / 6
        s = d / (mx + 1e-6)
        mask = (h > 0.2) & (h < 0.55) & (s > 0.25)
        nh = np.full(h.shape, hue_to)
        ns = np.clip(s * sat, 0, 1); nv = np.clip(mx * val, 0, 1)
        i = np.floor(nh*6).astype(int) % 6; f = nh*6 - np.floor(nh*6)
        p = nv*(1-ns); q = nv*(1-f*ns); t = nv*(1-(1-f)*ns)
        out = np.select([(i==k)[:,None] for k in range(6)], [np.stack(x,1) for x in [(nv,t,p),(q,nv,p),(p,nv,t),(p,q,nv),(t,p,nv),(nv,p,q)]])
        rgb[mask] = out[mask]
        px[:, :3] = rgb
        img.pixels[:] = px.ravel()
        img.pack()

def parent_to_bone(obj, arm, bone):
    pb = arm.pose.bones[bone]
    pm = arm.matrix_world @ pb.matrix @ Matrix.Translation((0, arm.data.bones[bone].length, 0))
    mw = obj.matrix_world.copy()
    obj.parent = arm; obj.parent_type = 'BONE'; obj.parent_bone = bone
    obj.matrix_parent_inverse = pm.inverted()
    obj.matrix_world = mw

def add_hat(arm, head_obj):
    top = max((head_obj.matrix_world @ Vector(c)).z for c in head_obj.bound_box)
    cx = sum((head_obj.matrix_world @ Vector(c)).x for c in head_obj.bound_box)/8
    cy = sum((head_obj.matrix_world @ Vector(c)).y for c in head_obj.bound_box)/8
    white = mat('hat', (0.93, 0.93, 0.92), rough=0.75)
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.36, depth=0.26, location=(cx, cy + 0.04, top - 0.12))
    parts.append(bpy.context.object)
    for k in range(6):
        a = k / 6 * math.tau
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=(cx + math.cos(a)*0.2, cy + 0.04 + math.sin(a)*0.2, top + 0.08))
        parts.append(bpy.context.object)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(cx, cy + 0.04, top + 0.14)); parts.append(bpy.context.object)
    for p in parts:
        bpy.ops.object.select_all(action='DESELECT')
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    hat = bpy.context.object; hat.name = 'ChefHat'
    bpy.ops.object.shade_smooth()
    hat.data.materials.clear(); hat.data.materials.append(white)
    parent_to_bone(hat, arm, 'head')
    return hat

def add_apron(arm, body_obj, color):
    bb = [body_obj.matrix_world @ Vector(c) for c in body_obj.bound_box]
    ymin = min(v.y for v in bb); zmin = min(v.z for v in bb); zmax = max(v.z for v in bb)
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, ymin - 0.01, zmin + (zmax - zmin)*0.42))
    ap = bpy.context.object; ap.name = 'Apron'
    ap.scale = (0.62, 0.05, (zmax - zmin)*0.72)
    bpy.ops.object.transform_apply(scale=True)
    bev = ap.modifiers.new('b', 'BEVEL'); bev.width = 0.04; bev.segments = 3
    ap.data.materials.append(mat('apron', color, rough=0.8))
    parent_to_bone(ap, arm, 'spine')
    return ap

def build_chef(kind, hue, sat=1.0, val=1.0, apron=(0.95, 0.94, 0.9)):
    new = imp(f'{CHAR}/Characters/gltf/{kind}.glb')
    for o in list(new):
        if o.name.startswith('Icosphere') or 'Cape' in o.name or '_Hat' in o.name or ('Hood' in o.name and 'Head' not in o.name):
            new.remove(o); bpy.data.objects.remove(o)
    arm = [o for o in new if o.type == 'ARMATURE'][0]
    recolor(new, hue, sat, val)
    head = [o for o in new if '_Head' in o.name][0]
    body = [o for o in new if '_Body' in o.name][0]
    add_hat(arm, head)
    return arm

def set_action(arm, name):
    act = bpy.data.actions[name]
    ad = arm.animation_data or arm.animation_data_create()
    ad.action = act
    if hasattr(ad, 'action_slot') and len(getattr(act, 'slots', [])):
        ad.action_slot = act.slots[0]
    return act

def fcurves(act):
    if hasattr(act, 'layers') and len(act.layers):
        out = []
        for l in act.layers:
            for st in l.strips:
                for cb in st.channelbags: out += list(cb.fcurves)
        return out
    return list(act.fcurves)

def remove_fc(act, fc):
    if hasattr(act, 'layers') and len(act.layers):
        for l in act.layers:
            for st in l.strips:
                for cb in st.channelbags:
                    if fc in list(cb.fcurves): cb.fcurves.remove(fc); return
    else: act.fcurves.remove(fc)

def aim(arm, bone, d, roll_up=Vector((0, 0, 1))):
    pb = arm.pose.bones[bone]
    head = pb.matrix.translation.copy()
    q = Vector(d).normalized().to_track_quat('Y', 'Z')
    m = q.to_matrix().to_4x4(); m.translation = head
    pb.matrix = m
    bpy.context.view_layer.update()

def make_carry(arm, src, new):
    act = bpy.data.actions[src].copy(); act.name = new
    set_action(arm, new)
    keys = ('upperarm', 'lowerarm', 'wrist', 'hand.')
    for fc in fcurves(act):
        if any(k in fc.data_path for k in keys): remove_fc(act, fc)
    a, b = int(act.frame_range[0]), int(act.frame_range[1])
    s = bpy.context.scene
    for f in range(a, b + 1):
        s.frame_set(f)
        for side, sx in (('l', 1), ('r', -1)):
            aim(arm, f'upperarm.{side}', (sx * 0.35, -0.55, -0.75))
            aim(arm, f'lowerarm.{side}', (-sx * 0.18, -1.0, 0.12))
            aim(arm, f'wrist.{side}', (-sx * 0.1, -1.0, 0.1))
            for bn in (f'upperarm.{side}', f'lowerarm.{side}', f'wrist.{side}'):
                pb = arm.pose.bones[bn]
                pb.keyframe_insert('rotation_quaternion' if pb.rotation_mode == 'QUATERNION' else 'rotation_euler', frame=f)
    return act
