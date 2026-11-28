class_name Scatter
extends RefCounted
## Chunked MultiMesh scatter. One MultiMeshInstance3D per (32 m cell, variant, mesh part), so
## frustum culling and per-instance visibility ranges work at cell level.
##
## A species spec (Dictionary):
##   name, variants: Array[Array[{mesh, xf}]]   (each variant = list of mesh parts, base-centred)
##   far_variants (optional, same length as variants, or empty)  far LOD parts
##   density (candidates / m^2), clear_w (-1 shade .. +1 sunny clearing), noise_scale, noise_thr,
##   dmin / dmax (trail distance), slope_max (0..1 = 1 - normal.y), scale [min,max], tilt (deg),
##   align (0..1 follow terrain normal), y_off, spacing (m, 0 = none), vis_end, far_begin,
##   shadow (bool), max_per_cell (cap), seed

const CELL := 32.0

var terrain: TerrainGen
var root: Node3D
var stats := {}


func _init(t: TerrainGen, parent: Node3D) -> void:
	terrain = t
	root = parent


func run(specs: Array) -> void:
	for spec in specs:
		_scatter_species(spec)


func _scatter_species(spec: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spec.get("seed", 1)) * 7919 + hash(spec.name)
	var nz := FastNoiseLite.new()
	nz.seed = rng.seed
	nz.frequency = 1.0 / float(spec.get("noise_scale", 25.0))
	nz.fractal_octaves = 2
	var thr: float = spec.get("noise_thr", 0.0)
	var dens: float = spec.density
	var clear_w: float = spec.get("clear_w", 0.0)
	var dmin: float = spec.get("dmin", 0.0)
	var dmax: float = spec.get("dmax", 999.0)
	var smax: float = spec.get("slope_max", 0.6)
	var sc: Array = spec.get("scale", [1.0, 1.0])
	var tilt: float = deg_to_rad(spec.get("tilt", 0.0))
	var align: float = spec.get("align", 0.0)
	var y_off: float = spec.get("y_off", 0.0)
	var spacing: float = spec.get("spacing", 0.0)
	var xz_r: Array = spec.get("xz", [1.0, 1.0])
	var cap: int = spec.get("max_per_cell", 100000)
	var variants: Array = spec.variants
	var far_variants: Array = spec.get("far_variants", [])
	var occupied := {}
	var total := 0
	var cells := int(TerrainGen.SIZE / CELL)
	for cz in cells:
		for cx in cells:
			var buckets: Array = []
			for v in variants.size():
				buckets.append([])
			var x0 := cx * CELL - TerrainGen.SIZE * 0.5
			var z0 := cz * CELL - TerrainGen.SIZE * 0.5
			var tries := int(dens * CELL * CELL)
			var accepted := 0
			for i in tries:
				var x := x0 + rng.randf() * CELL
				var z := z0 + rng.randf() * CELL
				var m := smoothstep(thr - 0.2, thr + 0.2, nz.get_noise_2d(x, z))
				if m <= 0.0 or rng.randf() > m:
					continue
				var d := terrain.dist_at(x, z)
				if d < dmin or d > dmax:
					continue
				var clr := terrain.clearing_at(x, z)
				if rng.randf() > clampf(1.0 + clear_w * (clr * 2.0 - 1.0), 0.0, 1.0):
					continue
				if spacing > 0.0:
					var key := Vector2i(int(floor(x / spacing)), int(floor(z / spacing)))
					if occupied.has(key):
						continue
					occupied[key] = true
				var n := terrain.normal_at(x, z)
				if 1.0 - n.y > smax:
					continue
				if accepted >= cap:
					break
				accepted += 1
				var up := Vector3.UP.lerp(n, align).normalized()
				var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, rng.randf() * TAU)
				if tilt > 0.0:
					b = b * Basis(Vector3.RIGHT, rng.randf_range(-tilt, tilt)) * Basis(Vector3.FORWARD, rng.randf_range(-tilt, tilt))
				var s := rng.randf_range(sc[0], sc[1])
				var xz := rng.randf_range(xz_r[0], xz_r[1])
				b = b.scaled(Vector3(s * xz, s * rng.randf_range(0.9, 1.1), s * xz))
				var y := terrain.height_at(x, z) + y_off * s
				buckets[rng.randi() % variants.size()].append(Transform3D(b, Vector3(x, y, z)))
			for v in variants.size():
				if buckets[v].is_empty():
					continue
				total += buckets[v].size()
				_emit(spec, v, variants[v], buckets[v], false, cx, cz)
				if far_variants.size() > v and far_variants[v] != null:
					_emit(spec, v, far_variants[v], buckets[v], true, cx, cz)
	stats[spec.name] = total


func _emit(spec: Dictionary, v: int, parts: Array, xfs: Array, is_far: bool, cx: int, cz: int) -> void:
	for pi in parts.size():
		var part: Dictionary = parts[pi]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part.mesh
		mm.instance_count = xfs.size()
		var buf := PackedFloat32Array()
		buf.resize(xfs.size() * 12)
		var o := 0
		for t in xfs:
			var tt: Transform3D = t * part.xf
			var bb := tt.basis
			buf[o] = bb.x.x; buf[o + 1] = bb.y.x; buf[o + 2] = bb.z.x; buf[o + 3] = tt.origin.x
			buf[o + 4] = bb.x.y; buf[o + 5] = bb.y.y; buf[o + 6] = bb.z.y; buf[o + 7] = tt.origin.y
			buf[o + 8] = bb.x.z; buf[o + 9] = bb.y.z; buf[o + 10] = bb.z.z; buf[o + 11] = tt.origin.z
			o += 12
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%d_%d_v%d%s%d" % [spec.name, cx, cz, v, "f" if is_far else "n", pi]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if (spec.get("shadow", false) and not is_far) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vend: float = spec.get("vis_end", 0.0)
		var fbegin: float = spec.get("far_begin", 0.0)
		if is_far:
			mi.visibility_range_begin = fbegin
			mi.visibility_range_begin_margin = 10.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		else:
			if fbegin > 0.0:
				vend = fbegin
			if vend > 0.0:
				mi.visibility_range_end = vend
				mi.visibility_range_end_margin = 10.0 if fbegin > 0.0 else clampf(vend * 0.2, 4.0, 12.0)
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mi)
