"""Kim Jong-un — stylised satirical caricature: black high-collar suit, round face, short black hair,
firework-red pin. Owner: Part B (first version built by Part A's Claude while B was offline; edit freely)."""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _bulk import fatten, front_point  # noqa: E402

SKIN = (0.97, 0.83, 0.71)
SUIT = (0.1, 0.1, 0.11)
HAIR = (0.04, 0.04, 0.05)
RED = (0.95, 0.1, 0.12)
GOLD = (1.0, 0.8, 0.3)


def build(kit):
    kit.scale_head(1.32)
    fatten(kit, girth=1.45, belly=0.0, limbs=1.4, chest=1.3)
    kit.paint_body({"head": SKIN, "neck": SUIT, "chest": SUIT, "torso": SUIT, "hips": SUIT, "upper_arm": SUIT,
                    "forearm": SUIT, "hand": SKIN, "thigh": SUIT, "shin": SUIT, "foot": (0.03, 0.03, 0.03)})
    f, r = kit.forward, kit.right
    kit.shell(["chest", "torso", "hips", "upper_arm", "forearm"], SUIT, offset=0.035, name="suit")
    # Belly, high collar, buttons, red pin.
    mid = kit.bone_head("DEF-spine.001")
    kit.add_part(kit.prim("torus", kit.bone_head("DEF-neck") + Vector((0, 0, 0.03)), (0.09, 0.085, 0.45), name="collar"), "DEF-neck",
                 kit.mat("kim_collar", SUIT))
    kit.add_part(kit.prim("sphere", front_point(kit, mid.z + 0.02, out=-0.12), (0.29, 0.27, 0.3), name="belly"), "DEF-spine.001",
                 kit.mat("kim_suit2", SUIT))
    chest = kit.bone_head("DEF-spine.003")
    gold = kit.mat("glow_kim_gold", GOLD, emission=0.3)
    for i in range(4):
        kit.add_part(kit.prim("sphere", front_point(kit, chest.z + 0.08 - i * 0.12, out=(0.04 if i < 2 else 0.17)), (0.017, 0.017, 0.017),
                              segments=8, name="button"), "DEF-spine.003" if i < 2 else "DEF-spine.001", gold)
    kit.add_part(kit.prim("sphere", front_point(kit, chest.z + 0.1, side=0.1, out=0.04), (0.022, 0.012, 0.022), segments=10, name="pin"),
                 "DEF-spine.003", kit.mat("glow_kim_red", RED, emission=0.8))
    # Face (heights: see kit.head_box): dark eyes, flat brows, small smile.
    kit.anime_eyes(iris=(0.2, 0.12, 0.08), size=0.026, spacing=0.05, height=1.35)
    kit.brows(HAIR, height=1.7, spacing=0.052, angle=0.0, thick=1.6)
    kit.mouth((0.6, 0.25, 0.25), height=0.75, width=0.026)
    # Hair: flat black top with a front tuft; shaved sides (cut high all around).
    kit.hair_cap(HAIR, brow_frac=1.95, back_frac=1.8, puff=1.07, roughness=0.3, name="hair")
    tuft = kit.surface_point(2.0, -0.01, 0.015) + Vector((0, 0, 0.035))
    kit.add_part(kit.prim("sphere", tuft, (0.09, 0.06, 0.04), rot=(0.35, 0, 0), name="tuft"), "DEF-head", kit.mat("kim_hair2", HAIR, roughness=0.3))
