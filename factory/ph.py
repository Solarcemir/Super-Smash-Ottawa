"""Poly Haven downloader for Super Smash Ottawa (stdlib only). Usage: python -I factory/ph.py tier1"""
import json, os, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
UA = {"User-Agent": "SuperSmashOttawaAssetFactory/0.1"}
ROOT = os.getcwd()
A = os.path.join(ROOT, "game", "assets", "ph")

def get_json(u):
    with urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=60) as r:
        return json.load(r)

def dl(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    for _ in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=300) as r, open(dest + ".part", "wb") as f:
                while True:
                    b = r.read(1 << 20)
                    if not b: break
                    f.write(b)
            os.replace(dest + ".part", dest)
            return
        except Exception as e:
            err = e
    print("FAIL", url, err)

def jobs_texture(i):
    f = get_json("https://api.polyhaven.com/files/" + i)
    out = []
    for m, ext in (("Diffuse", "jpg"), ("nor_gl", "jpg"), ("arm", "jpg"), ("Displacement", "png")):
        try:
            d = f[m]["2k"][ext]
        except KeyError:
            print("missing", i, m); continue
        out.append((d["url"], os.path.join(A, "textures", i, os.path.basename(d["url"]))))
    return out

def jobs_hdri(i):
    d = get_json("https://api.polyhaven.com/files/" + i)["hdri"]["2k"]["hdr"]
    return [(d["url"], os.path.join(A, "hdri", i + "_2k.hdr"))]

def jobs_model(i, kind="gltf", base=None):
    f = get_json("https://api.polyhaven.com/files/" + i)[kind]["1k"][kind]
    base = base or os.path.join(A, "models", i)
    out = [(f["url"], os.path.join(base, os.path.basename(f["url"])))]
    for rel, d in f.get("include", {}).items():
        out.append((d["url"], os.path.join(base, rel)))
    return out

TEX = ["forest_ground_04", "rocky_trail", "sparse_grass", "mossy_rock", "forest_leaves_02"]
HDR = ["sunset_forest", "forest_slope", "belfast_sunset_puresky", "kloofendal_48d_partly_cloudy_puresky"]
MOD = ["grass_medium_01", "grass_medium_02", "fern_02", "shrub_03", "shrub_04", "dry_branches_medium_01", "rock_07",
       "rock_09", "stone_01", "rock_moss_set_01", "rock_moss_set_02", "boulder_01", "tree_stump_01", "tree_stump_02",
       "dead_tree_trunk", "moss_01", "nettle_plant"]
if __name__ == "__main__":
    jobs = []
    if sys.argv[1] == "tier1":
        for i in TEX: jobs += jobs_texture(i)
        for i in HDR: jobs += jobs_hdri(i)
        for i in MOD: jobs += jobs_model(i)
    elif sys.argv[1] == "blend":
        for i in sys.argv[2:]:
            jobs += jobs_model(i, "blend", os.path.join(ROOT, "tools", "downloads", "ph_blend", i))
    with ThreadPoolExecutor(8) as ex:
        list(ex.map(lambda j: dl(*j), jobs))
    print("done", len(jobs))
