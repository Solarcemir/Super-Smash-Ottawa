"""blender -b --python factory/thumb.py -- out.png a.glb [b.glb ...]  (side by side, Eevee)"""
import bpy, sys, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
out, files = a[0], a[1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
x = 0.0; top = 0
for f in files:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f)
    new = [o for o in bpy.data.objects if o not in before]
    mn = Vector((1e9,)*3); mx = Vector((-1e9,)*3)
    for o in new:
        if o.type == 'MESH':
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c); mn = Vector(map(min, mn, w)); mx = Vector(map(max, mx, w))
    w = mx.x - mn.x
    for o in new:
        if o.parent is None: o.location.x += x - (mn.x + mx.x) / 2
    x += w * 1.1; top = max(top, mx.z)
cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); bpy.context.scene.collection.objects.link(cam)
cam.data.type = 'ORTHO'; cam.data.ortho_scale = max(top * 1.15, x * 0.75 if x else 1) * 1.0
cam.location = (x / 2 - (x*0.05), -100, top / 2); cam.rotation_euler = (math.pi / 2, 0, 0)
cam.data.ortho_scale = max(top * 1.1, x * 0.56)
bpy.context.scene.camera = cam
sun = bpy.data.objects.new("s", bpy.data.lights.new("s", 'SUN')); bpy.context.scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(60), 0, math.radians(30)); sun.data.energy = 4
w = bpy.data.worlds.new("w"); w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.45, 0.6, 1)
bpy.context.scene.world = w
s = bpy.context.scene; s.render.resolution_x = 1600; s.render.resolution_y = 800
s.render.filepath = out
try: s.render.engine = 'BLENDER_EEVEE'
except Exception: s.render.engine = 'BLENDER_EEVEE_NEXT'
bpy.ops.render.render(write_still=True)
