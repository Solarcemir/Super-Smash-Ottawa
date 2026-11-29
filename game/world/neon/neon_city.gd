class_name NeonCity
extends RefCounted
## Cyberpunk layer for the Ottawa city level (v2): neon tubes along roof edges, vertical neon strips on tower
## corners and animated holographic billboards on tall buildings. Everything is derived from city.json (level.d)
## with fixed hashes, so every peer builds the same city. One merged ArrayMesh per 160 m cell for the tubes
## (a handful of draw calls), one MultiMesh for the billboards. Unshaded emissive, no shadows, no lights:
## bloom + SSR make them read as light. Intensity follows the global `night` uniform (invisible by day).
## Density drops on the "low" quality preset (Quality.current).

const CENTER := Vector2(-120.0, -120.0)
const RADIUS := 700.0
const CELL := 160.0
const NEON: Array[Color] = [Color(0.0, 0.95, 1.0), Color(1.0, 0.1, 0.75), Color(0.6, 0.25, 1.0), Color(1.0, 0.55, 0.1),
	Color(0.1, 1.0, 0.55), Color(1.0, 0.15, 0.3)]
const TUBE := 0.4           ## tube thickness (m): reads from across the city

static var _tube_mat: ShaderMaterial
static var _holo_mat: ShaderMaterial


static func attach(level: Node3D) -> void:
	if level.get_node_or_null("Neon") != null:
		return
	var d := level.get("d") as CityData
	if d == null or d.buildings.is_empty():
		return
	var t0 := Time.get_ticks_msec()
	var low := Quality.current == "low"
	var root := Node3D.new()
	root.name = "Neon"
	level.add_child(root)
	var cells: Dictionary = {}   # Vector2i -> _Buf
	var holo_xf: Array[Transform3D] = []
	var holo_cd: PackedColorArray = PackedColorArray()
	var nb := 0
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		var ring: PackedVector2Array = d.b_rings[bi]
		var rc := d.b_rect[bi].get_center()
		var h := float(b["h"])
		if rc.distance_to(CENTER) > RADIUS or ring.size() < 3 or h < 9.0:
			continue
		var hsh := _hash(bi * 7 + 3)
		var keep := 0.85 if h > 25.0 else 0.5
		if low:
			keep *= 0.5
		if hsh > keep:
			continue
		var tg: Dictionary = b.get("tg", {})
		var top := d.b_top[bi]
		var rs := String(tg.get("rs", "flat"))
		if rs != "flat" and rs != "":
			top -= float(tg.get("rh", 0.0))
		var base := d.b_base[bi]
		var key := Vector2i(floori(rc.x / CELL), floori(rc.y / CELL))
		if not cells.has(key):
			cells[key] = _Buf.new()
		var buf: _Buf = cells[key]
		var c1 := NEON[int(_hash(bi) * NEON.size()) % NEON.size()]
		var c2 := NEON[int(_hash(bi + 911) * NEON.size()) % NEON.size()]
		var sgn := 1.0 if _area(ring) > 0.0 else -1.0
		var bands := 1 + int(_hash(bi + 5) * 2.2) if h > 30.0 else 1
		# Roof outline (+ one or two lower bands on towers), pushed 8 cm out of the wall.
		for band in bands:
			var y := top - 0.25 - float(band) * maxf(6.0, h * 0.28)
			if y < base + 4.0:
				break
			var col := c1 if band == 0 else c2
			for k in ring.size():
				var p := ring[k]
				var q := ring[(k + 1) % ring.size()]
				var e := q - p
				if e.length() < 3.0:
					continue
				var out := Vector2(e.y, -e.x).normalized() * sgn * 0.08
				buf.box_between(Vector3(p.x + out.x, y, p.y + out.y), Vector3(q.x + out.x, y, q.y + out.y), TUBE, col)
		# Vertical corner strips on towers.
		if h > 28.0 and not low:
			var step := maxi(1, ring.size() / 4)
			for k in range(0, ring.size(), step):
				var p := ring[k]
				buf.box_between(Vector3(p.x, base + 3.0, p.y), Vector3(p.x, top - 0.3, p.y), TUBE * 1.2, c2)
		# Holographic billboard on the longest wall of tall buildings.
		if h > 20.0 and _hash(bi + 77) < (0.4 if low else 0.85):
			var best := -1
			var bl := 0.0
			for k in ring.size():
				var l := ring[k].distance_to(ring[(k + 1) % ring.size()])
				if l > bl:
					bl = l
					best = k
			if bl >= 8.0:
				var p := ring[best]
				var q := ring[(best + 1) % ring.size()]
				var mid := (p + q) * 0.5
				var e := (q - p).normalized()
				var nrm := Vector2(e.y, -e.x) * sgn
				var w := minf(bl * 0.6, 16.0)
				var hh := w * (0.55 + 0.35 * _hash(bi + 13))
				var y := clampf(base + h * 0.62, base + hh * 0.5 + 6.0, top - hh * 0.5 - 1.0)
				var bx := Basis(Vector3(e.x, 0, e.y) * w, Vector3.UP * hh, Vector3(nrm.x, 0, nrm.y))
				holo_xf.append(Transform3D(bx, Vector3(mid.x + nrm.x * 0.35, y, mid.y + nrm.y * 0.35)))
				holo_cd.append(Color(_hash(bi + 1), float(int(_hash(bi + 2) * NEON.size())), float(int(_hash(bi + 3) * NEON.size())), 0.0))
		nb += 1
	for key: Vector2i in cells:
		var buf: _Buf = cells[key]
		var mi := MeshInstance3D.new()
		mi.name = "Tubes_%d_%d" % [key.x, key.y]
		mi.mesh = buf.mesh()
		mi.material_override = _tube_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 900.0
		root.add_child(mi)
	if not holo_xf.is_empty():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		mm.mesh = qm
		mm.instance_count = holo_xf.size()
		for k in holo_xf.size():
			mm.set_instance_transform(k, holo_xf[k])
			mm.set_instance_custom_data(k, holo_cd[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Holograms"
		mmi.multimesh = mm
		mmi.material_override = _holo_material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = 1100.0
		root.add_child(mmi)
	print("[neon] %d buildings, %d cells, %d holograms in %d ms" % [nb, cells.size(), holo_xf.size(), Time.get_ticks_msec() - t0])


static func _tube_material() -> ShaderMaterial:
	if _tube_mat == null:
		_tube_mat = ShaderMaterial.new()
		_tube_mat.shader = load("res://world/neon/neon_tube.gdshader") as Shader
	return _tube_mat


static func _holo_material() -> ShaderMaterial:
	if _holo_mat == null:
		_holo_mat = ShaderMaterial.new()
		_holo_mat.shader = load("res://world/neon/hologram.gdshader") as Shader
		var pal := PackedVector3Array()
		for c in NEON:
			pal.append(Vector3(c.r, c.g, c.b))
		_holo_mat.set_shader_parameter("palette", pal)
	return _holo_mat


static func _hash(a: int) -> float:
	return float(((a * 73856093) ^ (a * 19349663 + 83492791)) & 0xFFFF) / 65535.0


static func _area(ring: PackedVector2Array) -> float:
	var area := 0.0
	for k in ring.size():
		var p := ring[k]
		var q := ring[(k + 1) % ring.size()]
		area += p.x * q.y - q.x * p.y
	return area


class _Buf:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var i := PackedInt32Array()

	## Square-section box from a to b (emissive tube). 8 vertices, 12 triangles; no normals needed (unshaded).
	func box_between(a: Vector3, b: Vector3, t: float, col: Color) -> void:
		var d := b - a
		if d.length() < 0.01:
			return
		var f := d.normalized()
		var up := Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT
		var s := f.cross(up).normalized() * t * 0.5
		var u := s.cross(f).normalized() * t * 0.5
		var o := v.size()
		for p: Vector3 in [a, b]:
			v.append(p - s - u)
			v.append(p + s - u)
			v.append(p + s + u)
			v.append(p - s + u)
			for _k in 4:
				c.append(col)
		for q: Array in [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]:
			i.append_array([o + q[0], o + q[1], o + q[2], o + q[0], o + q[2], o + q[3]])

	func mesh() -> ArrayMesh:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = i
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return am
