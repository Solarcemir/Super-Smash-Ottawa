"""John Cena — stylised caricature: green tee, orange cap and wristbands, jorts, big arms. Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
from mathutils import Vector

SKIN = (0.96, 0.76, 0.62)
GREEN = (0.35, 0.78, 0.22)
ORANGE = (1.0, 0.5, 0.08)
DENIM = (0.28, 0.42, 0.68)
WHITE = (0.96, 0.96, 0.96)


def build(kit):
    kit.scale_head(1.12)
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": GREEN, "torso": GREEN, "hips": DENIM, "upper_arm": GREEN,
                    "forearm": SKIN, "hand": SKIN, "thigh": DENIM, "shin": SKIN, "foot": WHITE})
    f = kit.forward
    # Bulk: tee over the chest + short sleeves, extra muscle shells on the arms.
    kit.shell(["chest", "torso", "upper_arm"], GREEN, offset=0.03, name="tee")
    kit.shell(["forearm"], SKIN, offset=0.018, name="forearms")
    kit.shell(["hips", "thigh"], DENIM, offset=0.02, name="jorts")
    sleeve = kit.mat("cena_sleeve", GREEN)
    band = kit.mat("cena_band", ORANGE)
    for side in ("L", "R"):
        sh = kit.bone_head(f"DEF-upper_arm.{side}")
        el = kit.bone_head(f"DEF-forearm.{side}")
        hd = kit.bone_head(f"DEF-hand.{side}")
        kit.add_part(kit.limb(hd - (hd - el).normalized() * 0.09, hd - (hd - el).normalized() * 0.01, 0.05, name="wristband"),
                     f"DEF-forearm.{side}", band)
    # Face (heights: see kit.head_box): blue eyes, short brows, big confident grin.
    kit.anime_eyes(iris=(0.25, 0.5, 0.85), size=0.028, spacing=0.045, height=1.35)
    kit.brows((0.35, 0.25, 0.15), height=1.72, spacing=0.048, angle=0.05, thick=1.8)
    kit.mouth((0.95, 0.95, 0.95), height=0.75, width=0.04)
    kit.hair_cap((0.35, 0.25, 0.15), brow_frac=1.9, back_frac=0.9, puff=1.04, name="hair")
    # Cap, brim forward.
    kit.hair_cap(ORANGE, brow_frac=2.0, back_frac=1.4, puff=1.12, name="cap")
    brim = kit.surface_point(2.0, 0.0, 0.0) + f * 0.06 + Vector((0, 0, 0.01))
    kit.add_part(kit.prim("cube", brim, (0.1, 0.075, 0.008), rot=(-0.12, 0, 0), name="brim"), "DEF-head", kit.mat("cena_brim", GREEN))
