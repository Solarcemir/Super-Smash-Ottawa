"""Blender: print armature bones, meshes and actions of a glTF. Usage: blender -b -P inspect_glb.py -- file.glb"""
import sys, bpy
path = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=path)
for o in bpy.data.objects:
    if o.type == "ARMATURE":
        bones = [b.name for b in o.data.bones]
        print("ARMATURE", o.name, len(bones), "bones")
        print("BONES", bones[:80])
        root = [b.name for b in o.data.bones if b.parent is None]
        print("ROOTS", root)
        hb = o.data.bones.get("head") or o.data.bones.get("Head")
    elif o.type == "MESH":
        print("MESH", o.name, len(o.data.vertices), "verts", "dims", tuple(round(d, 2) for d in o.dimensions))
acts = [a.name for a in bpy.data.actions]
print("ACTIONS", len(acts))
print("ACTION_NAMES", acts)
