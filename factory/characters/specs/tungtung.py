"""Tung Tung Tung Sahur — the wooden-log meme with a baseball bat (non-human: rigid parts). Owner: Part B
(first version built by Part A's Claude while B was offline; edit freely)."""
from mathutils import Vector

WOOD = (0.74, 0.52, 0.3)
DARK = (0.42, 0.26, 0.13)
RING = (0.86, 0.68, 0.45)
BAT = (0.58, 0.36, 0.16)


def build(kit):
    kit.hide_body()
    wood = kit.mat("tung_wood", WOOD, roughness=0.85)
    dark = kit.mat("tung_dark", DARK, roughness=0.8)
    ring = kit.mat("tung_ring", RING, roughness=0.9)
    bat = kit.mat("tung_bat", BAT, roughness=0.5)
    f = kit.forward
    hips, mid, neck = (kit.bone_head(b) for b in ("DEF-hips", "DEF-spine.002", "DEF-neck"))
    top = kit.bone_tail("DEF-head") + Vector((0, 0, 0.05))
    R = 0.2
    # The log: stacked cylinders (one per bone) so bends still read; "headbase" carries the face.
    kit.add_part(kit.limb(hips + Vector((0, 0, -0.12)), mid, R, name="log_low", segments=20), "DEF-hips", wood)
    kit.add_part(kit.limb(mid, neck, R, name="log_mid", segments=20), "DEF-spine.003", wood)
    kit.add_part(kit.limb(neck, top, R, name="headbase", segments=20), "DEF-head", wood)
    # Cut rings on top and bark bands.
    kit.add_part(kit.prim("cylinder", top + Vector((0, 0, 0.003)), (R * 0.98, R * 0.98, 0.006), segments=20, name="top_ring"), "DEF-head", ring)
    kit.add_part(kit.prim("torus", top + Vector((0, 0, 0.008)), (R * 0.6, R * 0.6, 0.15), segments=20, name="ring_inner"), "DEF-head", dark)
    for bone, z in (("DEF-hips", 0.22), ("DEF-spine.003", 0.55)):
        kit.add_part(kit.prim("torus", hips.lerp(top, z), (R * 1.01, R * 1.01, 0.12), segments=20, name="bark"), bone, dark)
    # Thin dark limbs.
    for side in ("L", "R"):
        th, sh, ft = kit.bone_head(f"DEF-thigh.{side}"), kit.bone_head(f"DEF-shin.{side}"), kit.bone_head(f"DEF-foot.{side}")
        kit.add_part(kit.limb(th, sh, 0.035, name="thigh"), f"DEF-thigh.{side}", dark)
        kit.add_part(kit.limb(sh, ft, 0.032, name="shin"), f"DEF-shin.{side}", dark)
        kit.add_part(kit.prim("sphere", ft + f * 0.04 + Vector((0, 0, 0.02)), (0.06, 0.1, 0.045), name="foot"), f"DEF-foot.{side}", dark)
        ua, fa, hd = kit.bone_head(f"DEF-upper_arm.{side}"), kit.bone_head(f"DEF-forearm.{side}"), kit.bone_head(f"DEF-hand.{side}")
        kit.add_part(kit.limb(ua, fa, 0.03, name="arm"), f"DEF-upper_arm.{side}", dark)
        kit.add_part(kit.limb(fa, hd, 0.028, name="forearm"), f"DEF-forearm.{side}", dark)
        kit.add_part(kit.prim("sphere", hd, (0.045, 0.045, 0.045), segments=10, name="hand"), f"DEF-hand.{side}", dark)
    # Baseball bat in the right hand, continuing the forearm line.
    fa, hd = kit.bone_head("DEF-forearm.R"), kit.bone_head("DEF-hand.R")
    d = (hd - fa).normalized()
    g0 = hd + d * 0.02
    g1 = g0 + d * 0.32
    g2 = g1 + d * 0.5
    kit.add_part(kit.limb(g0, g1, 0.024, name="bat_grip"), "DEF-hand.R", bat)
    kit.add_part(kit.limb(g1, g2, 0.05, name="bat_barrel"), "DEF-hand.R", bat)
    kit.add_part(kit.prim("sphere", g2, (0.05, 0.05, 0.05), segments=12, name="bat_end"), "DEF-hand.R", bat)
    # Face on the log: big round eyes, angry brows, open mouth.
    kit.anime_eyes(iris=(0.08, 0.05, 0.03), size=0.05, spacing=0.075, height=0.55)
    kit.brows(DARK, height=0.78, spacing=0.075, angle=-0.3, thick=2.6)
    kit.mouth((0.15, 0.05, 0.03), height=0.25, width=0.05)
