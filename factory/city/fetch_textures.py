"""Download the city Poly Haven textures (CC0, 1k) and register them in the catalog. Run: python -I factory/city/fetch_textures.py"""
import json, os, urllib.request
UA = {"User-Agent": "SuperSmashOttawaCityFactory/0.1"}
ROOT = os.getcwd()
TEX = {
    "red_brick_03": "city_wall_brick", "concrete_wall_008": "city_wall_concrete", "beige_wall_001": "city_wall_plaster",
    "asphalt_02": "city_road", "concrete_pavement": "city_sidewalk", "tarred_gravel": "city_roof", "gravel_concrete_02": "city_ground",
}
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=120)
cat_path = os.path.join(ROOT, "game", "assets", "catalog.json")
cat = json.load(open(cat_path))
have = {a["id"] for a in cat["assets"]}
for tid, role in TEX.items():
    f = json.load(get("https://api.polyhaven.com/files/" + tid))
    maps = {}
    for key, m, ext in (("albedo", "Diffuse", "jpg"), ("normal", "nor_gl", "jpg"), ("orm", "arm", "jpg")):
        d = f[m]["1k"][ext]
        dest = os.path.join(ROOT, "game", "assets", "ph", "textures", tid, os.path.basename(d["url"]))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        if not os.path.exists(dest):
            open(dest, "wb").write(get(d["url"]).read())
        maps[key] = "res://assets/ph/textures/%s/%s" % (tid, os.path.basename(d["url"]))
    if tid not in have:
        cat["assets"].append({"id": tid, "kind": "texture", "role": role, "maps": maps, "resolution": "1k", "license": "CC0", "source": "https://polyhaven.com/a/" + tid})
json.dump(cat, open(cat_path, "w"), indent=1)
print("ok")
