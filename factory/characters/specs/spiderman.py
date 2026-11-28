"""Spider-Man / Spider-Elf — anime human in a red-blue suit with elf ears and a Santa hat. Owner: Part A."""
from mathutils import Vector

RED = (0.85, 0.06, 0.08)
BLUE = (0.08, 0.2, 0.75)


def build(kit):
    kit.scale_head(1.28)
    kit.paint_body({
        "head": RED, "neck": RED, "chest": RED, "torso": BLUE, "hips": BLUE,
        "upper_arm": BLUE, "forearm": RED, "hand": RED, "thigh": BLUE, "shin": RED, "foot": RED,
    })
    f, r = kit.forward, kit.right
    # Mask lenses: big white anime eyes with dark rims, no iris (it's a mask).
    rim = kit.mat("spider_rim", (0.03, 0.03, 0.05))
    lens = kit.mat("eye_lens", (1.0, 1.0, 1.0), emission=0.6)
    rot = Vector((0, 0, 1)).rotation_difference(-f).to_euler()
    for side in (-1, 1):
        c = kit.surface_point(1.38, side * 0.05, 0.002)
        kit.add_part(kit.prim("sphere", c, (0.05, 0.035, 0.012), rot=rot, segments=16, name="lens_rim"), "DEF-head", rim)
        kit.add_part(kit.prim("sphere", c + f * 0.005, (0.042, 0.028, 0.012), rot=rot, segments=16, name="lens"), "DEF-head", lens)
    # Spider emblem on the chest (on the body surface, not floating).
    chest = kit.bone_head("DEF-spine.003")
    emblem = chest + f * 0.13 + Vector((0, 0, 0.06))
    kit.add_part(kit.prim("sphere", emblem, (0.035, 0.012, 0.05), segments=10, name="emblem"), "DEF-spine.003", rim)
    for side in (-1, 1):  # four little legs of the emblem
        for k in (-1, 1):
            a = emblem + r * side * 0.02 + Vector((0, 0, k * 0.02))
            kit.add_part(kit.limb(a, a + r * side * 0.06 + Vector((0, 0, k * 0.04)), 0.006, name="emblem_leg"), "DEF-spine.003", rim)
    # Pointy elf ears, angled up and back.
    skin = kit.mat("spider_ear", RED)
    head = kit.head_center()
    hs = getattr(kit, "_head_scale", 1.0)
    for side in (-1, 1):
        base = head + r * side * 0.11 * hs
        tip = base + r * side * 0.08 + Vector((0, 0, 0.1)) - f * 0.05
        o = kit.prim("cone", (base + tip) * 0.5, (0.03, 0.03, (tip - base).length * 0.5), segments=8, name="ear")
        o.rotation_euler = Vector((0, 0, 1)).rotation_difference((tip - base).normalized()).to_euler()
        kit.add_part(o, "DEF-head", skin)
    # Santa hat (Christmas edition): slim cone + thin white trim + pompom.
    white = kit.mat("spider_fur", (0.97, 0.97, 0.97), roughness=0.95)
    hat_red = kit.mat("spider_hat", (0.75, 0.04, 0.07))
    top = head + Vector((0, 0, 0.13 * hs))
    kit.add_part(kit.prim("torus", top, (0.125 * hs, 0.125 * hs, 0.22), name="hat_trim"), "DEF-head", white)
    tip = top + Vector((0, 0, 0.26)) - f * 0.1
    kit.add_part(kit.prim("cone", (top + tip) * 0.5, (0.12 * hs, 0.12 * hs, 0.15), rot=(-0.35, 0, 0), name="hat"), "DEF-head", hat_red)
    kit.add_part(kit.prim("sphere", tip, (0.04, 0.04, 0.04), segments=12, name="pompom"), "DEF-head", white)
