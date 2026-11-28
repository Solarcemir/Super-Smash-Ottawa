"""Blender: blender -b x.blend --python factory/export_tree.py -- <outdir> <result.json> <src>:<out_name>:<budget>[:nodead] ...
Copies a source LOD object, decimates it per material to a tri budget (needle/leaf cards get the bulk),
exports .glb, post-processes alpha to MASK, records tris and height."""
import bpy, sys, json, os, struct
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
outdir, resjson, jobs = args[0], args[1], args[2:]
os.makedirs(outdir, exist_ok=True)
res = json.load(open(resjson)) if os.path.exists(resjson) else {}
CARD = ("twig", "leaves", "needle", "leaf")

def tris(o):
    me = o.data; me.calc_loop_triangles(); return len(me.loop_triangles)

def sel(o):
    for x in bpy.context.view_layer.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o

def decimate(o, target):
    n = tris(o)
    if n <= target: return
    m = o.modifiers.new("d", 'DECIMATE'); m.ratio = max(target / n, 0.002)
    sel(o); bpy.ops.object.modifier_apply(modifier=m.name)

import bmesh, random
def thin_islands(o, target, grow=True):
    """Keep random whole connected islands (twig cards / branches) up to ~target tris; scale kept ones up a bit."""
    n = tris(o)
    if n <= target: return
    random.seed(7)
    bm = bmesh.new(); bm.from_mesh(o.data); bmesh.ops.triangulate(bm, faces=bm.faces[:])
    seen = set(); isl = []
    for f in bm.faces:
        if f.index in seen: continue
        st = [f]; seen.add(f.index); cur = []
        while st:
            x = st.pop(); cur.append(x)
            for e in x.edges:
                for g in e.link_faces:
                    if g.index not in seen: seen.add(g.index); st.append(g)
        isl.append(cur)
    random.shuffle(isl)
    keep = []; tot = 0
    for c in isl:
        if tot + len(c) <= target * 1.05 or not keep:
            keep.append(c); tot += len(c)
    keepf = set(f for c in keep for f in c)
    if grow:
        sc = min((n / max(tot, 1)) ** 0.3, 2.0)
        for c in keep:
            vs = set(v for f in c for v in f.verts)
            ctr = sum((v.co for v in vs), Vector()) / len(vs)
            for v in vs: v.co = ctr + (v.co - ctr) * sc
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keepf], context='FACES')
    bm.to_mesh(o.data); bm.free(); o.data.update()

def build(src, budget, far):
    s = bpy.data.objects[src]
    o = s.copy(); o.data = s.data.copy(); bpy.context.scene.collection.objects.link(o)
    o.location = (0, 0, 0); o.parent = None
    for m in list(o.modifiers): o.modifiers.remove(m)
    sel(o)
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.separate(type='MATERIAL'); bpy.ops.object.mode_set(mode='OBJECT')
    parts = [p for p in bpy.context.selected_objects]
    if o not in parts: parts.append(o)
    share = {"trunk": 0.08, "bark": 0.15, "branch": 0.15, "dead": 0.0 if far else 0.02}
    rest = 1.0
    plan = []
    for p in parts:
        nm = p.data.materials[0].name if p.data.materials and p.data.materials[0] else ""
        kind = next((k for k in share if k in nm), None)
        plan.append((p, kind))
    used = sum(share[k] for _, k in plan if k)
    for p, kind in plan:
        if kind == "dead" and far:
            bpy.data.objects.remove(p); continue
        t = int(budget * (share[kind] if kind else (1 - used) ))
        if kind == "trunk": decimate(p, max(t, 150))
        else: thin_islands(p, max(t, 60))
    parts = [p for p, k in plan if p.name in bpy.data.objects]
    for x in bpy.context.view_layer.objects: x.select_set(False)
    for p in parts: p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    return bpy.context.view_layer.objects.active

def fix_alpha(path):
    d = open(path, "rb").read()
    L = struct.unpack("<I", d[12:16])[0]
    js = json.loads(d[20:20 + L]); rest = d[20 + L:]
    for m in js.get("materials", []):
        if m.get("alphaMode") == "BLEND":
            m["alphaMode"] = "MASK"; m["alphaCutoff"] = 0.5
        m["doubleSided"] = True if m.get("alphaMode") == "MASK" else m.get("doubleSided", False)
    b = json.dumps(js, separators=(",", ":")).encode(); b += b" " * (-len(b) % 4)
    out = d[:12] + struct.pack("<I", len(b)) + d[16:20] + b + rest
    out = out[:8] + struct.pack("<I", len(out)) + out[12:]
    open(path, "wb").write(out)

for job in jobs:
    f = job.split(":"); src, name, budget = f[0], f[1], int(f[2]); nodead = "far" in f[3:]
    keep = set(bpy.data.objects)
    o = build(src, int(budget * (0.93 if nodead else 0.95)), nodead)
    o.name = name
    sel(o)
    path = os.path.join(outdir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    fix_alpha(path)
    res[name] = {"tris": tris(o), "height_m": round(o.dimensions.z, 2), "dims_m": [round(o.dimensions.x, 2), round(o.dimensions.z, 2), round(o.dimensions.y, 2)],
                 "bytes": os.path.getsize(path)}
    print("EXPORTED", name, res[name])
    bpy.data.objects.remove(o)
json.dump(res, open(resjson, "w"), indent=1)
