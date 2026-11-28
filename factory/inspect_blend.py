import bpy, collections
for o in sorted(bpy.data.objects, key=lambda o: o.name):
    if o.type != 'MESH': continue
    me = o.data; me.calc_loop_triangles()
    c = collections.Counter(lt.material_index for lt in me.loop_triangles)
    mats = [(m.name if m else None) for m in me.materials]
    print("OBJ", o.name, len(me.loop_triangles), {mats[k] if k < len(mats) else k: v for k, v in c.items()}, [m.type for m in o.modifiers], tuple(round(x,2) for x in o.dimensions))
