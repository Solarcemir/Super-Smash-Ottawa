class_name Species
extends RefCounted
## Builds scatter species specs from assets/catalog.json (with procedural fallbacks).

const CATALOG := "res://assets/catalog.json"
const FOLIAGE_SHADER := "res://world/foliage.gdshader"

static var _scene_cache := {}
static var _mat_cache := {}


static func load_catalog() -> Array:
	if not FileAccess.file_exists(CATALOG):
		return []
	var f := FileAccess.open(CATALOG, FileAccess.READ)
	var j = JSON.parse_string(f.get_as_text())
	if j is Dictionary and j.has("assets"):
		return j.assets
	return []


static func by_role(cat: Array, role: String) -> Array:
	return cat.filter(func(a): return a.get("role", "") == role)


static func find_id(cat: Array, id: String) -> Dictionary:
	for a in cat:
		if a.get("id", "") == id:
			return a
	return {}


static func _node_xf(part: Node3D, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = part
	while n != top and n != null:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Foliage material (recolour/backlight) built from a glTF material's albedo texture.
static func foliage_material(src: Material, dry: float, tint: Color, wind: float, backlight := 0.8) -> Material:
	var key := "%s_%f_%s_%f" % [src.get_instance_id() if src else 0, dry, tint, wind]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = load(FOLIAGE_SHADER)
	if src is BaseMaterial3D and (src as BaseMaterial3D).albedo_texture:
		sm.set_shader_parameter("albedo_tex", (src as BaseMaterial3D).albedo_texture)
	sm.set_shader_parameter("dry", dry)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("wind", wind)
	sm.set_shader_parameter("backlight_amt", backlight)
	_mat_cache[key] = sm
	return sm


## Variant = list of {mesh, xf}; origin moved to the base centre of the variant.
## foliage: {dry, tint, wind, backlight} or empty to keep the glTF materials.
static func variant(asset: Dictionary, node_name: String, foliage := {}, path_override := "", recenter := true) -> Array:
	var path: String = String(path_override if path_override != "" else asset.path).trim_suffix(".import")
	if not _scene_cache.has(path):
		_scene_cache[path] = (load(path) as PackedScene).instantiate()
	var scene: Node = _scene_cache[path]
	var top: Node = scene if (node_name == "" or scene.name == node_name) else scene.find_child(node_name, true, false)
	if top == null:
		push_warning("[species] node %s not in %s" % [node_name, path])
		return []
	var parts: Array = []
	var meshes: Array = []
	if top is MeshInstance3D:
		meshes.append(top)
	for c in top.find_children("*", "MeshInstance3D", true, false):
		meshes.append(c)
	var box := AABB()
	var first := true
	for mi in meshes:
		var xf := _node_xf(mi, top)
		var bb: AABB = xf * (mi.mesh as Mesh).get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		parts.append({"mesh": mi.mesh, "xf": xf})
	if parts.is_empty():
		return []
	var shift := Transform3D(Basis.IDENTITY, Vector3(-(box.position.x + box.size.x * 0.5), -box.position.y, -(box.position.z + box.size.z * 0.5))) if recenter else Transform3D.IDENTITY
	var out: Array = []
	for p in parts:
		var mesh: Mesh = p.mesh
		if not foliage.is_empty():
			mesh = mesh.duplicate()
			for s in mesh.get_surface_count():
				mesh.surface_set_material(s, foliage_material(p.mesh.surface_get_material(s), foliage.get("dry", 0.0), foliage.get("tint", Color.WHITE), foliage.get("wind", 0.0), foliage.get("backlight", 0.8)))
		out.append({"mesh": mesh, "xf": shift * p.xf})
	return out


static func _variants(asset: Dictionary, names: Array, foliage := {}) -> Array:
	var v: Array = []
	for n in names:
		var pv := variant(asset, n, foliage)
		if not pv.is_empty():
			v.append(pv)
	return v


static func _names(asset: Dictionary, contains: Array = []) -> Array:
	var r: Array = []
	for v in asset.get("variants", []):
		var nm: String = v.node
		if contains.is_empty():
			r.append(nm)
		else:
			for c in contains:
				if nm.contains(c):
					r.append(nm)
					break
	return r


static func build(cat: Array) -> Array:
	var specs: Array = []
	# ---- trees (real LOD assets if the catalog has them, else procedural stand-ins)
	var trees_real := false
	for role in ["tree_large", "tree_small", "sapling"]:
		for a in by_role(cat, role):
			if a.has("lods"):
				trees_real = true
	if not trees_real:
		var ntree := {"tree_large": 26.0, "tree_small": 12.0, "sapling": 4.5}
		var dens := {"tree_large": 1.0 / 60.0, "tree_small": 1.0 / 90.0, "sapling": 1.0 / 90.0}
		var sp := {"tree_large": 2.5, "tree_small": 2.0, "sapling": 1.4}
		for role in ["tree_large", "tree_small", "sapling"]:
			var h: float = ntree[role]
			specs.append({
				"name": role, "seed": 3, "density": dens[role], "clear_w": -1.0, "noise_scale": 40.0,
				"noise_thr": -0.4, "dmin": 3.0 if role == "tree_large" else 2.2, "slope_max": 0.5,
				"scale": [0.7, 1.25], "tilt": 2.0, "spacing": sp[role], "shadow": true, "far_begin": 70.0,
				"variants": [[{"mesh": FallbackMeshes.conifer(h, true), "xf": Transform3D.IDENTITY}]],
				"far_variants": [[{"mesh": FallbackMeshes.conifer(h, false), "xf": Transform3D.IDENTITY}]],
			})
	if trees_real:
		var cfg := {"tree_large": [1.0 / 26.0, 3.0, 2.4], "pine": [1.0 / 500.0, 3.0, 4.0], "tree_small": [1.0 / 300.0, 6.0, 3.0], "sapling": [1.0 / 35.0, 5.0, 1.8]}
		for role in cfg:
			var near_v: Array = []
			var far_v: Array = []
			var arole: String = "tree_large" if role == "pine" else role
			for a in by_role(cat, arole):
				if not a.has("lods"):
					continue
				if role == "tree_large" and not String(a.id).begins_with("fir"):
					continue
				if role == "pine" and not String(a.id).begins_with("pine"):
					continue
				var nv := variant(a, "", {}, a.lods.near, false)
				if nv.is_empty():
					continue
				near_v.append(nv)
				far_v.append(variant(a, "", {}, a.lods.far, false))
			if near_v.is_empty():
				continue
			specs.append({
				"name": role, "seed": 3, "density": cfg[role][0], "clear_w": -0.8, "noise_scale": 40.0,
				"noise_thr": -0.6, "dmin": cfg[role][1], "slope_max": 0.5, "scale": [0.8, 1.25], "xz": [1.0, 1.4], "tilt": 2.0,
				"spacing": cfg[role][2], "shadow": true, "far_begin": 48.0,
				"variants": near_v, "far_variants": far_v,
			})
	# ---- grass (golden, sunny clearings)
	var gold_grass := {"dry": 1.0, "tint": Color.WHITE, "wind": 0.04, "backlight": 1.0}
	var gvars: Array = []
	var g1 := find_id(cat, "grass_medium_01")
	if not g1.is_empty():
		gvars.append_array(_variants(g1, ["grass_medium_01_mid_b_LOD0", "grass_medium_01_mid_c_LOD0", "grass_medium_01_tall_a_LOD0", "grass_medium_01_tall_b_LOD0", "grass_medium_01_tall_c_LOD0", "grass_medium_01_tall_a_LOD0"], gold_grass))
	var g2 := find_id(cat, "grass_medium_02")
	if not g2.is_empty():
		gvars.append_array(_variants(g2, ["grass_medium_02_a", "grass_medium_02_c"], gold_grass))
	if gvars.is_empty():
		for i in 3:
			gvars.append([{"mesh": FallbackMeshes.grass_clump(14, 0.9, i), "xf": Transform3D.IDENTITY}])
	var near_clumps: Array = []
	var far_clumps: Array = []
	for i in 4:
		near_clumps.append([{"mesh": FallbackMeshes.blade_clump(14, 0.95, 100 + i), "xf": Transform3D.IDENTITY}])
		far_clumps.append([{"mesh": FallbackMeshes.blade_clump(14, 1.0, 200 + i), "xf": Transform3D.IDENTITY}])
	specs.append({
		"name": "grass", "seed": 5, "density": 6.0, "clear_w": 0.35, "noise_scale": 18.0, "noise_thr": -1.0,
		"dmin": 1.1, "dmax": 26.0, "slope_max": 0.55, "scale": [0.8, 1.5], "tilt": 6.0, "y_off": -0.03,
		"vis_end": 26.0, "shadow": false, "variants": near_clumps,
	})
	specs.append({
		"name": "grass_far", "seed": 15, "density": 0.9, "clear_w": 0.6, "noise_scale": 18.0, "noise_thr": -0.6,
		"dmin": 22.0, "slope_max": 0.55, "scale": [1.5, 2.4], "tilt": 6.0, "y_off": -0.03,
		"vis_end": 70.0, "shadow": false, "variants": far_clumps,
	})
	# a sparser, greener under-storey of grass in the forest
	specs.append({
		"name": "grass_forest", "seed": 6, "density": 0.5, "clear_w": -0.2, "noise_scale": 12.0, "noise_thr": 0.0,
		"dmin": 2.0, "slope_max": 0.5, "scale": [2.2, 3.4], "tilt": 8.0, "y_off": -0.03, "vis_end": 35.0,
		"shadow": false, "variants": _variants(g1, ["grass_medium_01_tall_a_LOD0", "grass_medium_01_tall_b_LOD0"], {"dry": 0.55, "tint": Color(0.7, 0.8, 0.5), "wind": 0.03, "backlight": 0.9}) if not g1.is_empty() else [],
	})
	# ---- ferns in shade
	var f2 := find_id(cat, "fern_02")
	if not f2.is_empty():
		specs.append({
			"name": "fern", "seed": 7, "density": 0.4, "clear_w": -0.9, "noise_scale": 14.0, "noise_thr": -0.1,
			"dmin": 2.0, "slope_max": 0.55, "scale": [1.3, 2.4], "tilt": 5.0, "y_off": -0.02, "vis_end": 60.0,
			"shadow": false, "variants": _variants(f2, _names(f2), {"dry": 0.25, "tint": Color(0.75, 0.85, 0.5), "wind": 0.02, "backlight": 1.0}),
		})
	# ---- shrubs
	for sid in ["shrub_03"]:
		var sa := find_id(cat, sid)
		if not sa.is_empty():
			specs.append({
				"name": sid, "seed": 8, "density": 0.06, "clear_w": -0.4, "noise_scale": 25.0, "noise_thr": -0.1,
				"dmin": 2.5, "slope_max": 0.55, "scale": [3.0, 5.5], "tilt": 4.0, "y_off": -0.02, "vis_end": 110.0,
				"shadow": true, "variants": _variants(sa, _names(sa), {"dry": 0.2, "tint": Color(0.8, 0.85, 0.5), "wind": 0.02, "backlight": 0.9}),
			})
	# ---- rocks (moss sets are 5-11k tris per rock; boulder is heavy so only a few)
	for rid in ["rock_moss_set_01", "rock_moss_set_02"]:
		var ra := find_id(cat, rid)
		if not ra.is_empty():
			specs.append({
				"name": rid, "seed": 9, "density": 0.0012, "clear_w": 0.0, "noise_scale": 30.0, "noise_thr": -0.3,
				"dmin": 2.0, "slope_max": 0.75, "scale": [0.5, 1.2], "tilt": 10.0, "align": 0.4, "y_off": -0.2,
				"vis_end": 130.0, "shadow": true, "variants": _variants(ra, _names(ra)),
			})
	var b1 := find_id(cat, "boulder_01")
	if not b1.is_empty():
		specs.append({
			"name": "boulder_01", "seed": 10, "density": 0.0004, "noise_scale": 40.0, "noise_thr": -0.5,
			"dmin": 3.5, "slope_max": 0.7, "scale": [1.5, 2.6], "align": 0.3, "y_off": -0.3, "vis_end": 150.0,
			"shadow": true, "max_per_cell": 1, "variants": _variants(b1, _names(b1)),
		})
	# ---- deadwood
	var db := find_id(cat, "dry_branches_medium_01")
	if not db.is_empty():
		specs.append({
			"name": "dry_branches", "seed": 11, "density": 0.004, "clear_w": -0.2, "noise_scale": 20.0, "noise_thr": -0.2,
			"dmin": 2.0, "slope_max": 0.55, "scale": [1.5, 3.0], "tilt": 8.0, "y_off": 0.0, "vis_end": 55.0,
			"shadow": false, "variants": _variants(db, _names(db)),
		})
	for did in ["tree_stump_01", "tree_stump_02", "dead_tree_trunk"]:
		var da := find_id(cat, did)
		if not da.is_empty():
			specs.append({
				"name": did, "seed": 12, "density": 0.00012, "noise_scale": 40.0, "noise_thr": -0.6,
				"dmin": 3.0, "slope_max": 0.5, "scale": [0.8, 1.3], "align": 0.2, "y_off": -0.05,
				"vis_end": 90.0, "shadow": true, "max_per_cell": 1, "variants": _variants(da, _names(da)),
			})
	# ---- tiny ground cover
	var mo := find_id(cat, "moss_01")
	if not mo.is_empty():
		specs.append({
			"name": "moss", "seed": 13, "density": 0.15, "clear_w": -0.6, "noise_scale": 10.0, "noise_thr": 0.1,
			"dmin": 2.0, "slope_max": 0.6, "scale": [5.0, 9.0], "y_off": -0.01, "vis_end": 35.0,
			"shadow": false, "variants": _variants(mo, _names(mo, ["_a_", "_b_", "_c_"])),
		})
	return specs.filter(func(s): return not s.variants.is_empty())
