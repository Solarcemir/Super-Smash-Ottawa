"""The Grinch / The Grumch — green furry grump in a stolen Santa coat. Owner: Part A."""
from mathutils import Vector

FUR = (0.42, 0.62, 0.12)
DARK_FUR = (0.3, 0.45, 0.08)
RED = (0.78, 0.05, 0.08)
WHITE = (0.97, 0.97, 0.97)


def build(kit):
    kit.mat("eye_white", (1.0, 0.92, 0.25))  # yellow sclera (charkit reuses this material name)
    kit.scale_head(1.22)
    kit.paint_body({r: FUR for r in ("head", "neck", "chest", "torso", "hips", "upper_arm", "forearm",
                                     "hand", "thigh", "shin")} | {"foot": DARK_FUR})
    f, r = kit.forward, kit.right
    # Stolen Santa coat with white trim and a black belt.
    kit.shell(["chest", "torso", "hips", "upper_arm"], RED, offset=0.025, name="coat")
    chest = kit.bone_head("DEF-spine.001")
    kit.add_part(kit.prim("torus", kit.bone_head("DEF-hips") + Vector((0, 0, -0.06)), (0.2, 0.17, 0.3), name="coat_trim"),
                 "DEF-hips", kit.mat("grinch_trim", WHITE, roughness=0.95))
    kit.add_part(kit.prim("torus", chest + Vector((0, 0, 0.02)), (0.17, 0.14, 0.22), name="belt"),
                 "DEF-spine.001", kit.mat("grinch_belt", (0.05, 0.05, 0.05)))
    # Face: yellow eyes with red irises, heavy brows, wide grin.
    kit.anime_eyes(iris=(0.85, 0.1, 0.05), size=0.036, spacing=0.048, height=0.45)
    kit.brows(DARK_FUR, height=0.6, spacing=0.05, angle=-0.35, thick=2.0)
    kit.mouth((0.2, 0.02, 0.02), height=0.22, width=0.06)
    # Fur tufts on head and wrists.
    kit.hair_spikes(DARK_FUR, count=26, length=0.08, radius=0.03, style="short", seed=7)
    fur = kit.mat("grinch_tuft", DARK_FUR)
    for side in ("L", "R"):
        w = kit.bone_head(f"DEF-hand.{side}")
        for k in range(3):
            o = kit.prim("cone", w + Vector((0, 0, 0.02 * k)), (0.035, 0.035, 0.06), segments=6, name="tuft")
            kit.add_part(o, f"DEF-forearm.{side}", fur)
    # Santa hat, worn crooked.
    head = kit.head_center()
    hs = getattr(kit, "_head_scale", 1.0)
    top = head + Vector((0, 0, 0.12 * hs)) + r * 0.03
    kit.add_part(kit.prim("torus", top, (0.13 * hs, 0.13 * hs, 0.22), rot=(0, 0.25, 0), name="hat_trim"), "DEF-head",
                 kit.mat("grinch_fur_white", WHITE, roughness=0.95))
    tip = top + Vector((0, 0, 0.22)) + r * 0.15 - f * 0.05
    kit.add_part(kit.prim("cone", (top + tip) * 0.5, (0.12 * hs, 0.12 * hs, 0.14), rot=(0, 0.6, 0), name="hat"), "DEF-head",
                 kit.mat("grinch_hat", RED))
    kit.add_part(kit.prim("sphere", tip, (0.04, 0.04, 0.04), segments=12, name="pompom"), "DEF-head",
                 kit.mat("grinch_fur_white", WHITE))
