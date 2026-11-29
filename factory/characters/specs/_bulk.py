"""Body-shape helpers for Part B specs (not a character). Call BEFORE kit.shell(): shells copy the body.

    fatten(kit, girth=1.35, belly=0.14, limbs=1.25, chest=1.15)
        Inflates the skinned mannequin itself (the skeleton is untouched, so every animation still works):
        torso girth peaks at belly height, belly pushes forward, thighs / upper arms / forearms get thicker.
    section(kit, z) -> (cx, cy, half_x, front_y_offset, back_y_offset)
        Measures the (fattened) body at height z so belts, ties and buttons can be placed on its surface.
"""
import math

from mathutils import Vector

TORSO = ("DEF-spine", "DEF-hips")
LIMBS = {"DEF-thigh.L": 1.0, "DEF-thigh.R": 1.0, "DEF-upper_arm.L": 0.9, "DEF-upper_arm.R": 0.9,
         "DEF-forearm.L": 0.6, "DEF-forearm.R": 0.6, "DEF-shin.L": 0.45, "DEF-shin.R": 0.45, "DEF-neck": 0.7}


def fatten(kit, girth=1.35, belly=0.14, limbs=1.25, chest=1.15):
    body = kit.body
    mw = body.matrix_world
    mwi = mw.inverted()
    names = {g.index: g.name for g in body.vertex_groups}
    spine = kit.bone_head("DEF-spine.001")
    hips = kit.bone_head("DEF-hips")
    top = kit.bone_head("DEF-spine.003")
    f = kit.forward
    zc = spine.z + 0.03          # belly peak
    segs = {b: (kit.bone_head(b), kit.bone_tail(b)) for b in LIMBS}
    for v in body.data.vertices:
        w = {}
        for g in v.groups:
            n = names.get(g.group)
            if n:
                w[n] = g.weight
        p = mw @ v.co
        wt = sum(x for n, x in w.items() if n.startswith(TORSO))
        if wt > 0.0:
            axis = Vector((spine.x, spine.y, p.z))
            d = p - axis
            prof = math.exp(-((p.z - zc) / (0.30 if p.z > zc else 0.40)) ** 2)  # belly band (long towards the hips)
            chest_k = max(0.0, min(1.0, (p.z - zc) / max(0.05, top.z - zc)))  # 0 at belly, 1 at chest
            s = 1.0 + (girth - 1.0) * wt * (0.3 + 0.7 * prof)
            if p.z > zc:   # taper from the belly to a (less) broad chest
                s = s + ((1.0 + (chest - 1.0) * wt) - s) * chest_k
            d.x *= s
            d.y *= s
            fd = d.dot(f)
            if fd > 0.0:   # belly: push the front out, strongest at the centre line
                side = abs(d.dot(kit.right))
                d += f * belly * prof * wt * min(1.0, fd / 0.08) * math.exp(-(side / 0.22) ** 2)
            p = axis + d
        for b, k in LIMBS.items():
            wb = w.get(b, 0.0)
            if wb <= 0.0:
                continue
            a, c = segs[b]
            ab = c - a
            t = max(0.0, min(1.0, (p - a).dot(ab) / max(1e-6, ab.length_squared)))
            q = a + ab * t
            taper = 1.0 - 0.35 * t if b.startswith("DEF-thigh") else 1.0   # thick at the hip, less at the knee
            if b.startswith("DEF-thigh"):
                taper += (girth - 1.0) * 0.9 * (1.0 - t) ** 2 / max(0.01, limbs - 1.0)
            p = q + (p - q) * (1.0 + (limbs - 1.0) * wb * k * taper)
        v.co = mwi @ p
    body.data.update()


def section(kit, z, band=0.03):
    """Body cross-section at height z (world): centre x/y, half width, front and back distance along forward."""
    mw = kit.body.matrix_world
    spine = kit.bone_head("DEF-spine.001")
    f, r = kit.forward, kit.right
    names = {g.index: g.name for g in kit.body.vertex_groups}
    xs, fs = [], []
    for v in kit.body.data.vertices:
        p = mw @ v.co
        if abs(p.z - z) > band:
            continue
        wt = sum(g.weight for g in v.groups if names.get(g.group, "").startswith(TORSO))
        if wt < 0.5:
            continue
        d = p - Vector((spine.x, spine.y, p.z))
        xs.append(d.dot(r))
        fs.append(d.dot(f))
    if not xs:
        return spine.x, spine.y, 0.15, 0.12, 0.12
    half_x = max(abs(min(xs)), abs(max(xs)))
    return spine.x, spine.y, half_x, max(fs), -min(fs)


def front_point(kit, z, side=0.0, out=0.0):
    """Point on the front surface of the torso at height z (side: metres to the right)."""
    cx, cy, hx, fr, bk = section(kit, z)
    f, r = kit.forward, kit.right
    edge = 1.0 - min(0.95, (side / max(0.05, hx)) ** 2)
    return Vector((cx, cy, z)) + r * side + f * (fr * math.sqrt(edge) + out)


def band(kit, z, height, mat, bone, pad=0.012, name="band", segments=32):
    """Elliptical ring (belt, hem, cuff) hugging the torso at height z."""
    cx, cy, hx, fr, bk = section(kit, z, band=max(0.03, height * 0.5))
    f = kit.forward
    c = Vector((cx, cy, z)) + f * ((fr - bk) * 0.5)
    o = kit.prim("cylinder", c, (hx + pad, (fr + bk) * 0.5 + pad, height * 0.5), segments=segments, name=name)
    return kit.add_part(o, bone, mat)
