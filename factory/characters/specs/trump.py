"""Donald Trump — stylised satirical caricature: navy suit, extra-long red tie, golden swoop hair. Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _bulk import fatten, front_point  # noqa: E402

SKIN = (1.0, 0.72, 0.5)
NAVY = (0.07, 0.09, 0.2)
SHIRT = (0.95, 0.95, 0.97)
RED = (0.85, 0.06, 0.08)
HAIR = (0.98, 0.84, 0.45)
GOLD = (1.0, 0.8, 0.25)


def build(kit):
    kit.scale_head(1.25)
    fatten(kit, girth=1.4, belly=0.0, limbs=1.35, chest=1.3)
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": SHIRT, "torso": SHIRT, "hips": NAVY, "upper_arm": NAVY,
                    "forearm": NAVY, "hand": SKIN, "thigh": NAVY, "shin": NAVY, "foot": (0.04, 0.04, 0.04)})
    f, r = kit.forward, kit.right
    kit.shell(["torso", "upper_arm", "forearm", "hips"], NAVY, offset=0.03, name="jacket")
    chest = kit.bone_head("DEF-spine.003")
    for side in (-1, 1):
        a = front_point(kit, chest.z + 0.12, side=side * 0.09, out=0.03)
        b = front_point(kit, chest.z - 0.18, side=side * 0.06, out=0.035)
        kit.add_part(kit.limb(a, b, 0.045, name="lapel"), "DEF-spine.003",
                     kit.mat("trump_lapel", NAVY))
    # The tie, well past the belt.
    mid = kit.bone_head("DEF-spine.001")
    sc = front_point(kit, mid.z + 0.03, out=-0.12)   # belly centre; the tie follows its surface
    kit.add_part(kit.prim("sphere", sc, (0.27, 0.26, 0.29), name="belly"), "DEF-spine.001",
                 kit.mat("trump_jacket2", NAVY))
    knot = front_point(kit, chest.z + 0.13, out=0.02)
    tie = kit.mat("trump_tie", RED)
    kit.add_part(kit.prim("sphere", knot, (0.028, 0.016, 0.028), segments=10, name="tie_knot"), "DEF-spine.003", tie)
    upper = sc + f * 0.2 + Vector((0, 0, 0.2))
    front = sc + f * 0.285
    low = sc + f * 0.2 + Vector((0, 0, -0.24))
    kit.add_part(kit.limb(knot, upper, 0.03, name="tie"), "DEF-spine.003", tie)
    kit.add_part(kit.limb(upper, front, 0.033, name="tie_mid"), "DEF-spine.001", tie)
    kit.add_part(kit.limb(front, low, 0.035, name="tie_low"), "DEF-spine.001", tie)   # well past the belt
    kit.add_part(kit.prim("sphere", front_point(kit, chest.z + 0.08, side=0.11, out=0.035), (0.018, 0.01, 0.018), segments=8, name="pin"),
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
