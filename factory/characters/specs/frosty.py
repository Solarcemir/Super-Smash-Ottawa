"""Frosty — snowman (non-human: rigid parts on the shared skeleton). Owner: Part A."""
from mathutils import Vector


def build(kit):
    kit.hide_body()
    snow = kit.mat("frosty_snow", (0.93, 0.96, 1.0), roughness=0.9)
    coal = kit.mat("frosty_coal", (0.05, 0.05, 0.06), roughness=0.5)
    carrot = kit.mat("frosty_carrot", (1.0, 0.45, 0.08))
    scarf = kit.mat("frosty_scarf", (0.85, 0.08, 0.12))
    wood = kit.mat("frosty_stick", (0.35, 0.2, 0.1))
    f, r = kit.forward, kit.right
    hips, chest, head = kit.bone_head("DEF-hips"), kit.bone_head("DEF-spine.003"), kit.head_center()

    # Three snowballs: bottom on the hips, middle on the chest, head on the head bone.
    kit.add_part(kit.prim("sphere", hips + Vector((0, 0, -0.12)), (0.42, 0.42, 0.38), name="ball_low"), "DEF-hips", snow)
    kit.add_part(kit.prim("sphere", chest + Vector((0, 0, -0.05)), (0.31, 0.31, 0.29), name="ball_mid"), "DEF-spine.003", snow)
    kit.add_part(kit.prim("sphere", head + Vector((0, 0, 0.02)), (0.24, 0.24, 0.23), name="headbase"), "DEF-head", snow)
    # Legs: short snow stumps so the walk cycle still reads.
    for side in ("L", "R"):
        kit.add_part(kit.prim("sphere", kit.bone_head(f"DEF-foot.{side}") + Vector((0, 0, 0.06)), (0.13, 0.17, 0.1), name="foot"), f"DEF-foot.{side}", snow)
        a, b = kit.bone_head(f"DEF-forearm.{side}"), kit.bone_head(f"DEF-hand.{side}")
        kit.add_part(kit.limb(kit.bone_head(f"DEF-upper_arm.{side}"), a, 0.025, name="arm"), f"DEF-upper_arm.{side}", wood)
        kit.add_part(kit.limb(a, b, 0.022, name="forearm"), f"DEF-forearm.{side}", wood)
        twig = b + (b - a).normalized() * 0.1 + Vector((0, 0, 0.05))
        kit.add_part(kit.limb(b, twig, 0.015, name="twig"), f"DEF-hand.{side}", wood)
    # Face: coal eyes and smile, carrot nose (it is his Power ability).
    kit.anime_eyes(iris=(0.05, 0.05, 0.08), size=0.04, spacing=0.07, height=0.55)
    for i in range(5):
        t = (i - 2) / 2.0
        p = kit.surface_point(0.18 - 0.03 * (1 - t * t), t * 0.07, 0.0)
        kit.add_part(kit.prim("sphere", p, (0.014, 0.014, 0.014), segments=8, name="smile"), "DEF-head", coal)
    nose = kit.surface_point(0.38, 0.0, -0.01)
    kit.add_part(kit.limb(nose, nose + f * 0.2 + Vector((0, 0, -0.02)), 0.022, name="carrot"), "DEF-head", carrot)
    # Top hat and scarf.
    top = head + Vector((0, 0, 0.2))
    kit.add_part(kit.prim("cylinder", top, (0.25, 0.25, 0.015), name="hat_brim"), "DEF-head", coal)
    kit.add_part(kit.prim("cylinder", top + Vector((0, 0, 0.13)), (0.16, 0.16, 0.13), name="hat_top"), "DEF-head", coal)
    kit.add_part(kit.prim("torus", kit.bone_head("DEF-neck") + Vector((0, 0, 0.02)), (0.21, 0.21, 0.35), name="scarf"), "DEF-neck", scarf)
    tail = kit.bone_head("DEF-neck") + f * 0.18 + r * 0.08
    kit.add_part(kit.prim("cube", tail + Vector((0, 0, -0.15)), (0.05, 0.015, 0.16), rot=(0.2, 0, 0), name="scarf_tail"), "DEF-spine.003", scarf)
    # Coal buttons.
    for i in range(3):
        p = chest + f * 0.29 + Vector((0, 0, 0.1 - i * 0.12))
        kit.add_part(kit.prim("sphere", p, (0.03, 0.03, 0.03), segments=8, name="button"), "DEF-spine.003", coal)
