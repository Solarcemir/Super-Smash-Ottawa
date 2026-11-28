class_name Horizon
extends RefCounted
## Cheap far ring of hills/mountains outside the playable square. No collision.
## Concentric square rings (so the inner edge matches the terrain border) with
## ridged-noise height growing with distance; fog turns them into hazy layers.


static func build(seed_value: int) -> MeshInstance3D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value + 99
	noise.frequency = 0.0011
	noise.fractal_octaves = 3
	noise.fractal_gain = 0.35
	var radii := [128.0, 150.0, 190.0, 260.0, 380.0, 560.0, 850.0, 1300.0, 2000.0]
	var per_side := 96
	var rings: Array = []
	for k in radii.size():
		var s: float = radii[k]
		var ring := PackedVector3Array()
		for side in 4:
			for j in per_side:
				var t := float(j) / per_side * 2.0 - 1.0
				var p := Vector2.ZERO
				match side:
					0: p = Vector2(t, -1.0)
					1: p = Vector2(1.0, t)
					2: p = Vector2(-t, 1.0)
					3: p = Vector2(-1.0, -t)
				var x := p.x * s
				var z := p.y * s
				var h := TerrainGen.EDGE_H
				if k > 0:
					var fade := smoothstep(140.0, 700.0, s)
					var r := noise.get_noise_2d(x, z) * 0.5 + 0.5  # smooth rolling ridges
					h += (pow(r, 1.6) * 170.0 + noise.get_noise_2d(x + 500.0, z) * 15.0) * fade
					h += (s - 128.0) * 0.03
				ring.append(Vector3(x, h, z))
		rings.append(ring)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for k in rings.size():
		for v in rings[k]:
			verts.append(v)
			var hh := clampf((v.y - 16.0) / 160.0, 0.0, 1.0)
			cols.append(Color(0.06, 0.08, 0.06).lerp(Color(0.12, 0.12, 0.13), hh))
	var ring_n := per_side * 4
	for k in rings.size() - 1:
		for i in ring_n:
			var i2 := (i + 1) % ring_n
			var a := k * ring_n + i
			var b := k * ring_n + i2
			var c := (k + 1) * ring_n + i
			var d := (k + 1) * ring_n + i2
			idx.append_array([a, c, b, b, c, d])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Horizon"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2100, -50, -2100), Vector3(4200, 400, 4200))
	return mi
