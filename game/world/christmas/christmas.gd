class_name Christmas
extends RefCounted
## Christmas dressing for the Ottawa city level (T2.4). Christmas.attach(level) is called once at the end of the city build.
## Everything is derived from city.json data (level.d): coloured string lights on roof edges in the central area, wreaths and
## bulbs on lamp posts, a big decorated tree with a star in front of Centre Block (OSM name), garlands, bows, stars and trees
## around the Rideau Centre (OSM name), snow caps on conifers, shovelled sidewalks. MultiMesh + emissive, no shadows.
## Only the big tree trunk collides (layer 1).

const CENTER := Vector2(-120.0, -120.0)   # middle of the decorated area (between Parliament Hill and the Rideau Centre)
const RADIUS := 560.0
const PALETTE: Array[Color] = [Color(1.0, 0.12, 0.1), Color(0.15, 1.0, 0.3), Color(0.25, 0.5, 1.0), Color(1.0, 0.8, 0.2), Color(1.0, 0.3, 0.8), Color(1.0, 0.95, 0.85)]
const GREEN := Color(0.04, 0.26, 0.09, 0.0)
const RED := Color(0.75, 0.04, 0.05, 0.0)
const GOLD := Color(1.0, 0.78, 0.25, 1.0)

static var _deco: ShaderMaterial


## Merged vertex-coloured mesh (colour.a > 0.5 = emissive part).
class Mb:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	func prim(m: PrimitiveMesh, xf: Transform3D, col: Color) -> void:
		var a := m.get_mesh_arrays()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var o := v.size()
		var nb := xf.basis.inverse().transposed()
		for k in pv.size():
			v.append(xf * pv[k])
			n.append((nb * pn[k]).normalized())
			c.append(col)
		for k in pi:
			i.append(o + k)

	func tri(a: Vector3, b: Vector3, d: Vector3, col: Color) -> void:
		var nn := (b - a).cross(d - a).normalized()
		for p: Vector3 in [a, b, d]:
			i.append(v.size())
			v.append(p)
			n.append(nn)
			c.append(col)

	func mesh() -> ArrayMesh:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am


static func attach(level: Node3D) -> void:
	if level.get_node_or_null("Christmas") != null:
		return
	var d := level.get("d") as CityData
	if d == null or d.buildings.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var root := Node3D.new()
	root.name = "Christmas"
	level.add_child(root)
	var bulb := SphereMesh.new()
	bulb.radius = 0.11
	bulb.height = 0.22
	bulb.radial_segments = 6
	bulb.rings = 3
	_roof_lights(root, d, bulb)
	_lamp_decor(level)
	_big_tree(root, d)
	_rideau(root, d, bulb)
	_cold_surfaces(level)
	Forestry.attach(level)  # forest-map firs, pines and golden grass in the parks
	print("[christmas] attached in %d ms" % (Time.get_ticks_msec() - t0))


static func _mat() -> ShaderMaterial:
	if _deco == null:
		_deco = ShaderMaterial.new()
		_deco.shader = load("res://world/christmas/deco.gdshader") as Shader
	return _deco


static func _mmi(parent: Node, nm: String, mesh: Mesh, xf: Array[Transform3D], cols: PackedColorArray, vis_end: float) -> MultiMeshInstance3D:
	if xf.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
		if mm.use_colors:
			mm.set_instance_color(k, cols[k])
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	mi.material_override = _mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	mi.visibility_range_end_margin = 15.0
	mi.extra_cull_margin = 20.0
	parent.add_child(mi)
	return mi


static func _hash(a: int) -> float:
	return float(((a * 73856093) ^ (a * 19349663 + 83492791)) & 0xFFFF) / 65535.0


static func _is_rideau(b: Dictionary) -> bool:
	return _is_named(b, "Rideau Centre") or _is_named(b, "Rogers Centre")   # Rogers Centre = convention centre next door


static func _is_named(b: Dictionary, prefix: String) -> bool:
	var tg: Dictionary = b.get("tg", {})
	return String(tg.get("nm", "")).begins_with(prefix)


# ------------------------------------------------------------------ roof-edge string lights
static func _roof_lights(root: Node3D, d: CityData, bulb: Mesh) -> void:
	var cells: Dictionary = {}   # Vector2i -> [Array[Transform3D], PackedColorArray]
	var total := 0
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		var ring: PackedVector2Array = d.b_rings[bi]
		var rc := d.b_rect[bi].get_center()
		var rideau := _is_rideau(b)
		if rc.distance_to(CENTER) > RADIUS or ring.size() < 3 or float(b["h"]) < 6.0:
			continue
		if not rideau and _hash(bi) > 0.72:
			continue
		var tg: Dictionary = b.get("tg", {})
		var rs := String(tg.get("rs", "flat"))
		var y := d.b_top[bi]
		if rs != "flat" and rs != "":
			if tg.has("rh"):
				y -= float(tg["rh"])
			else:
				continue
		var area := 0.0
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			area += p.x * q.y - q.x * p.y
		var sgn := 1.0 if area > 0.0 else -1.0
		var key := Vector2i(floori(rc.x / 150.0), floori(rc.y / 150.0))
		if not cells.has(key):
			cells[key] = [([] as Array[Transform3D]), PackedColorArray()]
		var xf: Array[Transform3D] = cells[key][0]
		var cols: PackedColorArray = cells[key][1]
		var cnt := bi
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			var e := q - p
			var len := e.length()
			if len < 4.0:
				continue
			var dir := e / len
			var inward := Vector2(-dir.y, dir.x) * sgn * 0.3
			var nstep := int(len / 1.3)
			for s in nstep:
				var t := (float(s) + 0.5) * len / float(nstep)
				var pp := p + dir * t + inward
				xf.append(Transform3D(Basis.IDENTITY, Vector3(pp.x, y + 0.3, pp.y)))
				cols.append(PALETTE[cnt % PALETTE.size()])
				cnt += 1
		total += 1
	var nb := 0
	for key: Vector2i in cells:
		var xf: Array[Transform3D] = cells[key][0]
		nb += xf.size()
		_mmi(root, "RoofLights_%d_%d" % [key.x, key.y], bulb, xf, cells[key][1], 420.0)
	print("[christmas] roof lights: %d buildings, %d bulbs" % [total, nb])


# ------------------------------------------------------------------ lamp posts
static func _lamp_decor(level: Node3D) -> void:
	var mb := Mb.new()
	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.2
	ring_m.outer_radius = 0.44
	ring_m.rings = 12
	ring_m.ring_segments = 5
	mb.prim(ring_m, Transform3D(Basis.from_euler(Vector3(PI / 2.0, 0, 0)), Vector3(0, 4.4, 0)), GREEN)
	mb.prim(ring_m, Transform3D(Basis.from_euler(Vector3(PI / 2.0, PI / 2.0, 0)), Vector3(0, 4.4, 0)), GREEN)
	var bow := BoxMesh.new()
	bow.size = Vector3(0.28, 0.2, 0.12)
	mb.prim(bow, Transform3D(Basis.IDENTITY, Vector3(0.0, 4.0, 0.2)), RED)
	mb.prim(bow, Transform3D(Basis.IDENTITY, Vector3(0.2, 4.0, 0.0)), RED)
	var sph := SphereMesh.new()
	sph.radius = 0.07
	sph.height = 0.14
	sph.radial_segments = 6
	sph.rings = 3
	for k in 10:   # coloured bulbs around the pole top and the lamp head
		var a := float(k) / 10.0 * TAU
		mb.prim(sph, Transform3D(Basis.IDENTITY, Vector3(cos(a) * 0.3, 5.6, sin(a) * 0.3)), Color(PALETTE[k % PALETTE.size()], 1.0))
		mb.prim(sph, Transform3D(Basis.IDENTITY, Vector3(1.3 + cos(a) * 0.34, 6.78, sin(a) * 0.34)), Color(PALETTE[(k + 2) % PALETTE.size()], 1.0))
	var mesh := mb.mesh()
	var n := 0
	for m in level.find_children("Lamps", "MultiMeshInstance3D", true, false):
		var src := m as MultiMeshInstance3D
		var gt := src.global_transform
		var xf: Array[Transform3D] = []
		for k in src.multimesh.instance_count:
			var t := src.multimesh.get_instance_transform(k)
			var o := gt * t.origin
			if Vector2(o.x, o.z).distance_to(CENTER) < RADIUS + 60.0 and _hash(k + n) < 0.85:
				xf.append(t)
		if not xf.is_empty():
			var mi := _mmi(src.get_parent(), "XmasLamps", mesh, xf, PackedColorArray(), 170.0)
			mi.transform = src.transform
			n += xf.size()
	print("[christmas] decorated %d lamp posts" % n)


# ------------------------------------------------------------------ big tree + star
static func _star_mesh(r_out: float, r_in: float, depth: float, col: Color) -> Mb:
	var mb := Mb.new()
	var ring: Array[Vector3] = []
	for k in 10:
		var a := PI / 2.0 + float(k) * PI / 5.0
		var r := r_out if k % 2 == 0 else r_in
		ring.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	var f := Vector3(0, 0, depth)
	var bk := Vector3(0, 0, -depth)
	for k in 10:
		var a := ring[k]
		var b := ring[(k + 1) % 10]
		mb.tri(f, a, b, col)
		mb.tri(bk, b, a, col)
	return mb


static func _big_tree(root: Node3D, d: CityData) -> void:
	var maxz := -INF
	var px := 0.0
	var pn := 0
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		if _is_named(b, "Centre Block") and float(b["h"]) >= 25.0:
			for p in d.b_rings[bi]:
				maxz = maxf(maxz, p.y)
		elif _is_named(b, "Peace Tower") and float(b["h"]) >= 60.0:
			px += d.b_rect[bi].get_center().x
			pn += 1
	if pn == 0 or maxz == -INF:
		push_warning("[christmas] Centre Block / Peace Tower not found, no big tree")
		return
	var pos := Vector2(px / pn, maxz + 34.0)
	var gy := d.height(pos.x, pos.y)
	var tree := Node3D.new()
	tree.name = "BigTree"
	tree.position = Vector3(pos.x, gy, pos.y)
	root.add_child(tree)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var mb := Mb.new()
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.6
	trunk.bottom_radius = 0.8
	trunk.height = 4.0
	trunk.radial_segments = 10
	trunk.rings = 1
	mb.prim(trunk, Transform3D(Basis.IDENTITY, Vector3(0, 2.0, 0)), Color(0.22, 0.12, 0.06, 0.0))
	var tiers := 7
	var tier_h := 6.0
	var tier_pitch := 3.4
	var base_y := 2.4
	var radii: Array[float] = []
	for k in tiers:
		var r := 9.0 * (1.0 - float(k) / (float(tiers) + 0.6))
		radii.append(r)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = r
		cone.height = tier_h
		cone.radial_segments = 16
		cone.rings = 1
		var shade := rng.randf_range(0.8, 1.15)
		mb.prim(cone, Transform3D(Basis.IDENTITY, Vector3(0, base_y + float(k) * tier_pitch + tier_h * 0.5, 0)), Color(0.05 * shade, 0.27 * shade, 0.1 * shade, 0.0))
	var top_y := base_y + float(tiers - 1) * tier_pitch + tier_h
	# ornaments on the cone surfaces
	var ball := SphereMesh.new()
	ball.radius = 0.32
	ball.height = 0.64
	ball.radial_segments = 8
	ball.rings = 4
	var orn: Array[Color] = [Color(0.9, 0.05, 0.05, 1.0), Color(1.0, 0.75, 0.15, 1.0), Color(0.15, 0.4, 1.0, 1.0), Color(0.9, 0.9, 1.0, 1.0), Color(0.9, 0.2, 0.7, 1.0)]
	for k in 260:
		var tier := rng.randi_range(0, tiers - 1)
		var f := rng.randf_range(0.15, 0.9)          # 0 tip .. 1 bottom of the cone
		var rr := radii[tier] * f
		var a := rng.randf() * TAU
		var y := base_y + float(tier) * tier_pitch + tier_h * (1.0 - f)
		mb.prim(ball, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.3)), Vector3(cos(a) * (rr + 0.15), y + 0.1, sin(a) * (rr + 0.15))), orn[rng.randi() % orn.size()])
	# spiral of small lights
	var lamp := SphereMesh.new()
	lamp.radius = 0.12
	lamp.height = 0.24
	lamp.radial_segments = 6
	lamp.rings = 3
	var turns := 6.5
	var nl := 420
	for k in nl:
		var f := float(k) / float(nl)
		var y := 2.8 + f * (top_y - 3.4)
		var rr := 9.0 * (1.0 - (y - base_y) / (top_y - base_y + 2.0)) * 0.97 + 0.1
		var a := f * turns * TAU
		mb.prim(lamp, Transform3D(Basis.IDENTITY, Vector3(cos(a) * rr, y, sin(a) * rr)), Color(PALETTE[k % PALETTE.size()], 1.0))
	# presents around the base
	var gift := BoxMesh.new()
	gift.size = Vector3.ONE
	for k in 12:
		var a := float(k) / 12.0 * TAU + rng.randf() * 0.3
		var rr := rng.randf_range(10.0, 13.0)
		var s := rng.randf_range(0.9, 1.8)
		var col := PALETTE[rng.randi() % 4]
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * 0.8, s)), Vector3(cos(a) * rr, s * 0.4, sin(a) * rr))
		mb.prim(gift, xf, Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.0))
		var rib := Transform3D(xf.basis * Basis.from_scale(Vector3(1.04, 1.04, 0.18)), xf.origin)
		mb.prim(gift, rib, Color(1.0, 0.85, 0.3, 0.0))
	var mi := MeshInstance3D.new()
	mi.name = "Tree"
	mi.mesh = mb.mesh()
	mi.material_override = _mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.add_child(mi)
	var st := MeshInstance3D.new()
	st.name = "Star"
	st.mesh = _star_mesh(1.7, 0.75, 0.35, GOLD).mesh()
	st.material_override = _mat()
	st.position = Vector3(0, top_y + 1.0, 0)
	st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.add_child(st)
	# warm light so the snow around the tree glows (no shadows)
	for ly: float in [6.0, 17.0]:
		var ol := OmniLight3D.new()
		ol.position = Vector3(0, ly, 0)
		ol.omni_range = 34.0
		ol.light_energy = 2.2
		ol.light_color = Color(1.0, 0.78, 0.5)
		ol.omni_attenuation = 1.3
		ol.shadow_enabled = false
		ol.light_volumetric_fog_energy = 1.5
		tree.add_child(ol)
	# only the trunk collides
	var body := StaticBody3D.new()
	body.name = "Trunk"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.8
	cyl.height = 6.0
	cs.shape = cyl
	cs.position = Vector3(0, 3.0, 0)
	body.add_child(cs)
	tree.add_child(body)
	print("[christmas] big tree at (%.0f, %.0f) h=%.0f m" % [pos.x, pos.y, top_y + 2.7])


# ------------------------------------------------------------------ Rideau Centre
static func _rideau(root: Node3D, d: CityData, bulb: SphereMesh) -> void:
	var seg := Mb.new()   # 3 m swag of garland along local +X with bows and bulbs
	var tube := CylinderMesh.new()
	tube.top_radius = 0.13
	tube.bottom_radius = 0.13
	tube.height = 0.8
	tube.radial_segments = 6
	tube.rings = 1
	for k in 4:
		var x0 := -1.5 + float(k) * 0.75
		var x1 := x0 + 0.75
		var y0 := -0.4 * (1.0 - pow(x0 / 1.5, 2.0))
		var y1 := -0.4 * (1.0 - pow(x1 / 1.5, 2.0))
		var mid := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)
		var ang := atan2(y1 - y0, x1 - x0)
		var sc := Vector3(1.0, Vector2(x1 - x0, y1 - y0).length() / 0.8, 1.0)
		var bs := Basis(Vector3(0, 0, 1), ang - PI / 2.0) * Basis.from_scale(sc)
		seg.prim(tube, Transform3D(bs, mid), GREEN)
	var sph := SphereMesh.new()
	sph.radius = 0.1
	sph.height = 0.2
	sph.radial_segments = 6
	sph.rings = 3
	for k in 7:
		var x := -1.2 + float(k) * 0.4
		seg.prim(sph, Transform3D(Basis.IDENTITY, Vector3(x, -0.4 * (1.0 - pow(x / 1.5, 2.0)) - 0.16, 0.1)), Color(PALETTE[k % 5], 1.0))
	var bow := BoxMesh.new()
	bow.size = Vector3(0.45, 0.3, 0.2)
	seg.prim(bow, Transform3D(Basis.IDENTITY, Vector3(-1.5, 0.0, 0.05)), RED)
	var swag := seg.mesh()
	var star := _star_mesh(1.6, 0.7, 0.18, GOLD).mesh()
	var sw: Array[Transform3D] = []
	var stars: Array[Transform3D] = []
	var trees: Array[Vector3] = []
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		if not _is_rideau(b) or float(b["h"]) < 5.0:
			continue
		var ring: PackedVector2Array = d.b_rings[bi]
		var area := 0.0
		for k in ring.size():
			area += ring[k].x * ring[(k + 1) % ring.size()].y - ring[(k + 1) % ring.size()].x * ring[k].y
		var sgn := 1.0 if area > 0.0 else -1.0
		var gy := d.b_base[bi]
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			var e := q - p
			var len := e.length()
			if len < 6.0:
				continue
			var dir := e / len
			var outward := Vector2(dir.y, -dir.x) * sgn
			var n := int(len / 3.0)
			for s in n:
				var c := p + dir * ((float(s) + 0.5) * len / float(n)) + outward * 0.25
				sw.append(Transform3D(Basis(Vector3.UP, atan2(dir.y, -dir.x)), Vector3(c.x, gy + 4.6, c.y)))
			if len > 18.0:
				var ns := int(len / 14.0)
				for s in ns:
					var c2 := p + dir * ((float(s) + 0.5) * len / float(ns)) + outward * 0.3
					stars.append(Transform3D(Basis(Vector3.UP, atan2(outward.x, outward.y)), Vector3(c2.x, gy + 8.5, c2.y)))
			if k % 3 == 0:
				var tc := p + outward * 2.5
				trees.append(Vector3(tc.x, d.height(tc.x, tc.y), tc.y))
	# the mall itself has no footprint in the OSM data: a ring of lit trees around its landmark point
	for lm: Dictionary in d.landmarks:
		if String(lm.get("name", "")) == "Rideau Centre":
			var lp: Array = lm["p"]
			for k in 10:
				var a := float(k) / 10.0 * TAU
				var tx := float(lp[0]) + cos(a) * 15.0
				var tz := float(lp[1]) + sin(a) * 15.0
				trees.append(Vector3(tx, d.height(tx, tz), tz))
	var rr := Node3D.new()
	rr.name = "RideauCentre"
	root.add_child(rr)
	_mmi(rr, "Garlands", swag, sw, PackedColorArray(), 300.0)
	_mmi(rr, "Stars", star, stars, PackedColorArray(), 400.0)
	# small lit trees along the walls
	var tb := Mb.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.height = 3.0
	cone.radial_segments = 8
	cone.rings = 1
	for k in 3:
		cone.bottom_radius = 1.6 - 0.35 * float(k)
		tb.prim(cone, Transform3D(Basis.IDENTITY, Vector3(0, 1.8 + 1.2 * float(k), 0)), Color(0.05, 0.26, 0.1, 0.0))
	for k in 18:
		var a := float(k) * 2.4
		var y := 1.2 + float(k) * 0.17
		var r := 1.5 * (1.0 - y / 5.6)
		tb.prim(bulb, Transform3D(Basis.IDENTITY, Vector3(cos(a) * r, y, sin(a) * r)), Color(PALETTE[k % PALETTE.size()], 1.0))
	tb.prim(bulb, Transform3D(Basis.from_scale(Vector3.ONE * 2.2), Vector3(0, 5.5, 0)), GOLD)
	var txf: Array[Transform3D] = []
	for p in trees:
		txf.append(Transform3D(Basis.IDENTITY, p))
	_mmi(rr, "Trees", tb.mesh(), txf, PackedColorArray(), 300.0)
	print("[christmas] Rideau Centre: %d garlands, %d stars, %d trees" % [sw.size(), stars.size(), trees.size()])


# ------------------------------------------------------------------ snow on trees, shovelled sidewalks
static func _cold_surfaces(level: Node3D) -> void:
	var done: Dictionary = {}
	var sh := load("res://world/christmas/tree_snow.gdshader") as Shader
	var nt := 0
	for nm in ["Trees", "Saplings", "StreetTrees"]:
		for m in level.find_children(nm, "MultiMeshInstance3D", true, false):
			var mesh := (m as MultiMeshInstance3D).multimesh.mesh
			if mesh == null or done.has(mesh):
				continue
			done[mesh] = true
			for s in mesh.get_surface_count():
				var base := mesh.surface_get_material(s)
				var ov := ShaderMaterial.new()
				ov.shader = sh
				if base is StandardMaterial3D:
					var sm := base as StandardMaterial3D
					if sm.albedo_texture != null and sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
						ov.set_shader_parameter("tex", sm.albedo_texture)
						ov.set_shader_parameter("use_tex", true)
						ov.set_shader_parameter("cutoff", sm.alpha_scissor_threshold if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR else 0.3)
				if base != null:
					base.next_pass = ov
					nt += 1
	var seen: Dictionary = {}
	for nm in ["Sidewalks", "Paths"]:
		for m in level.find_children(nm, "MeshInstance3D", true, false):
			var mat := (m as MeshInstance3D).material_override as ShaderMaterial
			if mat != null and not seen.has(mat):
				seen[mat] = true
				mat.set_shader_parameter("snow_cover", 0.5 if nm == "Sidewalks" else 0.75)
	print("[christmas] snow overlay on %d tree materials, %d walk materials" % [nt, seen.size()])
