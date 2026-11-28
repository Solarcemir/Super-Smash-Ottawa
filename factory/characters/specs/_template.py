"""TEMPLATE — copy to specs/<id>.py (id from docs/ROSTER.md) and fill in. Owner: Part A or B (see TASKS).

Build:  tools/blender/blender.exe -b -P factory/characters/build.py -- <id>
Output: game/fighters/roster/<id>/model.glb + portrait.png, preview in shots/char_<id>.png (look at it!)
API:    factory/characters/README.md
"""
from mathutils import Vector

SKIN = (0.96, 0.8, 0.68)


def build(kit):
    # --- Human (anime) body ------------------------------------------------------------
    kit.scale_head(1.25)                       # anime proportions (1.0 = realistic)
    kit.paint_body({                           # region -> colour; unspecified regions use skin
        "head": SKIN, "neck": SKIN, "chest": (0.8, 0.1, 0.1), "torso": (0.8, 0.1, 0.1),
        "hips": (0.1, 0.1, 0.12), "upper_arm": (0.8, 0.1, 0.1), "forearm": (0.8, 0.1, 0.1),
        "hand": SKIN, "thigh": (0.1, 0.1, 0.12), "shin": (0.1, 0.1, 0.12), "foot": (0.05, 0.05, 0.05),
    })
    kit.anime_eyes(iris=(0.2, 0.4, 0.9))      # big anime eyes on the face
    kit.brows((0.2, 0.12, 0.05))
    kit.mouth()
    kit.hair_spikes((0.95, 0.85, 0.3), style="swept")   # spiky | swept | short

    # --- Clothing that deforms with the body ---------------------------------------------
    # kit.shell(["chest", "torso", "upper_arm"], (0.1, 0.1, 0.1), offset=0.02, name="jacket")

    # --- Rigid parts glued to one bone (hats, beards, props, non-human bodies) ------------
    head = kit.head_center()
    f, r = kit.forward, kit.right          # front and right of the character (world space)
    hat = kit.prim("cone", head + Vector((0, 0, 0.25)), (0.14, 0.14, 0.15), name="hat")
    kit.add_part(hat, "DEF-head", kit.mat("tmpl_hat", (0.1, 0.7, 0.2)))
    # Bones you can glue to: DEF-head, DEF-neck, DEF-spine.003 (chest), DEF-spine.001, DEF-hips,
    # DEF-upper_arm.L/R, DEF-forearm.L/R, DEF-hand.L/R, DEF-thigh.L/R, DEF-shin.L/R, DEF-foot.L/R

    # --- Non-human instead? ---------------------------------------------------------------
    # kit.hide_body() and build the whole character from kit.prim()/kit.limb() parts
    # (see specs/frosty.py). Name the head mesh "headbase" so face helpers find it.
