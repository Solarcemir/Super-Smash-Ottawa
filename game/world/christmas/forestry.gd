class_name Forestry
extends RefCounted
## Forest-map vegetation for Ottawa (2026-11-28): the forest level's real Poly Haven firs, pines and saplings
## and its golden grass (same Species catalog meshes, materials and LODs) scattered inside the OSM parks —
## wooded parks dense, lawns sparse, grass in patches — in 32 m cells with near/far LODs and visibility
## ranges (world/scatter.gd emitter). Trees get the Christmas snow overlay; nothing lands in a building.
## Forestry.attach(level) runs from Christmas.attach at the end of the city build; --no-forestry skips it.

const CELL := 48.0        ## grass cells
const TREE_CELL := 64.0   ## tree cells: bigger than the forest's 32 m = fewer instance groups
const TREE_FAR_BEGIN := 75.0  ## near LOD within this of the cell centre (covers standing anywhere in the cell)
const TREE_FAR_END := 500.0   ## far LOD stops here (fog hides it); without it every tree in the city drew
const MAX_TREE_VARIANTS := 2
const MAX_GRASS_VARIANTS := 2
const GRASS_VIS_END := 48.0  ## from the cell centre, so grass reaches ~25 m past the camera's cell
const SNOW_SHADER := "res://world/christmas/tree_snow.gdshader"
const TREES: Array[String] = ["tree_large", "pine", "sapling"]
## spec name -> [density on lawns (/m2), density in woods (/m2), min spacing (m), noise threshold]
const PLAN := {
	"tree_large": [1.0 / 240.0, 1.0 / 30.0, 4.5, -0.35],
	"pine": [1.0 / 900.0, 1.0 / 220.0, 6.0, -0.5],
	"sapling": [1.0 / 500.0, 1.0 / 70.0, 2.5, -0.3],
	"grass": [0.22, 0.45, 0.0, 0.12],
}


static func attach(level: Node3D) -> void:
	if "--no-forestry" in OS.get_cmdline_user_args() or level.get_node_or_null("Forestry") != null:
		return
	var d := level.get("d") as CityData
	if d == null or d.parks.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var root := Node3D.new()
	root.name = "Forestry"
	level.add_child(root)
	var specs := Species.build(Species.load_catalog())
	var blocked := _building_grid(d)
	var sc := Scatter.new(null, root)
	var counts := {}
	var snowed := {}
	for spec: Dictionary in specs:
		var nm: String = spec.get("name", "")
		if not PLAN.has(nm):
			continue
		var variants: Array = spec.get("variants", [])
		if variants.is_empty():
			continue
		var far_variants: Array = spec.get("far_variants", [])
		spec = spec.duplicate()
		if not nm in TREES:
			spec["vis_end"] = GRASS_VIS_END
		else:
			spec["far_begin"] = TREE_FAR_BEGIN
			spec["shadow"] = nm != "sapling"
			if variants.size() > MAX_TREE_VARIANTS:
				variants = variants.slice(0, MAX_TREE_VARIANTS)
				far_variants = far_variants.slice(0, MAX_TREE_VARIANTS)
		if not nm in TREES and variants.size() > MAX_GRASS_VARIANTS:
			variants = variants.slice(0, MAX_GRASS_VARIANTS)
			far_variants = far_variants.slice(0, MAX_GRASS_VARIANTS)
		if nm in TREES:
			_snow(variants, snowed)
			_snow(far_variants, snowed)
		counts[nm] = _scatter(d, spec, PLAN[nm], blocked, sc, variants, far_variants)
	for n in root.get_children():
		var mi := n as MultiMeshInstance3D
		if mi and mi.visibility_range_begin > 0.0:
			mi.visibility_range_end = TREE_FAR_END
			mi.visibility_range_end_margin = 60.0
	print("[forestry] %s, %d instance groups, in %d ms" % [counts, root.get_child_count(), Time.get_ticks_msec() - t0])


static func _scatter(d: CityData, spec: Dictionary, plan: Array, blocked: Dictionary, sc: Scatter,
		variants: Array, far_variants: Array) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(spec.get("name", "x"))) + 77
	var nz := FastNoiseLite.new()
	nz.seed = int(spec.get("seed", 1))
	nz.frequency = 1.0 / float(spec.get("noise_scale", 25.0))
	var thr: float = plan[3]
	var sc_range: Array = spec.get("scale", [1.0, 1.0])
	var tilt := deg_to_rad(float(spec.get("tilt", 0.0)))
	var y_off: float = spec.get("y_off", 0.0)
	var spacing: float = plan[2]
	var is_tree := spacing > 0.0
	var cell := TREE_CELL if is_tree else CELL
	var cells: Dictionary = {}
	var total := 0
	for p: Dictionary in d.parks:
		var poly := PackedVector2Array()
		for q: Array in p["r"]:
			poly.append(Vector2(float(q[0]), float(q[1])))
		if poly.size() < 3:
			continue
		var dens: float = plan[1] if bool(p.get("wood", false)) else plan[0]
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			bb = bb.expand(v)
		var occ := {}
		for i in int(bb.get_area() * dens):
			var x := bb.position.x + rng.randf() * bb.size.x
			var z := bb.position.y + rng.randf() * bb.size.y
			if nz.get_noise_2d(x, z) < thr:  # cheap test first: patches / groves
				continue
			var pt := Vector2(x, z)
			if not Geometry2D.is_point_in_polygon(pt, poly):
				continue
			if _in_building(pt, blocked, is_tree):
				continue
			if is_tree:
				var k := Vector2i(floori(x / spacing), floori(z / spacing))
				if occ.has(k):
					continue
				occ[k] = true
			var s := rng.randf_range(float(sc_range[0]), float(sc_range[1]))
			var b := Basis(Vector3.UP, rng.randf() * TAU)
			if tilt > 0.0:
				b = Basis(Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized(), rng.randf() * tilt) * b
			b = b.scaled(Vector3.ONE * s)
			var ck := Vector2i(floori(x / cell), floori(z / cell))
			if not cells.has(ck):
				var arr: Array = []
				for v in variants.size():
					arr.append([])
				cells[ck] = arr
			((cells[ck] as Array)[rng.randi() % variants.size()] as Array).append(
				Transform3D(b, Vector3(x, d.height(x, z) + y_off * s, z)))
			total += 1
	for ck: Vector2i in cells:
		var buckets: Array = cells[ck]
		for v in variants.size():
			var xfs: Array = buckets[v]
			if xfs.is_empty():
				continue
			sc._emit(spec, v, variants[v], xfs, false, ck.x, ck.y)
			if far_variants.size() > v and far_variants[v] != null:
				sc._emit(spec, v, far_variants[v], xfs, true, ck.x, ck.y)
	return total


## Building footprints bucketed per 32 m cell (bounding rect grown 2 m for trees, exact polygon for grass).
static func _building_grid(d: CityData) -> Dictionary:
	var grid := {}
	for b: Dictionary in d.buildings:
		var poly := PackedVector2Array()
		for q: Array in b["r"]:
			poly.append(Vector2(float(q[0]), float(q[1])))
		if poly.size() < 3:
			continue
		var bb := Rect2(poly[0], Vector2.ZERO)
		for v in poly:
			bb = bb.expand(v)
		bb = bb.grow(2.0)
		for cx in range(floori(bb.position.x / CELL), floori(bb.end.x / CELL) + 1):
			for cz in range(floori(bb.position.y / CELL), floori(bb.end.y / CELL) + 1):
				var k := Vector2i(cx, cz)
				if not grid.has(k):
					grid[k] = []
				(grid[k] as Array).append([bb, poly])
	return grid


static func _in_building(p: Vector2, grid: Dictionary, loose: bool) -> bool:
	var k := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	if not grid.has(k):
		return false
	for e: Array in grid[k]:
		if (e[0] as Rect2).has_point(p) and (loose or Geometry2D.is_point_in_polygon(p, e[1])):
			return true
	return false


## Christmas snow overlay (same as Christmas._cold_surfaces) on the tree materials, alpha-cut like the leaves.
static func _snow(variants: Array, done: Dictionary) -> void:
	var sh := load(SNOW_SHADER) as Shader
	for parts: Variant in variants:
		if not (parts is Array):
			continue
		for part: Dictionary in (parts as Array):
			var mesh: Mesh = part.get("mesh")
			if mesh == null or done.has(mesh):
				continue
			done[mesh] = true
			for s in mesh.get_surface_count():
				var base := mesh.surface_get_material(s)
				if base == null or base.next_pass != null:
					continue
				var ov := ShaderMaterial.new()
				ov.shader = sh
				var tex: Texture2D = null
				if base is ShaderMaterial:
					tex = (base as ShaderMaterial).get_shader_parameter("albedo_tex") as Texture2D
				elif base is StandardMaterial3D and (base as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					tex = (base as StandardMaterial3D).albedo_texture
				if tex != null:
					ov.set_shader_parameter("tex", tex)
					ov.set_shader_parameter("use_tex", true)
					ov.set_shader_parameter("cutoff", 0.45)
				base.next_pass = ov
