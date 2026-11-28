"""Donald Trump — stylised satirical caricature: navy suit, extra-long red tie, golden swoop hair. Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
from mathutils import Vector

SKIN = (1.0, 0.72, 0.5)
NAVY = (0.07, 0.09, 0.2)
SHIRT = (0.95, 0.95, 0.97)
RED = (0.85, 0.06, 0.08)
HAIR = (0.98, 0.84, 0.45)
GOLD = (1.0, 0.8, 0.25)


def build(kit):
    kit.scale_head(1.25)
    kit.fatten(torso=1.7, limbs=1.35, belly=1.0, jowls=1.3)  # big-bellied caricature
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": SHIRT, "torso": SHIRT, "hips": NAVY, "upper_arm": NAVY,
                    "forearm": NAVY, "hand": SKIN, "thigh": NAVY, "shin": NAVY, "foot": (0.04, 0.04, 0.04)})
    f, r = kit.forward, kit.right
    kit.shell(["torso", "upper_arm", "forearm", "hips"], NAVY, offset=0.03, name="jacket")
    chest = kit.bone_head("DEF-spine.003")
    for side in (-1, 1):
        a = chest + r * side * 0.09 + f * 0.11 + Vector((0, 0, 0.12))
        kit.add_part(kit.limb(a, a + r * side * -0.03 + Vector((0, 0, -0.3)), 0.045, name="lapel"), "DEF-spine.003",
                     kit.mat("trump_lapel", NAVY))
    # The tie, well past the belt.
    knot = chest + f * 0.22 + Vector((0, 0, 0.13))
    tie = kit.mat("trump_tie", RED)
    kit.add_part(kit.prim("sphere", knot, (0.028, 0.016, 0.028), segments=10, name="tie_knot"), "DEF-spine.003", tie)
    mid = kit.bone_head("DEF-spine.001")
    kit.add_part(kit.prim("sphere", mid + f * 0.13 + Vector((0, 0, 0.03)), (0.38, 0.36, 0.38), name="belly"), "DEF-spine.001",
                 kit.mat("trump_jacket2", NAVY))
    over = mid + f * 0.5 + Vector((0, 0, 0.12))  # the tie rides over the belly
    kit.add_part(kit.limb(knot + f * 0.06, over, 0.03, name="tie"), "DEF-spine.003", tie)
    kit.add_part(kit.limb(over, over + Vector((0, 0, -0.42)) + f * 0.02, 0.032, name="tie_end"), "DEF-spine.001", tie)
    kit.add_part(kit.prim("sphere", chest + r * 0.13 + f * 0.24 + Vector((0, 0, 0.08)), (0.018, 0.01, 0.018), segments=8, name="pin"),
                 "DEF-spine.003", kit.mat("glow_trump_gold", GOLD, emission=0.5))
    # Face (heights: see kit.head_box): small blue eyes, pale brows, pursed mouth.
    kit.anime_eyes(iris=(0.35, 0.55, 0.85), size=0.026, spacing=0.048, height=1.35)
    kit.brows(HAIR, height=1.72, spacing=0.05, angle=-0.1, thick=1.6)
    kit.mouth((0.75, 0.35, 0.35), height=0.75, width=0.022)
    # Hair: golden cap + a big swoop over the forehead.
    kit.hair_cap(HAIR, brow_frac=1.88, back_frac=0.9, puff=1.12, roughness=0.35, name="hair")
    swoop = kit.surface_point(1.95, 0.02, 0.025) + Vector((0, 0, 0.03))
    kit.add_part(kit.prim("sphere", swoop, (0.12, 0.075, 0.045), rot=(0.3, 0.1, 0.25), name="swoop"), "DEF-head",
                 kit.mat("trump_hair2", HAIR, roughness=0.35))
