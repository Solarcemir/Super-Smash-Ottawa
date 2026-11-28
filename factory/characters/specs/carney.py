"""Mark Carney — stylised anime caricature: navy suit, red tie, maple-leaf pin (Parliament NPC). Owner: Part A."""
from mathutils import Vector

SKIN = (0.95, 0.78, 0.66)
NAVY = (0.08, 0.1, 0.2)
SHIRT = (0.93, 0.94, 0.96)
RED = (0.8, 0.06, 0.08)


def build(kit):
    kit.scale_head(1.2)
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": SHIRT, "torso": SHIRT, "hips": NAVY, "upper_arm": SHIRT,
                    "forearm": SHIRT, "hand": SKIN, "thigh": NAVY, "shin": NAVY, "foot": (0.04, 0.04, 0.04)})
    f, r = kit.forward, kit.right
    # Suit jacket (open front shows the shirt via a narrower jacket on the chest).
    kit.shell(["torso", "upper_arm", "forearm", "hips"], NAVY, offset=0.02, name="jacket")
    chest = kit.bone_head("DEF-spine.003")
    for side in (-1, 1):  # lapels
        a = chest + r * side * 0.09 + f * 0.11 + Vector((0, 0, 0.12))
        kit.add_part(kit.limb(a, a + r * side * -0.03 + Vector((0, 0, -0.28)), 0.045, name="lapel"), "DEF-spine.003", kit.mat("carney_jacket2", NAVY))
    # Red tie.
    knot = chest + f * 0.135 + Vector((0, 0, 0.13))
    tie = kit.mat("carney_tie", RED)
    kit.add_part(kit.prim("sphere", knot, (0.025, 0.015, 0.025), segments=10, name="tie_knot"), "DEF-spine.003", tie)
    kit.add_part(kit.limb(knot, knot + Vector((0, 0, -0.3)) + f * 0.02, 0.022, name="tie"), "DEF-spine.003", tie)
    # Maple-leaf pin on the lapel.
    pin = chest + r * 0.1 + f * 0.14 + Vector((0, 0, 0.08))
    kit.add_part(kit.prim("cone", pin, (0.025, 0.025, 0.008), rot=(1.57, 0, 0), segments=5, name="maple_pin"), "DEF-spine.003",
                 kit.mat("glow_maple", RED, emission=0.6))
    # Face and hair: short grey hair, neat; blue-grey eyes.
    kit.anime_eyes(iris=(0.3, 0.42, 0.55), size=0.03, spacing=0.045, height=0.46)
    kit.brows((0.45, 0.43, 0.42), height=0.6)
    kit.mouth((0.55, 0.25, 0.22), height=0.2, width=0.03)
    kit.hair_spikes((0.5, 0.5, 0.53), count=34, length=0.11, radius=0.045, style="swept", seed=3)
