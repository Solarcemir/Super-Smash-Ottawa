"""Download photographed facade materials (ambientCG, CC0) at 2K and register them in the catalog + CREDITS.
Run: python -I factory/city/fetch_facades.py   (writes game/assets/ambientcg/<id>/*.jpg)"""
import io, json, os, urllib.request, zipfile

UA = {"User-Agent": "SuperSmashOttawaCityFactory/0.1"}
ROOT = os.getcwd()
IDS = ["Facade001", "Facade002", "Facade004", "Facade005", "Facade006", "Facade018A", "Facade019A", "Facade020A"]
WANT = {"Color": "albedo", "NormalGL": "normal", "Roughness": "rough"}


def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=300).read()


meta = json.loads(get("https://ambientcg.com/api/v2/full_json?type=Material&q=facade&limit=60&include=downloadData"))
by_id = {a["assetId"]: a for a in meta["foundAssets"]}
cat_path = os.path.join(ROOT, "game", "assets", "catalog.json")
cat = json.load(open(cat_path))
have = {a["id"] for a in cat["assets"]}
for fid in IDS:
    a = by_id[fid]
    dl = a["downloadFolders"]["default"]["downloadFiletypeCategories"]["zip"]["downloads"]
    link = [d["downloadLink"] for d in dl if d["attribute"] == "2K-JPG"][0]
    out = os.path.join(ROOT, "game", "assets", "ambientcg", fid)
    os.makedirs(out, exist_ok=True)
    maps = {}
    if not all(os.path.exists(os.path.join(out, "%s_2K-JPG_%s.jpg" % (fid, k))) for k in WANT):
        z = zipfile.ZipFile(io.BytesIO(get(link)))
        for n in z.namelist():
            base = os.path.basename(n)
            for k in WANT:
                if base == "%s_2K-JPG_%s.jpg" % (fid, k):
                    open(os.path.join(out, base), "wb").write(z.read(n))
    for k, role in WANT.items():
        maps[role] = "res://assets/ambientcg/%s/%s_2K-JPG_%s.jpg" % (fid, fid, k)
    if fid not in have:
        cat["assets"].append({"id": fid, "kind": "texture", "role": "city_facade", "maps": maps, "resolution": "2k",
                              "license": "CC0", "source": "https://ambientcg.com/a/" + fid,
                              "dimensions_m": [a.get("dimensionX", 0) / 100.0, a.get("dimensionY", 0) / 100.0]})
    print(fid, "ok")
json.dump(cat, open(cat_path, "w"), indent=1)
cp = os.path.join(ROOT, "game", "cities", "CREDITS.md")
txt = open(cp, encoding="utf-8").read() if os.path.exists(cp) else "# Credits\n"
line = "- Facade textures: ambientCG (https://ambientcg.com), CC0 1.0: " + ", ".join(IDS) + "\n"
if "ambientCG" not in txt:
    open(cp, "w", encoding="utf-8").write(txt.rstrip("\n") + "\n" + line)
