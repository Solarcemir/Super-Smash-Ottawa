"""Build game/assets/catalog.json + CREDITS.md. Tier-1 assets plus trees from factory/trees.json (if present)."""
import json, os, struct, datetime, glob
import sys; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ph
R = "res://assets/ph/"
ROLE = {"grass_medium_01": "grass", "grass_medium_02": "grass", "fern_02": "fern", "shrub_03": "bush", "shrub_04": "bush",
        "dry_branches_medium_01": "deadwood", "rock_07": "rock_small", "rock_09": "rock_small", "stone_01": "rock_small",
        "rock_moss_set_01": "rock_small", "rock_moss_set_02": "rock_small", "boulder_01": "rock_large",
        "tree_stump_01": "deadwood", "tree_stump_02": "deadwood", "dead_tree_trunk": "deadwood", "moss_01": "ground_cover",
        "nettle_plant": "ground_cover"}
TROLE = {"forest_ground_04": "ground_forest", "rocky_trail": "ground_trail", "sparse_grass": "ground_grass",
         "mossy_rock": "ground_rock", "forest_leaves_02": "ground_forest"}

def info(i):
    try: return ph.get_json("https://api.polyhaven.com/info/" + i)
    except Exception: return {}

def gltf_variants(path):
    g = json.load(open(path))
    acc = g["accessors"]; out = []; total = 0
    def tris(node):
        n = g["nodes"][node]; t = 0
        if "mesh" in n:
            for p in g["meshes"][n["mesh"]]["primitives"]:
                t += acc[p["indices"]]["count"] // 3 if "indices" in p else acc[p["attributes"]["POSITION"]]["count"] // 3
        for c in n.get("children", []): t += tris(c)
        return t
    scene = g["scenes"][g.get("scene", 0)]
    for r in scene["nodes"]:
        n = g["nodes"][r]
        kids = n.get("children", [])
        # a pure grouping root: list children as variants
        items = [(g["nodes"][c]["name"], c) for c in kids] if ("mesh" not in n and kids) else [(n["name"], r)]
        for name, idx in items:
            t = tris(idx); out.append({"node": name, "tris": t}); total += t
    return out, total

def main():
    ph.os.chdir(ph.ROOT)
    assets = []
    for i, role in TROLE.items():
        d = f"game/assets/ph/textures/{i}"
        fs = os.listdir(d); m = {}
        for f in fs:
            fl = f.lower()
            k = "height" if "disp" in fl else "normal" if "nor_gl" in fl else "orm" if "_arm_" in fl else "albedo" if "diff" in fl else None
            if k: m[k] = f"{R}textures/{i}/{f}"
        inf = info(i)
        assets.append({"id": i, "kind": "texture", "role": role, "maps": m, "resolution": "2k", "license": "CC0",
                       "source": "https://polyhaven.com/a/" + i})
    for f in sorted(glob.glob("game/assets/ph/hdri/*.hdr")):
        i = os.path.basename(f)[:-7]
        assets.append({"id": i, "kind": "hdri", "role": "sky", "path": f"{R}hdri/{i}_2k.hdr", "license": "CC0",
                       "source": "https://polyhaven.com/a/" + i})
    for i, role in ROLE.items():
        gl = glob.glob(f"game/assets/ph/models/{i}/*.gltf")
        if not gl: continue
        v, tot = gltf_variants(gl[0]); inf = info(i)
        assets.append({"id": i, "kind": "model", "role": role, "path": f"{R}models/{i}/{os.path.basename(gl[0])}",
                       "dimensions_m": [round(x / 1000, 3) for x in inf.get("dimensions", [])],
                       "polycount": tot, "variants": v, "license": "CC0", "source": "https://polyhaven.com/a/" + i})
    if os.path.exists("factory/trees_res.json"):
        res = json.load(open("factory/trees_res.json"))
        role = {"fir_tree_01": "tree_large", "pine_tree_01": "tree_large", "fir_sapling_medium": "sapling", "tree_small_02": "tree_small"}
        for k in sorted(res):
            if not k.endswith("_near"): continue
            base = k[:-5]; far = res.get(base + "_far")
            src = next(r for r in role if base.startswith(r))
            near = res[k]
            assets.append({"id": base, "kind": "model", "role": role[src], "path": R + "trees/" + k + ".glb",
                           "lods": {"near": R + "trees/" + k + ".glb", "far": R + "trees/" + base + "_far.glb"},
                           "lod_polycount": {"near": near["tris"], "far": far["tris"]}, "polycount": near["tris"],
                           "height_m": near["height_m"], "dimensions_m": near["dims_m"], "alpha": "cutout (MASK, 0.5)",
                           "license": "CC0", "source": "https://polyhaven.com/a/" + src})
    json.dump({"generated": datetime.datetime.now().isoformat(timespec="seconds"), "assets": assets},
              open("game/assets/catalog.json", "w"), indent=1)
    with open("game/assets/CREDITS.md", "w") as f:
        f.write("# Credits\n\nAll assets: CC0, Poly Haven.\n\n")
        for a in assets:
            f.write(f"- {a['id']}: CC0, Poly Haven, https://polyhaven.com/a/{a['id']}\n")
    print(len(assets), "assets")
main()
