class_name FallbackMeshes
extends RefCounted
## Procedural stand-ins used until real tree assets exist (and as a safety net).


static func _mat(vertex_col := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = vertex_col
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _cone(st: SurfaceTool, base_y: float, h: float, r: float, sides: int, col_a: Color, col_b: Color) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0) * r, base_y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, base_y, sin(a1) * r)
		var tip := Vector3(0, base_y + h, 0)
		st.set_color(col_a); st.add_vertex(p0)
		st.set_color(col_b); st.add_vertex(tip)
		st.set_color(col_a); st.add_vertex(p1)


static func _trunk(st: SurfaceTool, h: float, r0: float, r1: float, col: Color) -> void:
	var sides := 6
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var b0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var b1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var t0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for p in [b0, t0, b1, b1, t0, t1]:
			st.set_color(col)
			st.add_vertex(p)


## Conifer. near = trunk + 5 foliage tiers; far = trunk + 2 cones.
static func conifer(height: float, near: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk_col := Color(0.16, 0.11, 0.07)
	var dark := Color(0.05, 0.10, 0.05)
	var light := Color(0.12, 0.20, 0.08)
	_trunk(st, height * 0.75, height * 0.022, height * 0.008, trunk_col)
	if near:
		var tiers := 6
		for i in tiers:
			var f := float(i) / tiers
			var by := height * (0.18 + f * 0.62)
			var r := height * 0.12 * (1.0 - f * 0.8)
			_cone(st, by, height * 0.22, r, 8, dark, light)
	else:
		_cone(st, height * 0.15, height * 0.5, height * 0.11, 6, dark, light)
		_cone(st, height * 0.5, height * 0.5, height * 0.11, 6, dark, light)
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, _mat())
	return m


## Clump of grass blades (tapered triangles), vertex colour dark at base, light at tip.
static func grass_clump(blades: int, h: float, seed_v: int) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in blades:
		var a := rng.randf() * TAU
		var r := rng.randf() * 0.18
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var lean := Vector3(rng.randf_range(-0.25, 0.25), 1, rng.randf_range(-0.25, 0.25))
		var hh := h * rng.randf_range(0.6, 1.0)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.025
		st.set_color(Color(0.5, 0.45, 0.3)); st.add_vertex(base - side)
		st.set_color(Color(1.0, 1.0, 0.9)); st.add_vertex(base + lean * hh + Vector3(0, 0, 0))
		st.set_color(Color(0.5, 0.45, 0.3)); st.add_vertex(base + side)
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, _mat())
	return m


## Dense blade clump: curved 3-segment strips. UV.y = height 0..1 for the grass shader.
static func blade_clump(blades: int, h: float, seed_v: int) -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 3
	for i in blades:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.28
		var base := Vector3(cos(a) * r, 0, sin(a) * r)
		var dir := Vector3(cos(rng.randf() * TAU), 0, sin(rng.randf() * TAU))
		var lean := rng.randf_range(0.1, 0.55)
		var hh := h * rng.randf_range(0.55, 1.0)
		var w := rng.randf_range(0.018, 0.03)
		var side := Vector3(-dir.z, 0, dir.x) * w
		var pts: Array = []
		for k in segs + 1:
			var f := float(k) / segs
			pts.append(base + dir * lean * hh * f * f + Vector3(0, hh * f, 0))
		for k in segs:
			var f0 := float(k) / segs
			var f1 := float(k + 1) / segs
			var w0 := 1.0 - f0 * 0.9
			var w1 := 1.0 - f1 * 0.9
			var l0: Vector3 = pts[k] - side * w0
			var r0: Vector3 = pts[k] + side * w0
			var l1: Vector3 = pts[k + 1] - side * w1
			var r1: Vector3 = pts[k + 1] + side * w1
			for t in [[l0, f0], [r0, f0], [l1, f1], [r0, f0], [r1, f1], [l1, f1]]:
				st.set_uv(Vector2(0.5, t[1]))
				st.add_vertex(t[0])
	st.generate_normals()
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/grass.gdshader")
	m.surface_set_material(0, mat)
	return m
