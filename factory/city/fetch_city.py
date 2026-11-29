"""Fetch a real city (OSM via Overpass + AWS terrain tiles) into game/cities/<name>/ .
Usage: python -I factory/city/fetch_city.py --name ottawa --center 45.4236,-75.7009 --size 1200
       python -I factory/city/fetch_city.py --name x --query "Parliament Hill, Ottawa" --size 1200
stdlib + PIL only. One Overpass query and (optionally) one Nominatim request per city."""
import argparse, json, math, os, struct, sys, time, urllib.parse, urllib.request
from datetime import datetime, timezone

UA = {"User-Agent": "SuperSmashOttawaCityFactory/0.1"}
ROOT = os.getcwd()
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter", "https://overpass.kumi.systems/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter"]
HM_STEP = 4.0   # heightmap spacing in metres
TILE_Z = 15


def http(url, data=None, timeout=240):
    req = urllib.request.Request(url, data=data, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


class Proj:
    def __init__(self, lat0, lon0):
        self.lat0, self.lon0 = lat0, lon0
        self.kx = 111320.0 * math.cos(math.radians(lat0))
        self.kz = 110574.0

    def xz(self, lat, lon):  # +X east, -Z north
        return ((lon - self.lon0) * self.kx, -(lat - self.lat0) * self.kz)


def geocode(q):
    u = "https://nominatim.openstreetmap.org/search?format=json&limit=1&q=" + urllib.parse.quote(q)
    r = json.loads(http(u))
    if not r:
        sys.exit("geocoding found nothing for " + q)
    return float(r[0]["lat"]), float(r[0]["lon"])


def overpass(lat, lon, size, cache):
    path = os.path.join(cache, "overpass.json")
    if os.path.exists(path):
        return json.load(open(path, encoding="utf-8"))
    h = size / 2.0 + 30
    dlat = h / 110574.0
    dlon = h / (111320.0 * math.cos(math.radians(lat)))
    bb = "%f,%f,%f,%f" % (lat - dlat, lon - dlon, lat + dlat, lon + dlon)
    q = """[out:json][timeout:180][bbox:%s];
(
 nwr["building"]; nwr["building:part"];
 way["highway"]; way["railway"~"rail|light_rail|tram|subway"];
 nwr["natural"="water"]; nwr["waterway"="riverbank"]; way["natural"="coastline"];
 nwr["leisure"~"park|garden|pitch|playground|common|golf_course"];
 nwr["landuse"~"grass|forest|recreation_ground|village_green|meadow|cemetery"];
 nwr["natural"~"wood|scrub|grassland"];
 node["natural"="tree"]; node["highway"="street_lamp"];
 nwr["tourism"~"attraction|museum|gallery|viewpoint|hotel"]["name"]; nwr["historic"]["name"];
 nwr["amenity"~"townhall|place_of_worship|university|library|theatre|courthouse"]["name"];
 node["office"]["name"]; node["shop"]["name"]; node["amenity"]["name"]; node["brand"]; node["tourism"]["name"];
 way["office"]["name"]["building"!~"."]; way["shop"]["name"]["building"!~"."];
);
out geom;""" % bb
    body = urllib.parse.urlencode({"data": q}).encode()
    last = None
    for ep in OVERPASS * 4:
        try:
            print("overpass:", ep)
            raw = http(ep, body, 300)
            d = json.loads(raw)
            os.makedirs(cache, exist_ok=True)
            open(path, "wb").write(raw)
            return d
        except Exception as e:
            last = e
            print("  failed:", e)
            time.sleep(25)
    sys.exit("overpass failed: %s" % last)


def area2(r):
    return sum(r[i][0] * r[(i + 1) % len(r)][1] - r[(i + 1) % len(r)][0] * r[i][1] for i in range(len(r)))


def dedupe(r):
    out = []
    for p in r:
        if not out or abs(p[0] - out[-1][0]) > 0.05 or abs(p[1] - out[-1][1]) > 0.05:
            out.append(p)
    if len(out) > 1 and abs(out[0][0] - out[-1][0]) < 0.05 and abs(out[0][1] - out[-1][1]) < 0.05:
        out.pop()
    return out


def simplify_ring(r, tol=0.4):
    """Drop nearly collinear vertices of a closed ring (single pass)."""
    r = dedupe(r)
    if len(r) <= 3:
        return r
    out = []
    n = len(r)
    for i in range(n):
        a, b, c = r[i - 1], r[i], r[(i + 1) % n]
        l = math.hypot(c[0] - a[0], c[1] - a[1])
        d = abs((c[0] - a[0]) * (a[1] - b[1]) - (a[0] - b[0]) * (c[1] - a[1])) / l if l > 1e-6 else 0
        if d >= tol:
            out.append(b)
    return out if len(out) >= 3 else r


def simplify_line(pts, tol=0.5):
    if len(pts) < 3:
        return pts
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        a, b = stack.pop()
        pa, pb = pts[a], pts[b]
        dx, dy = pb[0] - pa[0], pb[1] - pa[1]
        l = math.hypot(dx, dy) or 1e-9
        md, mi = 0, -1
        for i in range(a + 1, b):
            d = abs(dx * (pa[1] - pts[i][1]) - (pa[0] - pts[i][0]) * dy) / l
            if d > md:
                md, mi = d, i
        if md > tol:
            keep[mi] = True
            stack += [(a, mi), (mi, b)]
    return [p for p, k in zip(pts, keep) if k]


def point_in_ring(x, y, r):
    ins = False
    j = len(r) - 1
    for i in range(len(r)):
        if (r[i][1] > y) != (r[j][1] > y) and x < (r[j][0] - r[i][0]) * (y - r[i][1]) / (r[j][1] - r[i][1]) + r[i][0]:
            ins = not ins
        j = i
    return ins


def join_rings(segs):
    """Join open way pieces into closed rings by matching endpoints."""
    segs = [list(s) for s in segs if len(s) >= 2]
    rings = []

    def same(a, b):
        return abs(a[0] - b[0]) < 0.2 and abs(a[1] - b[1]) < 0.2

    while segs:
        cur = segs.pop(0)
        guard = 0
        while not same(cur[0], cur[-1]) and guard < 10000:
            guard += 1
            for i, s in enumerate(segs):
                if same(cur[-1], s[0]):
                    cur += s[1:]; segs.pop(i); break
                if same(cur[-1], s[-1]):
                    cur += s[::-1][1:]; segs.pop(i); break
                if same(cur[0], s[-1]):
                    cur = s[:-1] + cur; segs.pop(i); break
                if same(cur[0], s[0]):
                    cur = s[::-1][:-1] + cur; segs.pop(i); break
            else:
                break
        if len(cur) >= 4 and same(cur[0], cur[-1]):
            rings.append(cur[:-1])
    return rings


def parse_len(v):
    if v is None:
        return None
    try:
        s = str(v).lower().replace(",", ".").strip()
        if s.endswith("ft") or s.endswith("'"):
            return float("".join(c for c in s if c in "0123456789.")) * 0.3048
        return float("".join(c for c in s.split()[0] if c in "0123456789.-"))
    except Exception:
        return None


def element_rings(e, P):
    """Return list of (outer_ring, [inner rings]) in local metres."""
    def pts(g):
        return [P.xz(p["lat"], p["lon"]) for p in g]
    if e["type"] == "way" and "geometry" in e:
        g = pts(e["geometry"])
        if len(g) >= 4 and abs(g[0][0] - g[-1][0]) < 0.2 and abs(g[0][1] - g[-1][1]) < 0.2:
            return [(g[:-1], [])]
        return []
    if e["type"] == "relation":
        outers, inners = [], []
        for m in e.get("members", []):
            if m.get("type") == "way" and "geometry" in m:
                (inners if m.get("role") == "inner" else outers).append(pts(m["geometry"]))
        o = join_rings(outers)
        i = join_rings(inners)
        res = []
        for ring in o:
            holes = [h for h in i if point_in_ring(h[0][0], h[0][1], ring)]
            res.append((ring, holes))
        return res
    return []


def tile_xy(lat, lon, z):
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n
    return x, y


def fetch_heightmap(lat0, lon0, size, P, cache):
    from PIL import Image
    n = int(round(size / HM_STEP)) + 1
    half = size / 2.0
    corners = []
    for sx in (-half, half):
        for sz in (-half, half):
            corners.append(tile_xy(lat0 - sz / P.kz, lon0 + sx / P.kx, TILE_Z))
    x0, x1 = int(min(c[0] for c in corners)), int(max(c[0] for c in corners))
    y0, y1 = int(min(c[1] for c in corners)), int(max(c[1] for c in corners))
    imgs = {}
    for ty in range(y0, y1 + 1):
        for tx in range(x0, x1 + 1):
            p = os.path.join(cache, "terrarium_%d_%d_%d.png" % (TILE_Z, tx, ty))
            if not os.path.exists(p):
                url = "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/%d/%d/%d.png" % (TILE_Z, tx, ty)
                try:
                    open(p, "wb").write(http(url, None, 60))
                except Exception as e:
                    print("tile failed", url, e)
                    continue
            imgs[(tx, ty)] = Image.open(p).convert("RGB").load()

    def elev(lat, lon):
        fx, fy = tile_xy(lat, lon, TILE_Z)
        px, py = fx * 256.0 - 0.5, fy * 256.0 - 0.5
        ix, iy = math.floor(px), math.floor(py)
        acc = 0.0
        wsum = 0.0
        for dy in (0, 1):
            for dx in (0, 1):
                gx, gy = ix + dx, iy + dy
                t = imgs.get((gx // 256, gy // 256))
                if t is None:
                    continue
                r, g, b = t[gx % 256, gy % 256]
                h = r * 256.0 + g + b / 256.0 - 32768.0
                if h < -200.0:  # nodata pixels (sea) -> sea level
                    h = 0.0
                w = (1 - abs(px - gx)) * (1 - abs(py - gy))
                acc += h * w
                wsum += w
        return acc / wsum if wsum > 0 else None

    hs = []
    for j in range(n):
        for i in range(n):
            x, z = -half + i * HM_STEP, -half + j * HM_STEP
            hs.append(elev(lat0 - z / P.kz, lon0 + x / P.kx))
    ok = [h for h in hs if h is not None]
    if not ok:
        return n, [0.0] * (n * n), False
    mean = sum(ok) / len(ok)
    return n, [(h if h is not None else mean) for h in hs], True


ROAD_W = {"motorway": 14, "motorway_link": 7, "trunk": 12, "trunk_link": 6, "primary": 11, "primary_link": 6, "secondary": 10,
          "secondary_link": 5.5, "tertiary": 8.5, "tertiary_link": 5, "residential": 7, "unclassified": 7, "living_street": 6,
          "service": 4.5, "pedestrian": 5, "footway": 2, "cycleway": 2.5, "path": 1.8, "steps": 2, "track": 3.5, "busway": 6}
FOOT = {"footway", "path", "steps", "pedestrian", "cycleway", "track"}
SKIP_HW = {"proposed", "construction", "corridor", "elevator", "platform", "bus_stop", "raceway"}


def fallback_height(tags):
    b = tags.get("building", "yes")
    if b in ("house", "detached", "semidetached_house", "terrace", "bungalow"):
        return 7.0
    if b in ("cabin", "hut", "shed", "garage", "garages", "carport", "roof", "kiosk"):
        return 3.5
    if b in ("apartments", "dormitory", "residential"):
        return 15.0
    if b in ("commercial", "retail", "office", "hotel", "supermarket", "hospital", "university", "school", "civic", "public"):
        return 12.0
    if b in ("industrial", "warehouse", "barn"):
        return 8.0
    if b in ("church", "cathedral", "chapel"):
        return 14.0
    return 9.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--name", required=True)
    ap.add_argument("--center")
    ap.add_argument("--query")
    ap.add_argument("--size", type=float, default=1200)
    a = ap.parse_args()
    cache = os.path.join(ROOT, "tools", "downloads", "city", a.name)
    out_dir = os.path.join(ROOT, "game", "cities", a.name)
    os.makedirs(cache, exist_ok=True)
    os.makedirs(out_dir, exist_ok=True)
    if a.center:
        lat, lon = [float(v) for v in a.center.split(",")]
    elif a.query:
        gp = os.path.join(cache, "geocode.json")
        if os.path.exists(gp):
            lat, lon = json.load(open(gp))
        else:
            lat, lon = geocode(a.query)
            json.dump([lat, lon], open(gp, "w"))
            time.sleep(1.1)
    else:
        sys.exit("need --center or --query")
    P = Proj(lat, lon)
    half = a.size / 2.0
    t0 = time.time()
    data = overpass(lat, lon, a.size, cache)
    els = data.get("elements", [])
    print("overpass elements:", len(els), "%.1fs" % (time.time() - t0))

    def inside(x, z, m=60):
        return abs(x) <= half + m and abs(z) <= half + m

    def ring_ok(r):
        return any(inside(p[0], p[1]) for p in r)

    buildings, parts = [], []
    roads, rails, water, parks, trees, lamps, landmarks = [], [], [], [], [], [], []
    pois = []
    for e in els:
        t = e.get("tags", {})
        et = e["type"]
        poi = t.get("name") or t.get("brand")
        if poi and any(k in t for k in ("office", "shop", "amenity", "brand", "tourism", "craft")) and "building" not in t:
            if et == "node":
                px, pz = P.xz(e["lat"], e["lon"])
            elif "geometry" in e and e["geometry"]:
                gq = [P.xz(q["lat"], q["lon"]) for q in e["geometry"]]
                px, pz = sum(q[0] for q in gq) / len(gq), sum(q[1] for q in gq) / len(gq)
            else:
                px = None
            if px is not None and inside(px, pz, 0):
                pois.append({"p": (px, pz), "n": t.get("brand") or t["name"], "nm": t.get("name"), "k": t.get("office") or t.get("shop") or t.get("amenity") or t.get("tourism") or "", "op": t.get("operator")})
        if et == "node":
            x, z = P.xz(e["lat"], e["lon"])
            if not inside(x, z, 0):
                continue
            if t.get("natural") == "tree":
                trees.append([round(x, 1), round(z, 1)])
            elif t.get("highway") == "street_lamp":
                lamps.append([round(x, 1), round(z, 1)])
            if t.get("name") and (t.get("tourism") or t.get("historic") or t.get("amenity")):
                landmarks.append({"name": t["name"], "p": [round(x, 1), round(z, 1)]})
            continue
        if "highway" in t and et == "way" and "geometry" in e:
            hw = t["highway"]
            if hw in SKIP_HW or t.get("area") == "yes":
                continue
            if hw not in ROAD_W:
                hw = "unclassified"
            lay = parse_len(t.get("layer"))
            if t.get("tunnel") in ("yes", "building_passage", "culvert") or (lay is not None and lay < 0):
                continue
            pts = [P.xz(p["lat"], p["lon"]) for p in e["geometry"]]
            if not any(inside(p[0], p[1], 0) for p in pts):
                continue
            w = parse_len(t.get("width"))
            if w is None:
                w = ROAD_W.get(hw, 6)
                ln = parse_len(t.get("lanes"))
                if ln and hw not in FOOT:
                    w = max(w, ln * 3.4)
            w = max(1.0, min(w, 30))
            roads.append({"id": e["id"], "t": hw, "w": round(w, 1), "bridge": t.get("bridge", "no") != "no",
                          "oneway": t.get("oneway") == "yes", "nodes": e.get("nodes", []), "pts": simplify_line(pts, 0.4)})
            continue
        if "railway" in t and et == "way" and "geometry" in e and t.get("tunnel") != "yes":
            pts = [P.xz(p["lat"], p["lon"]) for p in e["geometry"]]
            if any(inside(p[0], p[1], 0) for p in pts):
                rails.append(simplify_line(pts, 0.5))
            continue
        if "building" in t or "building:part" in t:
            for outer, holes in element_rings(e, P):
                if not ring_ok(outer) or abs(area2(outer)) < 12:
                    continue
                ring = simplify_ring(outer)
                if len(ring) < 3:
                    continue
                h = parse_len(t.get("height"))
                lv = parse_len(t.get("building:levels"))
                if h is None and lv is not None:
                    h = lv * 3.2
                mh = parse_len(t.get("min_height"))
                if mh is None and parse_len(t.get("building:min_level")) is not None:
                    mh = parse_len(t["building:min_level"]) * 3.2
                known = h is not None
                if h is None:
                    h = fallback_height(t)
                mh = mh or 0.0
                if h < mh + 2:
                    h = mh + 3
                b = {"id": e["id"], "r": [[round(p[0], 1), round(p[1], 1)] for p in ring], "h": round(h, 1), "m": round(mh, 1), "k": 1 if known else 0}
                bt = t.get("building")
                if bt in ("house", "detached", "residential", "semidetached_house", "terrace", "bungalow"):
                    b["c"] = "h"
                elif bt in ("commercial", "retail", "office", "hotel", "supermarket", "civic", "public", "university"):
                    b["c"] = "c"
                if t.get("name") and "building:part" not in t:
                    cx = sum(p[0] for p in ring) / len(ring)
                    cz = sum(p[1] for p in ring) / len(ring)
                    landmarks.append({"name": t["name"], "p": [round(cx, 1), round(cz, 1)], "h": round(h, 1)})
                tg = {}
                for k, key in (("building:colour", "wc"), ("building:color", "wc"), ("roof:colour", "rc"), ("roof:color", "rc"),
                               ("building:material", "wm"), ("roof:material", "rm"), ("roof:shape", "rs"), ("name", "nm"),
                               ("brand", "br"), ("operator", "op"), ("building", "bt"), ("building:architecture", "ar")):
                    if t.get(k) and key not in tg:
                        tg[key] = t[k]
                rh, rl = parse_len(t.get("roof:height")), parse_len(t.get("roof:levels"))
                if rh is None and rl is not None:
                    rh = rl * 3.0
                if rh is not None:
                    tg["rh"] = round(rh, 1)
                if tg:
                    b["tg"] = tg
                (parts if "building:part" in t else buildings).append(b)
            continue
        iswater = t.get("natural") == "water" or t.get("waterway") == "riverbank"
        ispark = t.get("leisure") in ("park", "garden", "pitch", "playground", "common", "golf_course") or t.get("landuse") in (
            "grass", "forest", "recreation_ground", "village_green", "meadow", "cemetery") or t.get("natural") in ("wood", "scrub", "grassland")
        if iswater or ispark:
            for outer, holes in element_rings(e, P):
                if not ring_ok(outer):
                    continue
                rec = {"r": [[round(p[0], 1), round(p[1], 1)] for p in simplify_ring(outer, 0.8)]}
                if len(rec["r"]) < 3:
                    continue
                if iswater:
                    water.append(rec)
                else:
                    rec["wood"] = t.get("natural") == "wood" or t.get("landuse") == "forest"
                    parks.append(rec)
            continue
        if t.get("name") and (t.get("tourism") or t.get("historic") or t.get("amenity")) and et == "way" and "geometry" in e:
            g = [P.xz(p["lat"], p["lon"]) for p in e["geometry"]]
            cx, cz = sum(p[0] for p in g) / len(g), sum(p[1] for p in g) / len(g)
            if inside(cx, cz, 0):
                landmarks.append({"name": t["name"], "p": [round(cx, 1), round(cz, 1)]})

    # buildings that have parts: render the parts only
    pb = [(sum(p[0] for p in b["r"]) / len(b["r"]), sum(p[1] for p in b["r"]) / len(b["r"])) for b in parts]
    final = []
    dropped = 0
    for b in buildings:
        xs = [p[0] for p in b["r"]]
        zs = [p[1] for p in b["r"]]
        x0, x1, z0, z1 = min(xs), max(xs), min(zs), max(zs)
        has = False
        for (cx, cz) in pb:
            if x0 <= cx <= x1 and z0 <= cz <= z1 and point_in_ring(cx, cz, b["r"]):
                has = True
                break
        if has:
            dropped += 1
            if b.get("tg"):  # parts inherit the parent's identity (name, colours) where they have none
                for q in parts:
                    cx = sum(p[0] for p in q["r"]) / len(q["r"]); cz = sum(p[1] for p in q["r"]) / len(q["r"])
                    if x0 <= cx <= x1 and z0 <= cz <= z1 and point_in_ring(cx, cz, b["r"]):
                        q.setdefault("tg", {})
                        for k, v in b["tg"].items():
                            q["tg"].setdefault(k, v)
                        q["pid"] = b["id"]
        else:
            final.append(b)
    final += parts
    # POIs inside a footprint -> signage candidates (largest/highest part wins)
    npoi = 0
    for po in pois:
        best = None
        for b in final:
            xs = [p[0] for p in b["r"]]; zs = [p[1] for p in b["r"]]
            if min(xs) <= po["p"][0] <= max(xs) and min(zs) <= po["p"][1] <= max(zs) and point_in_ring(po["p"][0], po["p"][1], b["r"]):
                if best is None or b["h"] > best["h"]:
                    best = b
        if best is None and po["k"] in ("company", "office", "consulting", "it", "government", "insurance", "financial", "lawyer", "yes"):
            # an office POI mapped on the street side of a building: nearest footprint within 12 m
            bd = 12.0
            for b in final:
                if b["h"] < 12 or b.get("m", 0) > 0.5:
                    continue
                r = b["r"]
                for i in range(len(r)):
                    ax, ay = r[i]; bx, by = r[(i + 1) % len(r)]
                    dx, dy = bx - ax, by - ay
                    l2 = dx * dx + dy * dy or 1e-9
                    u = max(0.0, min(1.0, ((po["p"][0] - ax) * dx + (po["p"][1] - ay) * dy) / l2))
                    dd = math.hypot(po["p"][0] - ax - u * dx, po["p"][1] - ay - u * dy)
                    if dd < bd:
                        bd, best = dd, b
        if best is not None:
            sg = best.setdefault("sg", [])
            if po["n"] not in [q["n"] for q in sg] and len(sg) < 12:
                sg.append({"n": po["n"], "k": po["k"]})
                npoi += 1
    print("poi signage:", npoi, "of", len(pois))

    # sidewalk gaps at junctions + simplified road graph
    nodew = {}
    for r in roads:
        for nid in r["nodes"]:
            nodew.setdefault(nid, []).append((r["id"], r["w"], r["t"]))
    pos2n = {}
    for e in els:
        if e["type"] == "way" and "highway" in e.get("tags", {}) and "geometry" in e:
            for nid, g in zip(e.get("nodes", []), e["geometry"]):
                if len(nodew.get(nid, [])) >= 2:
                    p = P.xz(g["lat"], g["lon"])
                    pos2n[(round(p[0], 1), round(p[1], 1))] = nid
    out_roads = []
    gnodes, gedges = {}, []

    def gnode(p):
        k = (round(p[0]), round(p[1]))
        if k not in gnodes:
            gnodes[k] = len(gnodes)
        return gnodes[k]

    for r in roads:
        gaps = []
        for i, p in enumerate(r["pts"]):
            nid = pos2n.get((round(p[0], 1), round(p[1], 1)))
            if nid is None:
                continue
            others = [w for (rid, w, ty) in nodew[nid] if rid != r["id"] and ty not in FOOT]
            if others and r["t"] not in FOOT:
                gaps.append([i, round(max(others) / 2 + 1.0, 1)])
        rec = {"t": r["t"], "w": r["w"], "p": [[round(p[0], 1), round(p[1], 1)] for p in r["pts"]]}
        if r["bridge"]:
            rec["b"] = 1
        if r["oneway"]:
            rec["o"] = 1
        if gaps:
            rec["g"] = gaps
        out_roads.append(rec)
        if r["t"] not in FOOT:
            last = 0
            acc = 0.0
            for i in range(1, len(r["pts"])):
                acc += math.dist(r["pts"][i], r["pts"][i - 1])
                p = r["pts"][i]
                if i == len(r["pts"]) - 1 or pos2n.get((round(p[0], 1), round(p[1], 1))) is not None:
                    gedges.append([gnode(r["pts"][last]), gnode(p), round(acc, 1), r["t"]])
                    last = i
                    acc = 0.0
    glist = [None] * len(gnodes)
    for k, i in gnodes.items():
        glist[i] = [k[0], k[1]]

    n, hs, ok = fetch_heightmap(lat, lon, a.size, P, cache)
    print("heightmap %dx%d ok=%s range %.1f..%.1f m" % (n, n, ok, min(hs), max(hs)))
    hmin = min(hs)
    with open(os.path.join(out_dir, "heightmap.bin"), "wb") as f:
        f.write(struct.pack("<%df" % len(hs), *[h - hmin for h in hs]))
    lm = sorted({l["name"]: l for l in landmarks}.values(), key=lambda l: l["name"])
    city = {"meta": {"name": a.name, "lat": lat, "lon": lon, "size_m": a.size,
                     "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                     "sources": ["OpenStreetMap via Overpass API", "AWS Terrain Tiles (Terrarium)"],
                     "hm_n": n, "hm_step": HM_STEP, "hm_base_m": round(hmin, 2), "terrain_ok": ok},
            "buildings": final, "roads": out_roads,
            "rails": [[[round(p[0], 1), round(p[1], 1)] for p in r] for r in rails],
            "water": water, "parks": parks, "trees": trees, "lamps": lamps, "landmarks": lm,
            "graph": {"nodes": glist, "edges": gedges}}
    with open(os.path.join(out_dir, "city.json"), "w") as f:
        json.dump(city, f, separators=(",", ":"))
    open(os.path.join(out_dir, "ATTRIBUTION.md"), "w", encoding="utf-8").write(
        "# Attribution (%s)\n\nMap data © OpenStreetMap contributors, licensed under the ODbL (https://www.openstreetmap.org/copyright).\n\n"
        "Terrain: AWS Terrain Tiles (Terrarium), https://registry.opendata.aws/terrain-tiles/ (SRTM, 3DEP/NED, GMTED and other public sources; "
        "see https://github.com/tilezen/joerd/blob/master/docs/attribution.md).\n\n"
        "Textures and HDRIs: Poly Haven, CC0.\n" % a.name)
    print("buildings %d (dropped %d with parts, %d parts) roads %d water %d parks %d trees %d lamps %d landmarks %d graph %d/%d" % (
        len(final), dropped, len(parts), len(out_roads), len(water), len(parks), len(trees), len(lamps), len(lm), len(glist), len(gedges)))
    print("city.json KB: %d" % (os.path.getsize(os.path.join(out_dir, "city.json")) // 1024))


if __name__ == "__main__":
    main()
