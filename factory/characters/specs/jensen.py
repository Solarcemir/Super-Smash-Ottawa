"""Jensen Huang — stylised caricature: black leather jacket, black tee, silver hair, glasses, green glow
accents (no logos). Owner: Part B (first version built by Part A's Claude while B was offline; edit freely)."""
from mathutils import Vector

SKIN = (0.95, 0.8, 0.66)
LEATHER = (0.05, 0.05, 0.06)
TEE = (0.12, 0.12, 0.13)
JEANS = (0.12, 0.13, 0.2)
HAIR = (0.86, 0.86, 0.9)
GREEN = (0.46, 0.73, 0.0)


def build(kit):
    kit.scale_head(1.2)
    kit.paint_body({"head": SKIN, "neck": SKIN, "chest": TEE, "torso": TEE, "hips": JEANS, "upper_arm": LEATHER,
                    "forearm": LEATHER, "hand": SKIN, "thigh": JEANS, "shin": JEANS, "foot": (0.03, 0.03, 0.03)})
    f, r = kit.forward, kit.right
    # Shiny leather jacket (low roughness reads as leather with the toon specular).
    jacket = kit.shell(["torso", "upper_arm", "forearm", "hips"], LEATHER, offset=0.03, name="jacket")
    jacket.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.15
    chest = kit.bone_head("DEF-spine.003")
    for side in (-1, 1):  # open collar + glowing green zip lines
        a = chest + r * side * 0.1 + f * 0.11 + Vector((0, 0, 0.14))
        kit.add_part(kit.limb(a, a + r * side * 0.02 + Vector((0, 0, -0.22)), 0.05, name="collar"), "DEF-spine.003",
                     kit.mat("jensen_collar", LEATHER, roughness=0.15))
        z = chest + r * side * 0.08 + f * 0.15
        kit.add_part(kit.limb(z + Vector((0, 0, 0.05)), z + Vector((0, 0, -0.45)) + f * 0.03, 0.008, name="zip"), "DEF-spine.003",
                     kit.mat("glow_jensen_green", GREEN, emission=1.5))
    # Face (heights: see kit.head_box): dark eyes behind thin glasses, warm smile.
    kit.anime_eyes(iris=(0.15, 0.1, 0.07), size=0.028, spacing=0.046, height=1.35)
    kit.brows((0.55, 0.55, 0.57), height=1.72, spacing=0.048, angle=0.1, thick=1.4)
    kit.mouth((0.7, 0.3, 0.3), height=0.75, width=0.032)
    frame = kit.mat("jensen_glasses", (0.08, 0.08, 0.08), roughness=0.3)
    rot = Vector((0, 0, 1)).rotation_difference(f).to_euler()
    for side in (-1, 1):
        c = kit.surface_point(1.35, side * 0.046, 0.02)
        kit.add_part(kit.prim("torus", c, (0.034, 0.034, 0.12), rot=rot, segments=16, name="lens_rim"), "DEF-head", frame)
    kit.add_part(kit.limb(kit.surface_point(1.4, -0.014, 0.022), kit.surface_point(1.4, 0.014, 0.022), 0.004, name="bridge"),
                 "DEF-head", frame)
    # Silver hair, swept back.
    kit.hair_cap(HAIR, brow_frac=1.9, back_frac=0.9, puff=1.1, name="hair")
    swoop = kit.surface_point(1.95, -0.02, 0.02) + Vector((0, 0, 0.03))
    kit.add_part(kit.prim("sphere", swoop, (0.1, 0.07, 0.04), rot=(0.4, -0.1, -0.2), name="swoop"), "DEF-head", kit.mat("jensen_hair2", HAIR))
