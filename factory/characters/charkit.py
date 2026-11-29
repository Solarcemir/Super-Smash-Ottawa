"""charkit — shared Blender toolkit to build Super Smash Ottawa fighters procedurally (same format for all).

Every character is a spec file `factory/characters/specs/<id>.py` with a function `build(kit: Kit)`.
`build.py` runs it in Blender and exports:
    game/fighters/roster/<id>/model.glb     armature "Rig" (Quaternius UAL1 skeleton, CC0) + meshes, no animations
    game/fighters/roster/<id>/portrait.png  512x512 bust render for the character select screen
All fighters share the UAL1 skeleton, so the game plays the same animation library on every one of them.

Two ways to dress a character (mix freely):
  * Human body: keep the skinned mannequin, recolour it by region, make the head bigger (anime proportions),
    add shells (jacket/coat that deform with the body) and rigid parts (hair, hats, glasses...).
  * Non-human: kit.hide_body() and build it from rigid parts, each glued to one bone with kit.add_part().
Colours become flat toon materials in Godot (fighters/core/toon.gdshader). Materials named "eye*" or
"glow*" render unshaded/emissive there. Keep characters ~1.8 m tall, facing -Y (Blender front).
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

# "realistic" (default since 2026-11-28): near-human head size, smaller eyes, subdivided body/clothes.
# "anime": the original big heads and eyes. Set CHARKIT_STYLE=anime to build that way.
STYLE = os.environ.get("CHARKIT_STYLE", "realistic")
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BASE_GLB = os.path.join(ROOT, "game", "fighters", "core", "anim", "ual1.glb")

# Mannequin regions by dominant bone (vertex group) of each face.
REGION_OF_BONE = {
    "DEF-head": "head", "DEF-neck": "neck",
    "DEF-spine.001": "torso", "DEF-spine.002": "torso", "DEF-spine.003": "chest",
    "DEF-hips": "hips",
    "DEF-shoulder.L": "upper_arm", "DEF-shoulder.R": "upper_arm",
    "DEF-upper_arm.L": "upper_arm", "DEF-upper_arm.R": "upper_arm",
    "DEF-forearm.L": "forearm", "DEF-forearm.R": "forearm",
    "DEF-thigh.L": "thigh", "DEF-thigh.R": "thigh",
    "DEF-shin.L": "shin", "DEF-shin.R": "shin",
    "DEF-foot.L": "foot", "DEF-foot.R": "foot", "DEF-toe.L": "foot", "DEF-toe.R": "foot",
}
# Everything else (fingers, thumbs, hands) -> "hand".
REGIONS = ["head", "neck", "chest", "torso", "hips", "upper_arm", "forearm", "hand", "thigh", "shin", "foot"]


def _region(bone: str) -> str:
    return REGION_OF_BONE.get(bone, "hand")


class Kit:
    def __init__(self, char_id: str):
        self.id = char_id
        self.mats: dict[str, bpy.types.Material] = {}
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=BASE_GLB)
        for a in list(bpy.data.actions):
            bpy.data.actions.remove(a)
        self.rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        self.rig.name = "Rig"
        self.rig.animation_data_clear()
        self.body = None
        for o in list(bpy.data.objects):
            if o.type == "MESH" and o.name.startswith("Mannequin"):
                self.body = o
                o.name = "Body"
            elif o.type == "MESH":
                bpy.data.objects.remove(o)
        # Reset to rest pose so bone positions below are the bind pose.
        for pb in self.rig.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)
        bpy.context.view_layer.update()
        toe = self.bone_head("DEF-toe.L")
        foot = self.bone_head("DEF-foot.L")
        f = Vector((toe.x - foot.x, toe.y - foot.y, 0.0))
        self.forward = f.normalized() if f.length > 1e-4 else Vector((0, -1, 0))
        self.right = self.forward.cross(Vector((0, 0, 1))).normalized()

    # ------------------------------------------------------------ skeleton helpers
    def bone_head(self, name: str) -> Vector:
        return self.rig.matrix_world @ self.rig.data.bones[name].head_local

    def bone_tail(self, name: str) -> Vector:
        return self.rig.matrix_world @ self.rig.data.bones[name].tail_local

    def head_center(self) -> Vector:
        if STYLE == "realistic" and self.body is not None:
            lo, hi = self.head_box()  # the real head mesh: the head bone is only ~8 cm long
            return (lo + hi) * 0.5
        return (self.bone_head("DEF-head") + self.bone_tail("DEF-head")) * 0.5

    # ------------------------------------------------------------ materials
    def mat(self, name: str, color, roughness: float = 0.6, emission: float = 0.0):
        """Flat colour material. name 'eye*' / 'glow*' -> unshaded/emissive in Godot."""
        if name in self.mats:
            return self.mats[name]
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        rgba = (*color[:3], 1.0)
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = roughness
        if emission > 0.0:
            bsdf.inputs["Emission Color"].default_value = rgba
            bsdf.inputs["Emission Strength"].default_value = emission
        m.diffuse_color = rgba  # viewport / workbench portrait colour
        self.mats[name] = m
        return m

    # ------------------------------------------------------------ human body
    def paint_body(self, colors: dict, default=(0.95, 0.78, 0.66)):
        """colors: region -> (r,g,b). Regions: head neck chest torso hips upper_arm forearm hand thigh shin foot."""
        body = self.body
        me = body.data
        me.materials.clear()
        slots = {}
        for r in REGIONS:
            c = colors.get(r, default)
            name = f"{self.id}_{r}"
            me.materials.append(self.mat(name, c))
            slots[r] = len(me.materials) - 1
        groups = {g.index: g.name for g in body.vertex_groups}
        dominant = []
        for v in me.vertices:
            best, bw = "", -1.0
            for g in v.groups:
                if g.weight > bw:
                    best, bw = groups.get(g.group, ""), g.weight
            dominant.append(best)
        for p in me.polygons:
            counts = {}
            for vi in p.vertices:
                r = _region(dominant[vi])
                counts[r] = counts.get(r, 0) + 1
            p.material_index = slots[max(counts, key=counts.get)]

    def scale_head(self, factor: float = 1.25):
        """Bigger head (anime proportions) without touching the skeleton: scale head-weighted vertices."""
        if STYLE == "realistic":
            factor = 1.0 + (factor - 1.0) * 0.35  # keep a hint of the caricature, human proportions
        body = self.body
        gi = body.vertex_groups.get("DEF-head")
        if gi is None:
            return
        pivot = body.matrix_world.inverted() @ self.bone_head("DEF-head")
        for v in body.data.vertices:
            w = 0.0
            for g in v.groups:
                if g.group == gi.index:
                    w = g.weight
            if w > 0.0:
                s = 1.0 + (factor - 1.0) * w
                v.co = pivot + (v.co - pivot) * s
        self._head_scale = factor

    def fatten(self, torso: float = 1.7, limbs: float = 1.35, belly: float = 0.9, neck: float = 1.3, jowls: float = 1.0):
        """Very fat body (call before paint/shell; shells copy the body): torso pushed out horizontally from the
        spine with an extra belly bulge in front, arms/legs/neck thickened around their own bones."""
        body = self.body
        groups = {g.index: g.name for g in body.vertex_groups}
        mw = body.matrix_world
        inv = mw.inverted()
        spine = self.bone_head("DEF-spine.001")
        cx, cy, bz = spine.x, spine.y, spine.z
        for v in body.data.vertices:
            best, bw = "", -1.0
            for g in v.groups:
                if g.weight > bw:
                    best, bw = groups.get(g.group, ""), g.weight
            region = _region(best)
            co = mw @ v.co
            if region in ("torso", "chest", "hips"):
                k = torso if region != "chest" else 1.0 + (torso - 1.0) * 0.7
                off = Vector((co.x - cx, co.y - cy, 0.0))
                front = max(0.0, off.normalized().dot(self.forward)) if off.length > 1e-4 else 0.0
                bulge = belly * front * math.exp(-((co.z - (bz + 0.03)) / 0.22) ** 2)
                co = Vector((cx + off.x * (k + bulge * 0.4), cy + off.y * (k + bulge), co.z))
            elif region == "head" and jowls > 1.0 and co.z < self.face_z(1.1):  # chubby cheeks and chin
                hc = self.bone_head("DEF-head")
                k = 1.0 + (jowls - 1.0) * min(1.0, (self.face_z(1.1) - co.z) / 0.08)
                co = Vector((hc.x + (co.x - hc.x) * k, hc.y + (co.y - hc.y) * k, co.z))
            elif region in ("upper_arm", "forearm", "thigh", "shin", "neck") and best in self.rig.data.bones:
                a, b = self.bone_head(best), self.bone_tail(best)
                ab = b - a
                t = max(0.0, min(1.0, (co - a).dot(ab) / max(ab.length_squared, 1e-6)))
                axis = a + ab * t
                co = axis + (co - axis) * (neck if region == "neck" else limbs)
            v.co = inv @ co

    def hide_body(self):
        """Non-human characters: drop the mannequin, build everything from parts."""
        bpy.data.objects.remove(self.body)
        self.body = None

    def shell(self, regions, color, offset: float = 0.015, name: str = "shell"):
        """Clothing shell over body regions (jacket, coat, gloves) that deforms with the body."""
        body = self.body
        dup = body.copy()
        dup.data = body.data.copy()
        dup.name = f"{self.id}_{name}"
        bpy.context.collection.objects.link(dup)
        m = self.mat(f"{self.id}_{name}", color)
        slots = [i for i, mm in enumerate(dup.data.materials) if mm and any(mm.name == f"{self.id}_{r}" for r in regions)]
        bm = bmesh.new()
        bm.from_mesh(dup.data)
        kill = [f for f in bm.faces if f.material_index not in slots]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        for v in bm.verts:
            v.co += v.normal * offset
        bm.to_mesh(dup.data)
        bm.free()
        dup.data.materials.clear()
        dup.data.materials.append(m)
        dup["subdiv"] = True
        return dup

    # ------------------------------------------------------------ rigid parts
    def add_part(self, obj, bone: str, material=None):
        """Glue a mesh to one bone (weight 1). Use for hair, hats, props and non-human bodies."""
        if material is not None:
            obj.data.materials.clear()
            obj.data.materials.append(material)
        vg = obj.vertex_groups.new(name=bone)
        vg.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = self.rig
        obj.parent = self.rig
        obj.matrix_parent_inverse = self.rig.matrix_world.inverted()
        return obj

    def prim(self, kind: str, loc, scale=(1, 1, 1), rot=(0, 0, 0), segments: int = 24, name: str = "part"):
        """kind: sphere | cube | cylinder | cone | torus. loc/scale/rot in world space (metres, radians)."""
        if kind == "sphere":
            bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=max(8, segments // 2), location=loc)
        elif kind == "cube":
            bpy.ops.mesh.primitive_cube_add(location=loc)
        elif kind == "cylinder":
            bpy.ops.mesh.primitive_cylinder_add(vertices=segments, location=loc)
        elif kind == "cone":
            bpy.ops.mesh.primitive_cone_add(vertices=segments, location=loc)
        elif kind == "torus":
            bpy.ops.mesh.primitive_torus_add(major_segments=segments, minor_segments=10, location=loc)
        o = bpy.context.active_object
        o.name = f"{self.id}_{name}"
        o.scale = scale
        o.rotation_euler = rot
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        bpy.ops.object.shade_smooth()
        return o

    def limb(self, a: Vector, b: Vector, radius: float, name: str = "limb", segments: int = 12):
        """Cylinder from point a to point b (for stick arms, antlers, tie, bat...)."""
        d = b - a
        o = self.prim("cylinder", (a + b) * 0.5, (radius, radius, d.length * 0.5), segments=segments, name=name)
        o.rotation_euler = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_euler()
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        return o

    def surface_point(self, height_frac: float, side: float = 0.0, out: float = 0.0) -> Vector:
        """Point on the front of the head: height_frac 0 = head bone base, 1 = top; side +right/-left (m)."""
        hb, ht = self.bone_head("DEF-head"), self.bone_tail("DEF-head")
        p = hb.lerp(ht, height_frac) + self.right * side
        targets = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(("Body", f"{self.id}_headbase"))]
        best = None
        dg = bpy.context.evaluated_depsgraph_get()
        start_w = p + self.forward * 0.6
        for t in targets:
            # BVHTree.FromObject works in the object's local space: ray-cast there, convert back.
            mw = t.matrix_world
            inv = mw.inverted()
            tree = BVHTree.FromObject(t, dg)
            start = inv @ start_w
            direction = (inv.to_3x3() @ -self.forward).normalized()
            loc, _n, _i, _d = tree.ray_cast(start, direction, 2.0)
            if loc is not None:
                loc_w = mw @ loc
                dist = (loc_w - start_w).length
                if best is None or dist < best[1]:
                    best = (loc_w, dist)
        base = best[0] if best else p + self.forward * 0.12
        return base + self.forward * out

    # ------------------------------------------------------------ face + hair
    def anime_eyes(self, iris=(0.15, 0.35, 0.9), size: float = 0.034, spacing: float = 0.042, height: float = 0.42):
        """Big anime eyes: white, iris, pupil and a highlight, glued to the head (smaller in realistic style)."""
        if STYLE == "realistic":
            size *= 0.62
        white = self.mat("eye_white", (1, 1, 1))
        iris_m = self.mat(f"eye_iris_{self.id}", iris)
        pupil = self.mat("eye_pupil", (0.02, 0.02, 0.04))
        shine = self.mat("eye_shine", (1, 1, 1), emission=2.0)
        rot = Vector((0, 0, 1)).rotation_difference(-self.forward).to_euler()
        for side in (-1, 1):
            c = self.surface_point(height, side * spacing, 0.004)
            for kind, mat, sc, push, up in (("white", white, (1.0, 1.25, 0.35), 0.000, 0.0),
                                             ("iris", iris_m, (0.72, 1.0, 0.3), 0.006, -0.002),
                                             ("pupil", pupil, (0.38, 0.55, 0.3), 0.010, -0.002),
                                             ("shine", shine, (0.22, 0.22, 0.3), 0.013, 0.010)):
                o = self.prim("sphere", c + self.forward * push + Vector((0, 0, up)) + self.right * side * 0.004 * (kind == "shine"),
                              (size * sc[0], size * sc[1], size * sc[2]), rot=rot, segments=16, name=f"eye_{kind}")
                self.add_part(o, "DEF-head", mat)

    def brows(self, color, height: float = 0.58, spacing: float = 0.045, angle: float = 0.15, thick: float = 1.0):
        m = self.mat(f"{self.id}_brow", color)
        for side in (-1, 1):
            c = self.surface_point(height, side * spacing, 0.003)
            o = self.prim("cube", c, (0.026, 0.006 * thick, 0.005 * thick), rot=(0, side * angle, 0), name="brow")
            self.add_part(o, "DEF-head", m)

    def mouth(self, color=(0.45, 0.12, 0.12), height: float = 0.2, width: float = 0.028):
        o = self.prim("cube", self.surface_point(height, 0.0, 0.002), (width, 0.004, 0.005), name="mouth")
        self.add_part(o, "DEF-head", self.mat(f"{self.id}_mouth", color))

    def head_box(self):
        """(lo, hi) world bounds of the real head mesh after scale_head(). The head bone is short (~8 cm)
        while the mesh is ~28 cm tall: place hats/hair from these bounds, and faces at surface_point()
        fractions ~0.75 (mouth), ~1.35 (eyes), ~1.75 (brows)."""
        body = self.body
        gi = body.vertex_groups["DEF-head"].index
        pts = [body.matrix_world @ v.co for v in body.data.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
        lo = Vector((min(q.x for q in pts), min(q.y for q in pts), min(q.z for q in pts)))
        hi = Vector((max(q.x for q in pts), max(q.y for q in pts), max(q.z for q in pts)))
        return lo, hi

    def face_z(self, frac: float) -> float:
        """World height of a surface_point() fraction (for hats/hair lines)."""
        return self.bone_head("DEF-head").lerp(self.bone_tail("DEF-head"), frac).z

    def hair_cap(self, color, brow_frac: float = 1.8, back_frac: float = 0.6, puff: float = 1.08, name: str = "hair_cap",
                 roughness: float = 0.4, squash=(1.0, 1.0, 1.0)):
        """Hair/hat shell fitted to the real head: an ellipsoid around head_box(), cut at the brow line on
        the face side and lower at the back (brow_frac/back_frac are surface_point fractions)."""
        lo, hi = self.head_box()
        c = (lo + hi) * 0.5
        ext = (hi - lo) * 0.5 * puff
        ext = Vector((ext.x * squash[0], ext.y * squash[1], ext.z * squash[2]))
        cap = self.prim("sphere", c, (ext.x, ext.y, ext.z), segments=32, name=name)
        bz, kz = self.face_z(brow_frac), self.face_z(back_frac)
        bm = bmesh.new()
        bm.from_mesh(cap.data)
        kill = []
        for fc in bm.faces:
            q = cap.location + fc.calc_center_median()
            t = max(0.0, min(1.0, ((q - c).dot(self.forward) / max(ext.y, 1e-4) + 1.0) * 0.5))
            if q.z < kz + (bz - kz) * t:
                kill.append(fc)
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(cap.data)
        bm.free()
        return self.add_part(cap, "DEF-head", self.mat(f"{self.id}_{name}", color, roughness=roughness))

    def hair_spikes(self, color, count: int = 22, length: float = 0.16, radius: float = 0.05, style: str = "spiky", seed: int = 1):
        """Anime hair from cones on the back/top of the skull. style: spiky | swept | short."""
        import random
        rnd = random.Random(seed)
        m = self.mat(f"{self.id}_hair", color, roughness=0.4)
        c = self.head_center()
        hb, ht = self.bone_head("DEF-head"), self.bone_tail("DEF-head")
        r_head = (ht - hb).length * 0.62 * getattr(self, "_head_scale", 1.0)
        cap = self.prim("sphere", c + Vector((0, 0, r_head * 0.12)) - self.forward * r_head * 0.08,
                        (r_head * 1.02, r_head * 1.05, r_head * 0.95), name="hair_cap")
        # Cut the cap's face side so the face stays visible.
        bm = bmesh.new()
        bm.from_mesh(cap.data)
        kill = [f for f in bm.faces if (f.calc_center_median() - (c - cap.location)).dot(self.forward) > r_head * 0.25
                and f.calc_center_median().z < (c - cap.location).z + r_head * 0.55]
        bmesh.ops.delete(bm, geom=kill, context="FACES")
        bm.to_mesh(cap.data)
        bm.free()
        self.add_part(cap, "DEF-head", m)
        for i in range(count):
            th = rnd.uniform(0.0, math.tau)
            ph = rnd.uniform(0.1, 1.0 if style != "short" else 0.6)
            d = (Vector((math.cos(th), math.sin(th), 0)) * math.sin(ph) + Vector((0, 0, math.cos(ph)))).normalized()
            if d.dot(self.forward) > 0.35 and d.z < 0.6:
                continue  # keep the face clear
            if style == "swept":
                d = (d - self.forward * 0.8 + Vector((0, 0, 0.3))).normalized()
            base = c + d * r_head * 0.9
            ln = length * rnd.uniform(0.7, 1.3) * (0.55 if style == "short" else 1.0)
            o = self.prim("cone", base + d * ln * 0.5, (radius, radius, ln * 0.5), segments=6, name="hair_spike")
            o.rotation_euler = Vector((0, 0, 1)).rotation_difference(d).to_euler()
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
            self.add_part(o, "DEF-head", m)

    # ------------------------------------------------------------ export
    def finish(self):
        """Join parts per bone/material isn't needed; just make sure everything is skinned and selected."""
        for o in bpy.data.objects:
            if o.type == "MESH" and not any(m.type == "ARMATURE" for m in o.modifiers):
                self.add_part(o, "DEF-spine.003")

    def _subdivide(self):
        """Realistic style: one Catmull-Clark level on the skinned body and clothing shells (before the
        armature in the stack; the glTF export applies it and keeps the weights)."""
        for o in bpy.data.objects:
            if o.type != "MESH" or not (o.name == "Body" or o.get("subdiv")):
                continue
            mod = o.modifiers.new("Subdiv", "SUBSURF")
            mod.levels = 1
            mod.render_levels = 1
            with bpy.context.temp_override(object=o):
                bpy.ops.object.modifier_move_to_index(modifier="Subdiv", index=0)

    def export(self):
        self.finish()
        if STYLE == "realistic":
            self._subdivide()
        out_dir = os.path.join(ROOT, "game", "fighters", "roster", self.id)
        os.makedirs(out_dir, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in bpy.data.objects:
            if o.type in ("MESH", "ARMATURE"):
                o.select_set(True)
        path = os.path.join(out_dir, "model.glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                                  export_animations=False, export_apply=True, export_skins=True, export_yup=True)
        self.render_portrait(os.path.join(out_dir, "portrait.png"))
        return path

    def render_preview(self, path: str):
        """Full-body 3/4 view for reviewing a character (written to shots/, not shipped)."""
        scene = bpy.context.scene
        scene.render.resolution_x = 640
        scene.render.resolution_y = 800
        cam_data = bpy.data.cameras.new("PreviewCam")
        cam_data.lens = 50
        cam = bpy.data.objects.new("PreviewCam", cam_data)
        bpy.context.collection.objects.link(cam)
        target = Vector((0, 0, 0.95))
        cam.location = target + (self.forward * 3.6 + self.right * 1.6) + Vector((0, 0, 0.35))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(cam)

    def render_portrait(self, path: str):
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_WORKBENCH"
        scene.display.shading.light = "STUDIO"
        scene.display.shading.color_type = "MATERIAL"
        scene.display.shading.show_cavity = True
        scene.render.film_transparent = True
        scene.render.resolution_x = 512
        scene.render.resolution_y = 512
        c = self.head_center() + Vector((0, 0, -0.08))
        cam_data = bpy.data.cameras.new("PortraitCam")
        cam_data.lens = 70
        cam = bpy.data.objects.new("PortraitCam", cam_data)
        bpy.context.collection.objects.link(cam)
        cam.location = c + self.forward * 1.25 + Vector((0, 0, 0.05))
        cam.rotation_euler = (-self.forward).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(cam)
