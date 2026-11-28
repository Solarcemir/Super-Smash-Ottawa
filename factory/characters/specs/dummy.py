"""Training dummy — burlap mannequin with a target on the chest (test fighter). Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
from mathutils import Vector

BURLAP = (0.78, 0.66, 0.46)
STRAP = (0.4, 0.26, 0.14)
RED = (0.9, 0.1, 0.1)
WHITE = (0.97, 0.97, 0.97)


def build(kit):
    kit.scale_head(1.15)
    kit.paint_body({k: BURLAP for k in ("head", "neck", "chest", "torso", "hips", "upper_arm", "forearm", "hand", "thigh", "shin")}
                   | {"foot": STRAP})
    f = kit.forward
    chest = kit.bone_head("DEF-spine.003") + f * 0.15 + Vector((0, 0, -0.02))
    rot = Vector((0, 0, 1)).rotation_difference(f).to_euler()
    for i, (rad, col) in enumerate(((0.16, RED), (0.11, WHITE), (0.06, RED))):
        kit.add_part(kit.prim("cylinder", chest + f * (0.01 * i), (rad, rad, 0.01), rot=rot, name="target"), "DEF-spine.003",
                     kit.mat(f"dummy_target{i}", col))
    for z in (0.0, -0.25):
        kit.add_part(kit.prim("torus", kit.bone_head("DEF-spine.001") + Vector((0, 0, z)), (0.18, 0.15, 0.2), name="strap"),
                     "DEF-spine.001", kit.mat("dummy_strap", STRAP))
    kit.anime_eyes(iris=(0.1, 0.1, 0.1), size=0.03, spacing=0.05, height=1.35)
    kit.mouth(STRAP, height=0.75, width=0.03)
