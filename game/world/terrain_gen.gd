class_name TerrainGen
extends RefCounted
## Deterministic heightfield + trail carving + control map + mesh + collision.
## Grid: 1 m (257 x 257 verts over 256 m, centred on origin). Control map: 0.5 m cells.

const SIZE := 256.0
const N := 257            # vertices per side
const M := 512            # control map resolution
const EDGE_H := 16.0      # height at the map border (the horizon ring starts at this level)
const TRAIL_R := 16.0     # stamp radius of the trail distance field (m)

var seed_value := 1337
var curve: Curve3D                      # trail, y = 0
var trail_pts := PackedVector3Array()   # baked points with final terrain y
var heights := PackedFloat32Array()     # N*N
var dist := PackedFloat32Array()        # M*M distance to trail (m, capped at 99)
var nearest := PackedInt32Array()       # M*M index of nearest trail point
var clearing := PackedFloat32Array()    # M*M 0..1 sunny clearing
var control_img: Image
var _hill := FastNoiseLite.new()
var _clear := FastNoiseLite.new()
var _macro := FastNoiseLite.new()
var _detail := FastNoiseLite.new()


func _init(s: int = 1337) -> void:
	seed_value = s
	_hill.seed = s
	_hill.frequency = 0.0055
	_hill.fractal_octaves = 4
	_hill.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_clear.seed = s + 11
	_clear.frequency = 0.011
	_clear.fractal_octaves = 2
	_macro.seed = s + 23
	_macro.frequency = 0.02
	_macro.fractal_octaves = 3
	_detail.seed = s + 37
	_detail.frequency = 0.35
	_detail.fractal_octaves = 3


func _cell(v: float) -> int:
	return clampi(int((v + SIZE * 0.5) * (M / SIZE)), 0, M - 1)


func dist_at(x: float, z: float) -> float:
	return dist[_cell(z) * M + _cell(x)]


func clearing_at(x: float, z: float) -> float:
	return clearing[_cell(z) * M + _cell(x)]


## Height before trail carving.
func _base_h(x: float, z: float, d: float) -> float:
	var h := _hill.get_noise_2d(x, z) * 11.0 + 6.0
	h += 5.0 * (1.0 - clampf((z + 128.0) / 256.0, 0.0, 1.0))  # gentle rise toward the sun side
	h -= 3.0 * (1.0 - smoothstep(0.0, 34.0, d))                 # shallow valley around the trail
	var e := maxf(absf(x), absf(z))
	return lerpf(h, EDGE_H, smoothstep(92.0, 128.0, e))


func height_at(x: float, z: float) -> float:
	var fx := clampf((x + SIZE * 0.5), 0.0, SIZE - 0.001)
	var fz := clampf((z + SIZE * 0.5), 0.0, SIZE - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := heights[iz * N + ix]
	var h10 := heights[iz * N + ix + 1]
	var h01 := heights[(iz + 1) * N + ix]
	var h11 := heights[(iz + 1) * N + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := 0.75
	return Vector3(height_at(x - e, z) - height_at(x + e, z), 2.0 * e, height_at(x, z - e) - height_at(x, z + e)).normalized()


func build() -> void:
	curve = Trail.make_curve()
	var pts := curve.get_baked_points()
	# 1. trail distance field
	dist.resize(M * M)
	dist.fill(99.0)
	nearest.resize(M * M)
	nearest.fill(0)
	var cs := SIZE / M
	var rc := int(TRAIL_R / cs)
	for i in pts.size():
		var p := pts[i]
		var cx := _cell(p.x)
		var cz := _cell(p.z)
		for gz in range(maxi(cz - rc, 0), mini(cz + rc + 1, M)):
			for gx in range(maxi(cx - rc, 0), mini(cx + rc + 1, M)):
				var wx := (gx + 0.5) * cs - SIZE * 0.5
				var wz := (gz + 0.5) * cs - SIZE * 0.5
				var d := Vector2(wx - p.x, wz - p.z).length()
				var k := gz * M + gx
				if d < dist[k]:
					dist[k] = d
					nearest[k] = i
	# 2. trail height profile: base height at each trail point, then smoothed (gentle grades)
	var th := PackedFloat32Array()
	th.resize(pts.size())
	for i in pts.size():
		th[i] = _base_h(pts[i].x, pts[i].z, 0.0)
	for pass_i in 4:
		var tmp := th.duplicate()
		for i in pts.size():
			var s := 0.0
			var c := 0
			for j in range(maxi(i - 12, 0), mini(i + 13, pts.size())):
				s += th[j]
				c += 1
			tmp[i] = s / c
		th = tmp
	trail_pts = pts.duplicate()
	for i in pts.size():
		trail_pts[i].y = th[i]
	# 3. heightfield
	heights.resize(N * N)
	for iz in N:
		for ix in N:
			var x := ix - SIZE * 0.5
			var z := iz - SIZE * 0.5
			var k := _cell(z) * M + _cell(x)
			var d := dist[k]
			var h := _base_h(x, z, d)
			var w := 1.0 - smoothstep(2.5, 11.0, d)
			if w > 0.0:
				h = lerpf(h, th[nearest[k]], w)
			heights[iz * N + ix] = h
	# 4. control map
	clearing.resize(M * M)
	control_img = Image.create(M, M, false, Image.FORMAT_RGBA8)
	for gz in M:
		for gx in M:
			var wx := (gx + 0.5) * cs - SIZE * 0.5
			var wz := (gz + 0.5) * cs - SIZE * 0.5
			var k := gz * M + gx
			var d := dist[k]
			var c := _clear.get_noise_2d(wx, wz) * 1.3 + 0.35
			c += (1.0 - smoothstep(4.0, 30.0, d)) * 0.35  # sunnier along the trail
			c = clampf(c, 0.0, 1.0)
			clearing[k] = c
			var mc := _macro.get_noise_2d(wx, wz) * 0.5 + 0.5
			var dc := _detail.get_noise_2d(wx, wz) * 0.5 + 0.5
			control_img.set_pixel(gx, gz, Color(clampf(d / 16.0, 0.0, 1.0), c, mc, dc))


func make_terrain_node() -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(N * N)
	norms.resize(N * N)
	uvs.resize(N * N)
	for iz in N:
		for ix in N:
			var x := ix - SIZE * 0.5
			var z := iz - SIZE * 0.5
			var i := iz * N + ix
			verts[i] = Vector3(x, heights[i], z)
			var hl := heights[iz * N + maxi(ix - 1, 0)]
			var hr := heights[iz * N + mini(ix + 1, N - 1)]
			var hd := heights[maxi(iz - 1, 0) * N + ix]
			var hu := heights[mini(iz + 1, N - 1) * N + ix]
			norms[i] = Vector3(hl - hr, 2.0, hd - hu).normalized()
			uvs[i] = Vector2(x, z)
	var idx := PackedInt32Array()
	idx.resize((N - 1) * (N - 1) * 6)
	var q := 0
	for iz in N - 1:
		for ix in N - 1:
			var a := iz * N + ix
			idx[q] = a
			idx[q + 1] = a + 1
			idx[q + 2] = a + N
			idx[q + 3] = a + 1
			idx[q + 4] = a + N + 1
			idx[q + 5] = a + N
			q += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	root.add_child(mi)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var cs := CollisionShape3D.new()
	var hs := HeightMapShape3D.new()
	hs.map_width = N
	hs.map_depth = N
	hs.map_data = heights
	cs.shape = hs
	body.add_child(cs)
	root.add_child(body)
	return root
