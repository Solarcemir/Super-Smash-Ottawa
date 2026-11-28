extends Node3D
## Golden-hour forest level. Everything except lights/camera is generated at load
## (deterministic seed): terrain, trail, horizon, scatter, contract nodes.

const SEED := 1337
const SUN_ELEVATION_DEG := 13.0
const SUN_AZIMUTH_DEG := 8.0     # 0 = straight along -Z (the trail's direction), + toward +X
const SKY_ID := "kloofendal_48d_partly_cloudy_puresky"

var terrain: TerrainGen
var sun_dir := Vector3.UP         # unit vector pointing from the world TOWARD the sun


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var cat := Species.load_catalog()
	terrain = TerrainGen.new(SEED)
	terrain.build()
	var tn := terrain.make_terrain_node()
	add_child(tn)
	_apply_terrain_material(tn.get_node("TerrainMesh") as MeshInstance3D, cat)
	add_child(Horizon.build(SEED))
	_make_contract_nodes()
	_setup_sun_and_sky(cat)
	var t1 := Time.get_ticks_msec()
	var scatter_root := Node3D.new()
	scatter_root.name = "Scatter"
	add_child(scatter_root)
	var sc := Scatter.new(terrain, scatter_root)
	sc.run(Species.build(cat))
	print("[world] terrain %d ms, scatter %d ms, instances: %s" % [t1 - t0, Time.get_ticks_msec() - t1, sc.stats])


func _apply_terrain_material(mi: MeshInstance3D, cat: Array) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/terrain.gdshader")
	mat.set_shader_parameter("control", ImageTexture.create_from_image(terrain.control_img))
	mat.set_shader_parameter("map_size", TerrainGen.SIZE)
	var roles := ["ground_forest", "ground_trail", "ground_grass", "ground_rock"]
	var ok := true
	for i in 4:
		var list := Species.by_role(cat, roles[i])
		if list.is_empty() or not list[0].has("maps"):
			ok = false
			break
		var maps: Dictionary = list[0].maps
		mat.set_shader_parameter("alb%d" % i, load(_tex(maps.albedo)))
		mat.set_shader_parameter("nrm%d" % i, load(_tex(maps.normal)))
		mat.set_shader_parameter("orm%d" % i, load(_tex(maps.orm)))
	mat.set_shader_parameter("use_tex", ok)
	mi.material_override = mat


## Catalog paths may carry a ".import" suffix; load the source path.
func _tex(p: String) -> String:
	return p.trim_suffix(".import")


func _make_contract_nodes() -> void:
	var pts := terrain.trail_pts
	# BenchPath: smooth Catmull-Rom through points every ~5 m, 1.5-4 m above the ground.
	var step := 7
	var samples: Array[Vector3] = []
	var i := 0
	while i < pts.size():
		var p := pts[i]
		samples.append(Vector3(p.x, p.y + 2.7 + 1.0 * sin(i * 0.05), p.z))
		i += step
	var curve := Curve3D.new()
	for k in samples.size():
		var prev := samples[maxi(k - 1, 0)]
		var next := samples[mini(k + 1, samples.size() - 1)]
		var tan := (next - prev) / 6.0
		curve.add_point(samples[k], -tan, tan)
	curve.bake_interval = 1.0
	var path := Path3D.new()
	path.name = "BenchPath"
	path.curve = curve
	path.add_to_group("bench_path")
	add_child(path)
	# SpawnPoint: on the trail, 2 m up, looking along it (toward the sun), pitched up slightly.
	var si := mini(24, pts.size() - 40)
	var sp := pts[si]
	var ahead := pts[si + 30]
	var fwd := Vector3(ahead.x - sp.x, 0.0, ahead.z - sp.z).normalized()
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	add_child(spawn)
	spawn.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.RIGHT, deg_to_rad(5.0)), sp + Vector3(0, 2.0, 0))
	var ant := Marker3D.new()
	ant.name = "Antenna"
	add_child(ant)
	ant.global_position = sp + Vector3(0, 5.0, 0)
	print("[world] trail %.0f m, bench path %.0f m" % [terrain.curve.get_baked_length(), curve.get_baked_length()])


## Sun light and sky. If a catalog HDRI exists it is used as the sky and rotated so its
## brightest pixel sits exactly where the DirectionalLight is.
func _setup_sun_and_sky(cat: Array) -> void:
	var el := deg_to_rad(SUN_ELEVATION_DEG)
	var az := deg_to_rad(SUN_AZIMUTH_DEG)
	sun_dir = Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)).normalized()
	var sun := $Sun as DirectionalLight3D
	sun.global_transform = Transform3D(Basis.looking_at(-sun_dir, Vector3.UP), Vector3.ZERO)
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	var a := Species.find_id(cat, SKY_ID)
	if a.is_empty() or not a.has("path"):
		var pm := env.sky.sky_material as PhysicalSkyMaterial
		if pm:
			pass  # physical sky follows the DirectionalLight automatically
		return
	var tex := load(_tex(a.path)) as Texture2D
	if tex == null:
		return
	var sun_in_hdri := _brightest_dir(a.path)
	var pano := PanoramaSkyMaterial.new()
	pano.panorama = tex
	pano.energy_multiplier = 1.0
	env.sky.sky_material = pano
	var q := Quaternion(sun_dir, sun_in_hdri).normalized() if false else Quaternion(sun_in_hdri, sun_dir).normalized()
	env.sky_rotation = Basis(q).get_euler()
	print("[world] sky %s, hdri sun dir %s" % [SKY_ID, sun_in_hdri])


## Direction (in the panorama's own frame) of the brightest pixel.
func _brightest_dir(res_path: String) -> Vector3:
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	if img == null:
		return sun_dir
	img.resize(512, 256, Image.INTERPOLATE_BILINEAR)
	var best := -1.0
	var bx := 0
	var by := 0
	for y in 128:  # upper hemisphere only
		for x in 512:
			var c := img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			if l > best:
				best = l
				bx = x
				by = y
	var u := (bx + 0.5) / 512.0
	var v := (by + 0.5) / 256.0
	var theta := (u - 0.5) * TAU
	var phi := v * PI
	return Vector3(sin(phi) * sin(theta), cos(phi), -sin(phi) * cos(theta)).normalized()
