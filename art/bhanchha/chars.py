import bpy, sys, math, os, json
sys.path.insert(0, sys.argv[sys.argv.index('--')+1])
from common import *
from chef import *
from bpy_extras.object_utils import world_to_camera_view
OUT = sys.argv[-1]
name, kind, hue, sat, val = os.environ['COOK'].split(':')
FR = 192
s = reset(); s.cycles.samples = 40
load_anims()
arm = build_chef(kind, float(hue), float(sat), float(val))
make_carry(arm, 'Running_A', 'CarryRun'); make_carry(arm, 'Idle_A', 'CarryIdle')
# no shadow catcher: the game draws a soft blob shadow under each cook
cam = camera(s, (0, 0, 1.0), FR, FR, FR / PPU)
bpy.context.view_layer.update()
v = world_to_camera_view(s, cam, Vector((0, 0, 0))); anchor = (v.x * FR, (1 - v.y) * FR)
plan = [('idle', 'Idle_A', 4), ('run', 'Running_A', 8), ('carryIdle', 'CarryIdle', 4), ('carryRun', 'CarryRun', 8), ('chop', 'Use_Item', 8)]
d = f'{OUT}/{name}'; os.makedirs(d, exist_ok=True)
for k in range(8):
    arm.rotation_euler.z = math.radians(90 - k * 45)
    for an, act_name, n in plan:
        act = set_action(arm, act_name)
        a, b = act.frame_range
        for i in range(n):
            s.frame_set(int(round(a + (b - a) * i / n)))
            s.render.filepath = f'{d}/{an}_{k}_{i}.png'
            bpy.ops.render.render(write_still=True)
json.dump({'anchor': anchor, 'frame': FR, 'plan': [(p[0], p[2]) for p in plan]}, open(f'{d}/meta.json', 'w'))
