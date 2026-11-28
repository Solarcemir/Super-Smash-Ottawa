"""Rudolph / Blinky the Reindeer — anime reindeer with a glowing red nose. Owner: Part A."""
from mathutils import Vector

BROWN = (0.48, 0.3, 0.17)
TAN = (0.85, 0.7, 0.5)
HOOF = (0.12, 0.08, 0.05)
ANTLER = (0.72, 0.58, 0.4)


def build(kit):
    kit.scale_head(1.3)
    kit.paint_body({"head": BROWN, "neck": BROWN, "chest": TAN, "torso": TAN, "hips": BROWN, "upper_arm": BROWN,
                    "forearm": BROWN, "hand": HOOF, "thigh": BROWN, "shin": BROWN, "foot": HOOF})
    f, r = kit.forward, kit.right
    head = kit.head_center()
    hs = getattr(kit, "_head_scale", 1.0)
    kit.anime_eyes(iris=(0.35, 0.2, 0.08), size=0.038, spacing=0.05, height=0.5)
    kit.brows((0.3, 0.18, 0.1), height=0.64)
    kit.mouth((0.35, 0.12, 0.1), height=0.18, width=0.022)
    # Muzzle and the famous glowing nose (its Power: Nose Beam).
    muzzle = kit.surface_point(0.28, 0.0, -0.02)
    kit.add_part(kit.prim("sphere", muzzle, (0.07, 0.06, 0.05), name="muzzle"), "DEF-head", kit.mat("rudolph_muzzle", TAN))
    kit.add_part(kit.prim("sphere", muzzle + f * 0.06 + Vector((0, 0, 0.02)), (0.04, 0.04, 0.04), segments=16, name="nose"),
                 "DEF-head", kit.mat("glow_nose", (1.0, 0.05, 0.05), emission=4.0))
    # Ears.
    ear_m = kit.mat("rudolph_ear", BROWN)
    for side in (-1, 1):
        base = head + r * side * 0.12 * hs + Vector((0, 0, 0.04))
        tip = base + r * side * 0.12 + Vector((0, 0, 0.03)) - f * 0.03
        o = kit.prim("cone", (base + tip) * 0.5, (0.035, 0.02, (tip - base).length * 0.5), segments=8, name="ear")
        o.rotation_euler = Vector((0, 0, 1)).rotation_difference((tip - base).normalized()).to_euler()
        kit.add_part(o, "DEF-head", ear_m)
    # Branched antlers.
    ant = kit.mat("rudolph_antler", ANTLER, roughness=0.8)
    for side in (-1, 1):
        a = head + r * side * 0.07 * hs + Vector((0, 0, 0.12 * hs))
        b = a + r * side * 0.1 + Vector((0, 0, 0.18)) - f * 0.04
        c = b + r * side * 0.08 + Vector((0, 0, 0.1)) - f * 0.06
        kit.add_part(kit.limb(a, b, 0.018, name="antler"), "DEF-head", ant)
        kit.add_part(kit.limb(b, c, 0.014, name="antler"), "DEF-head", ant)
        kit.add_part(kit.limb(b, b + Vector((0, 0, 0.12)) + f * 0.05, 0.012, name="antler_tine"), "DEF-head", ant)
        mid = a.lerp(b, 0.5)
        kit.add_part(kit.limb(mid, mid + r * side * 0.02 + Vector((0, 0, 0.09)) + f * 0.06, 0.011, name="antler_tine"), "DEF-head", ant)
    # Collar with a golden bell.
    neck = kit.bone_head("DEF-neck")
    kit.add_part(kit.prim("torus", neck + Vector((0, 0, 0.03)), (0.11, 0.1, 0.25), name="collar"), "DEF-neck",
                 kit.mat("rudolph_collar", (0.7, 0.05, 0.08)))
    kit.add_part(kit.prim("sphere", neck + f * 0.11 + Vector((0, 0, -0.02)), (0.035, 0.035, 0.035), segments=12, name="bell"),
                 "DEF-neck", kit.mat("rudolph_bell", (1.0, 0.8, 0.2), roughness=0.25))
    # Little tail.
    hips = kit.bone_head("DEF-hips")
    kit.add_part(kit.prim("sphere", hips - f * 0.14, (0.05, 0.05, 0.06), name="tail"), "DEF-hips", kit.mat("rudolph_tail", TAN))
