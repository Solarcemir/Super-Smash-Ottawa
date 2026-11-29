"""Santa Claus — anime Santa: red suit with white fur trim, round belly, big beard, hat. Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _bulk import band, fatten, front_point  # noqa: E402

SKIN = (0.98, 0.8, 0.68)
RED = (0.82, 0.05, 0.07)
WHITE = (0.97, 0.97, 0.97)
BLACK = (0.05, 0.05, 0.05)
GOLD = (1.0, 0.78, 0.2)
PINK = (1.0, 0.55, 0.55)


def build(kit):
    kit.scale_head(1.22)
    fatten(kit, girth=1.5, belly=0.0, limbs=1.45, chest=1.35)
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": RED, "torso": RED, "hips": RED, "upper_arm": RED,
                    "forearm": RED, "hand": WHITE, "thigh": RED, "shin": BLACK, "foot": BLACK})
    f, r = kit.forward, kit.right
    suit = kit.mat("santa_coat2", RED)
    fur = kit.mat("santa_fur", WHITE, roughness=0.95)
    kit.shell(["chest", "torso", "hips", "upper_arm", "forearm"], RED, offset=0.025, name="coat")
    # Big round belly (the body itself is inflated), belt + gold buckle, fur hem and front strip.
    mid = kit.bone_head("DEF-spine.001")
    belt_z = mid.z - 0.06
    bz = mid.z + 0.03
    bc = front_point(kit, bz, out=-0.14)
    kit.add_part(kit.prim("sphere", bc, (0.31, 0.29, 0.31), name="belly"), "DEF-spine.001", suit)
    kit.add_part(kit.prim("torus", bc + Vector((0, 0, belt_z - bz)), (0.3, 0.285, 0.26), segments=32, name="belt"), "DEF-spine.001",
                 kit.mat("santa_belt", BLACK, roughness=0.3))
    kit.add_part(kit.prim("cube", bc + Vector((0, 0, belt_z - bz)) + f * 0.375, (0.08, 0.018, 0.06), name="buckle"), "DEF-spine.001",
                 kit.mat("glow_santa_gold", GOLD, emission=0.4))
    hips = kit.bone_head("DEF-hips")
    band(kit, hips.z - 0.09, 0.09, fur, "DEF-hips", pad=0.04, name="hem")
    chest = kit.bone_head("DEF-spine.003")
    kit.add_part(kit.limb(front_point(kit, chest.z + 0.1, out=0.035), front_point(kit, belt_z + 0.08, out=0.19), 0.032, name="strip"),
                 "DEF-spine.003", fur)
    for side in ("L", "R"):  # cuffs and boot tops
        kit.add_part(kit.prim("torus", kit.bone_head(f"DEF-hand.{side}"), (0.06, 0.06, 0.2), rot=(0, 1.57, 0), name="cuff"),
                     f"DEF-forearm.{side}", fur)
        kit.add_part(kit.prim("torus", kit.bone_head(f"DEF-shin.{side}") + Vector((0, 0, -0.12)), (0.09, 0.09, 0.25), name="boot_top"),
                     f"DEF-shin.{side}", fur)
    # Face (heights: see kit.head_box): blue eyes, white brows, rosy cheeks, beard + moustache.
    kit.anime_eyes(iris=(0.2, 0.45, 0.9), size=0.032, spacing=0.046, height=1.35)
    kit.brows(WHITE, height=1.75, spacing=0.05, angle=0.2, thick=2.2)
    for side in (-1, 1):
        kit.add_part(kit.prim("sphere", kit.surface_point(1.0, side * 0.065, -0.004), (0.022, 0.012, 0.016), segments=10, name="cheek"),
                     "DEF-head", kit.mat("santa_cheek", PINK))
        kit.add_part(kit.prim("sphere", kit.surface_point(0.88, side * 0.035, 0.012), (0.05, 0.03, 0.022), rot=(0, side * 0.35, 0),
                              name="moustache"), "DEF-head", fur)
    jaw = kit.surface_point(0.2, 0.0, -0.03)
    kit.add_part(kit.prim("sphere", jaw + Vector((0, 0, -0.03)), (0.125, 0.09, 0.08), name="beard"), "DEF-head", fur)
    kit.add_part(kit.prim("sphere", jaw + Vector((0, 0, -0.11)) + f * 0.02, (0.08, 0.06, 0.07), name="beard_tip"), "DEF-head", fur)
    kit.hair_cap(WHITE, brow_frac=1.95, back_frac=0.9, puff=1.05, roughness=0.95, name="hair")
    # Hat: a red cap over the real top of the head, fur trim at the brow line, a floppy cone bent back.
    kit.hair_cap(RED, brow_frac=2.3, back_frac=2.1, puff=1.13, name="hat_body")
    lo, hi = kit.head_box()
    c = (lo + hi) * 0.5
    base = Vector((c.x, c.y, kit.face_z(2.35)))
    kit.add_part(kit.prim("torus", base, (0.116, 0.14, 0.2), segments=28, name="hat_trim"), "DEF-head", fur)
    top = Vector((c.x, c.y + 0.03, hi.z + 0.01))
    d = Vector((0, 0.6, 0.8))  # up and backwards
    h = 0.24
    kit.add_part(kit.prim("cone", top + d * h * 0.5, (0.085, 0.085, h * 0.5), rot=(-0.64, 0, 0), name="hat_tip"), "DEF-head", suit)
    kit.add_part(kit.prim("sphere", top + d * h, (0.05, 0.05, 0.05), segments=12, name="pompom"), "DEF-head", fur)
