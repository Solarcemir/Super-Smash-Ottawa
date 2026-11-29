extends Node3D
## Builds a playable level from game/cities/<name>/ (see factory/city/fetch_city.py) at load time.
## Args (after "--"): --city=<name> (default ottawa), --bake (write city_baked.scn), --rebuild (ignore the baked scene).
## Contract nodes: WorldEnvironment, Sun, SpawnPoint, Antenna, BenchPath (group bench_path), DebugCamera.

const SUN_ELEVATION_DEG := 15.0
const SUN_AZIMUTH_DEG := 250.0
const SKY_ID := "belfast_sunset_puresky"
const ROOF_NAME := "tarred_gravel"

var city_name := "ottawa"
var d := CityData.new()
var geo: CityGeo
var spawn_xz := Vector2.ZERO
var _cat: Array = []
var _bake := false
var _mats: Dictionary = {}
var lamp_positions := PackedVector3Array()   # lamp head positions (LookController lights the nearest at night)
var probes: Array[ReflectionProbe] = []
var look: LookController


func _ready() -> void:
	var args := _args()
	city_name = args.get("city", "ottawa")
	_bake = args.has("bake")
	var t0 := Time.get_ticks_msec()
	_cat = _load_catalog()
	var baked := "res://cities/%s/city_baked.scn" % city_name
	if not _bake and not args.has("rebuild") and ResourceLoader.exists(baked):
		var ps := load(baked) as PackedScene
		var holder := ps.instantiate()
		for c in holder.get_children():
			holder.remove_child(c)
			add_child(c)
		holder.free()
		d.load_city(city_name)
		_finish_contract()
		look = LookController.attach(self)
		_make_probes()
		print("[city] %s loaded from baked scene in %d ms" % [city_name, Time.get_ticks_msec() - t0])
		return
	if not d.load_city(city_name):
		return
	var t1 := Time.get_ticks_msec()
	geo = CityGeo.new(d)
	geo.build_terrain()
	geo.build_roads()
	geo.build_buildings()
	geo.scatter_trees()
	geo.scatter_lamps()
	var t2 := Time.get_ticks_msec()
	_make_nodes()
	_make_contract_nodes()
	look = LookController.attach(self)
	_make_probes()
	print("[city] %s: load %d ms, geometry %d ms, nodes %d ms; %d buildings, %d roads, %d tiles" % [
		city_name, t1 - t0, t2 - t1, Time.get_ticks_msec() - t2, d.buildings.size(), d.roads.size(), geo.tiles.size()])
	if args.has("ctest"):
		_ground_test()
	if _bake:
		_do_bake()
		get_tree().quit()


func get_city_meta() -> Dictionary:
	return {"name": city_name, "center_lat": float(d.meta.get("lat", 0.0)), "center_lon": float(d.meta.get("lon", 0.0)),
		"size_m": float(d.meta.get("size_m", 0.0))}


func get_attribution() -> String:
	return "Map data © OpenStreetMap contributors (ODbL) | Terrain: AWS Terrain Tiles | Textures/HDRI: Poly Haven CC0"


func _args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


func _load_catalog() -> Array:
	var f := FileAccess.open("res://assets/catalog.json", FileAccess.READ)
	if f == null:
		return []
	var j: Dictionary = JSON.parse_string(f.get_as_text())
	return j.get("assets", [])


func _asset(id: String) -> Dictionary:
	for a in _cat:
		if a.get("id", "") == id:
			return a
	return {}


func _by_role(role: String) -> Dictionary:
	for a in _cat:
		if a.get("role", "") == role:
			return a
	return {}


func _tex(p: String) -> Texture2D:
	return load(p.trim_suffix(".import")) as Texture2D


func _maps(id: String) -> Dictionary:
	var a := _asset(id)
	return a.get("maps", {})


func _std(id: String, scale: float, tint: Color = Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	var mp := _maps(id)
	if mp.has("albedo"):
		m.albedo_texture = _tex(mp["albedo"])
	if mp.has("normal"):
		m.normal_enabled = true
		m.normal_texture = _tex(mp["normal"])
	if mp.has("orm"):
		var o := _tex(mp["orm"])
		m.roughness_texture = o
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	return m


# ------------------------------------------------------------------ nodes from buffers
func _make_nodes() -> void:
	var root := Node3D.new()
	root.name = "CityGeometry"
	add_child(root)
	# materials
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = load("res://world/city/terrain.gdshader")
	var mask := geo.build_park_mask()
	terrain_mat.set_shader_parameter("mask", ImageTexture.create_from_image(mask))
	terrain_mat.set_shader_parameter("map_size", d.size)
	var gm := _maps("gravel_concrete_02")
	var pm := _maps("sparse_grass")
	terrain_mat.set_shader_parameter("alb_g", _tex(gm["albedo"]))
	terrain_mat.set_shader_parameter("nrm_g", _tex(gm["normal"]))
	terrain_mat.set_shader_parameter("alb_p", _tex(pm["albedo"]))
	terrain_mat.set_shader_parameter("nrm_p", _tex(pm["normal"]))
	var road_mat := ShaderMaterial.new()
	road_mat.shader = load("res://world/city/road.gdshader")
	var rm := _maps("asphalt_02")
	road_mat.set_shader_parameter("alb", _tex(rm["albedo"]))
	road_mat.set_shader_parameter("nrm", _tex(rm["normal"]))
	road_mat.set_shader_parameter("orm", _tex(rm["orm"]))
	var wall_mat := ShaderMaterial.new()
	wall_mat.shader = load("res://world/city/facade.gdshader")
	var ids := ["red_brick_03", "concrete_wall_008", "beige_wall_001"]
	for i in 3:
		var wm := _maps(ids[i])
		wall_mat.set_shader_parameter("alb%d" % i, _tex(wm["albedo"]))
		wall_mat.set_shader_parameter("nrm%d" % i, _tex(wm["normal"]))
	# v2: photo facades read as white static at night (the default look), so the clean procedural windows are used
	# unless --photo-facades is passed. Skipping the texture arrays also saves load time and ~100 MB of VRAM.
	var fa := _facade_arrays() if "--photo-facades" in OS.get_cmdline_user_args() else []
	if not fa.is_empty():
		wall_mat.set_shader_parameter("fac_alb", fa[0])
		wall_mat.set_shader_parameter("fac_nrm", fa[1])
		wall_mat.set_shader_parameter("photos", true)
	var styled_mat := ShaderMaterial.new()   # landmarks/styled.gdshader (tag colours, shaped roofs, landmark parts)
	styled_mat.shader = load("res://world/city/landmarks/styled.gdshader")
	var roof_mat := _surface(ROOF_NAME, 4.0, Vector3(0.7, 0.7, 0.7))
	var walk_mat := _surface("concrete_pavement", 2.8, Vector3(0.72, 0.75, 0.8))
	var path_mat := _surface("concrete_pavement", 2.8, Vector3(0.65, 0.68, 0.72))
	var tree_a := _model_mesh(_by_role("tree_small"), 8.0)
	var tree_b := _model_mesh(_by_role("sapling"), 10.0)
	var marks_mat := StandardMaterial3D.new()
	marks_mat.albedo_color = Color(0.62, 0.62, 0.6)
	marks_mat.roughness = 0.75
	var props_mat := ShaderMaterial.new()
	props_mat.shader = load("res://world/city/props.gdshader")
	var lamp_mesh := _lamp_mesh()
	var tl_mesh := CityGeo.traffic_light_mesh()
	var lamp_mat := props_mat
	for k in geo.tiles:
		var t: CityGeo.Tile = geo.tiles[k]
		var tn := Node3D.new()
		tn.name = "Tile_%d_%d" % [k.x, k.y]
		root.add_child(tn)
		_mesh_node(tn, "Terrain", t.terrain, terrain_mat)
		_mesh_node(tn, "Roads", t.road, road_mat)
		_mesh_node(tn, "Paths", t.path, path_mat)
		_mesh_node(tn, "Sidewalks", t.walk, walk_mat)
		_mesh_node(tn, "Walls", t.wall, wall_mat)
		_mesh_node(tn, "Roofs", t.roof, roof_mat)
		_mesh_node(tn, "StyledRoofs", t.sr, styled_mat)
		_mesh_node(tn, "StyledDeco", t.sd, styled_mat)
		var mk := _mesh_node(tn, "Marks", t.marks, marks_mat)
		if mk != null:
			mk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh_node(tn, "Props", t.props, props_mat)
		# collision: one static body per tile, layer 1 (world_static)
		var body := StaticBody3D.new()
		body.name = "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		tn.add_child(body)
		_shape(body, "Buildings", t.wall.faces + t.roof.faces + t.sr.faces)
		_shape(body, "Roads", t.road.faces + t.path.faces + t.walk.faces)
		_multimesh(tn, "Trees", t.trees, tree_a, null, 200.0)
		_multimesh(tn, "Saplings", t.saplings, tree_b, null, 220.0)
		for lt in t.lamps:
			lamp_positions.append(lt * Vector3(1.3, 6.95, 0.0))
		# street furniture: MultiMesh visuals + breakable colliders (physics/breakables)
		BreakableField.attach(tn, "lamp", _multimesh(tn, "Lamps", t.lamps, lamp_mesh, lamp_mat, 150.0), t.lamps)
		BreakableField.attach(tn, "street_tree", _multimesh(tn, "StreetTrees", t.street_trees, tree_a, null, 200.0), t.street_trees)
		BreakableField.attach(tn, "traffic_light", _multimesh(tn, "TrafficLights", t.tlights, tl_mesh, props_mat, 200.0), t.tlights)
	_terrain_collision(root)
	_scatter_physics_props()
	# water
	var wb := geo.build_water()
	if not wb.is_empty():
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Color(0.04, 0.1, 0.13)
		wmat.roughness = 0.05
		wmat.metallic = 0.0
		wmat.metallic_specular = 0.9
		_mesh_node(root, "Water", wb, wmat)
	# far ground so the world edge is not a void
	var far := MeshInstance3D.new()
	far.name = "FarGround"
	var pl := PlaneMesh.new()
	pl.size = Vector2(9000, 9000)
	far.mesh = pl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.2, 0.24, 0.17)
	fm.roughness = 1.0
	far.material_override = fm
	far.position = Vector3(0, -3.0, 0)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(far)
	_make_signs(root)
	# landmarks as named markers
	var lm := Node3D.new()
	lm.name = "Landmarks"
	add_child(lm)
	for l in d.landmarks:
		if lm.get_child_count() >= 2000:  # invisible markers (session respawn roofs, Carney); 150 cut off Parliament
			break
		var p: Array = l["p"]
		var m := Marker3D.new()
		m.name = str(l["name"]).validate_node_name()
		lm.add_child(m)
		m.position = Vector3(p[0], d.height(p[0], p[1]), p[1])


func args_sign_dbg(txt: String) -> bool:
	return txt.contains("KPMG") or txt.contains("Shopify") or txt.contains("Ottawa")


## Name signs (Label3D on a dark plate, brand colour, optional user logo from cities/<name>/brands/<slug>.png).
func _make_signs(root: Node3D) -> void:
	var sn := Node3D.new()
	sn.name = "Signage"
	root.add_child(sn)
	for sg in geo.signs:
		var txt: String = sg["text"]
		var w: float = sg["w"]
		var logo: Texture2D = sg["logo"]
		if args_sign_dbg(txt):
			print("[sign] ", txt.replace("
", " / "), " pos ", sg["pos"], " nrm ", sg["nrm"])
		var px: float = sg["px"]
		var nrm: Vector3 = sg["nrm"]
		var basis := Basis(Vector3.UP, atan2(nrm.x, nrm.z))
		var lb := Label3D.new()
		lb.text = txt
		lb.font_size = 64
		lb.pixel_size = px
		lb.outline_size = 0
		lb.shaded = false
		lb.double_sided = false
		lb.modulate = sg["color"]
		lb.alpha_cut = Label3D.ALPHA_CUT_DISABLED
		lb.transform = Transform3D(basis, sg["pos"] + basis * Vector3(w * 0.14 if logo != null else 0.0, 0.0, 0.0))
		sn.add_child(lb)
		if logo != null:
			var sp := Sprite3D.new()
			sp.texture = logo
			sp.shaded = false
			sp.double_sided = false
			var hh := minf(w * 0.2, 2.6)
			sp.pixel_size = hh / float(logo.get_height())
			sp.transform = Transform3D(basis, sg["pos"] + basis * Vector3(-w * 0.36, 0.0, 0.0))
			sn.add_child(sp)


const FACADE_IDS := ["Facade018A", "Facade019A", "Facade020A", "Facade001", "Facade002", "Facade004", "Facade005", "Facade006"]


## Photographed facades (ambientCG) packed into two Texture2DArrays (albedo, normal) at 1024 px.
## Returns [] when the files are missing (the shader then falls back to procedural windows).
func _facade_arrays() -> Array:
	var albs: Array[Image] = []
	var nrms: Array[Image] = []
	for id in FACADE_IDS:
		var mp := _maps(id)
		if mp.is_empty():
			return []
		for k in ["albedo", "normal"]:
			# imported resource (works in the exported pck); VRAM-compressed textures are decompressed to build the array
			var tex := _tex(mp[k])
			var img: Image = tex.get_image() if tex != null else null
			if img == null:
				return []
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGB8)
			img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
			img.generate_mipmaps()
			(albs if k == "albedo" else nrms).append(img)
	var ta := Texture2DArray.new()
	ta.create_from_images(albs)
	var tn := Texture2DArray.new()
	tn.create_from_images(nrms)
	return [ta, tn]


func _surface(id: String, tile: float, tint: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/city/surface.gdshader")
	var mp := _maps(id)
	m.set_shader_parameter("alb", _tex(mp["albedo"]))
	m.set_shader_parameter("nrm", _tex(mp["normal"]))
	if mp.has("orm"):
		m.set_shader_parameter("orm", _tex(mp["orm"]))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tile", tile)
	return m


## Grid of box-projected reflection probes over the playable core (captured once, re-captured on look changes).
func _make_probes() -> void:
	Christmas.attach(self)   # T2.4 jam decorations (lights, big tree, snow caps); idempotent
	NeonCity.attach(self)    # v2 cyberpunk layer: neon tubes + holographic billboards (lit by the `neon` uniform)
	var core := minf(d.half, 360.0)
	var n := clampi(ceili(2.0 * core / 80.0), 1, 7)
	var sp := 2.0 * core / n
	var root := Node3D.new()
	root.name = "Probes"
	add_child(root)
	for j in n:
		for i in n:
			var x := -core + (i + 0.5) * sp
			var z := -core + (j + 0.5) * sp
			var pr := ReflectionProbe.new()
			pr.update_mode = ReflectionProbe.UPDATE_ONCE
			pr.box_projection = true
			pr.size = Vector3(sp * 1.15, 140.0, sp * 1.15)
			pr.max_distance = sp * 1.6
			pr.intensity = 1.0
			pr.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
			pr.cull_mask = 1  # layer 2 = depth-reading fake light pools, not valid inside a probe capture
			root.add_child(pr)
			pr.position = Vector3(x, d.height(x, z) + 22.0, z)
			probes.append(pr)


func refresh_probes() -> void:
	for pr in probes:
		pr.update_mode = ReflectionProbe.UPDATE_ALWAYS
	for _i in 3:
		await get_tree().process_frame
	for pr in probes:
		pr.update_mode = ReflectionProbe.UPDATE_ONCE


func _mesh_node(parent: Node, nm: String, buf: MeshBuf, mat: Material) -> MeshInstance3D:
	if buf.is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = buf.to_mesh()
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _shape(body: StaticBody3D, nm: String, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var cs := CollisionShape3D.new()
	cs.name = nm
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	cs.shape = sh
	body.add_child(cs)


## One HeightMapShape3D for the whole city, resampled to 2 m so no shape scaling is needed.
func _terrain_collision(root: Node3D) -> void:
	var cell := 2.0
	var cnt := int(d.size / cell) + 1
	var data := PackedFloat32Array()
	data.resize(cnt * cnt)
	for j in cnt:
		for i in cnt:
			data[j * cnt + i] = d.height(-d.half + i * cell, -d.half + j * cell)
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	root.add_child(body)
	var cs := CollisionShape3D.new()
	var hs := HeightMapShape3D.new()
	hs.map_width = cnt
	hs.map_depth = cnt
	hs.map_data = data
	cs.shape = hs
	cs.scale = Vector3(cell, 1.0, cell)
	body.add_child(cs)


func _model_mesh(asset: Dictionary, height: float) -> Mesh:
	if asset.is_empty():
		return null
	var path: String = asset.get("lods", {}).get("far", asset.get("path", ""))
	var ps := load(path.trim_suffix(".import")) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate()
	var mi := _first_mesh(inst)
	var mesh: Mesh = mi.mesh if mi != null else null
	inst.free()
	return mesh


func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


func _multimesh(parent: Node, nm: String, xf: Array[Transform3D], mesh: Mesh, mat: Material, vis_end: float) -> MultiMeshInstance3D:
	if xf.is_empty() or mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = nm
	mmi.multimesh = mm
	if mat != null:
		mmi.material_override = mat
	mmi.visibility_range_end = vis_end
	mmi.visibility_range_end_margin = 20.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


func _box(b: MeshBuf, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var dirs := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	for dir: Vector3 in dirs:
		var ax := Vector3.UP if absf(dir.y) < 0.5 else Vector3.RIGHT
		var u := dir.cross(ax).normalized()
		var v := dir.cross(u).normalized()
		var ctr := c + dir * (h * dir.abs()).length() * 1.0
		ctr = c + Vector3(dir.x * h.x, dir.y * h.y, dir.z * h.z)
		var ue := Vector3(absf(u.x) * h.x, absf(u.y) * h.y, absf(u.z) * h.z).length()
		var ve := Vector3(absf(v.x) * h.x, absf(v.y) * h.y, absf(v.z) * h.z).length()
		var i0 := b.vert(ctr - u * ue - v * ve, dir)
		var i1 := b.vert(ctr + u * ue - v * ve, dir)
		var i2 := b.vert(ctr + u * ue + v * ve, dir)
		var i3 := b.vert(ctr - u * ue + v * ve, dir)
		b.tri_facing(i0, i1, i2, dir)
		b.tri_facing(i0, i2, i3, dir)


func _lamp_mesh() -> Mesh:
	var b := MeshBuf.new()
	b.with_color = true
	var grey := Color(0.16, 0.17, 0.18)
	b.add_box(Vector3(0, 3.6, 0), Vector3(0.14, 7.2, 0.14), grey)
	b.add_box(Vector3(0.7, 7.15, 0), Vector3(1.5, 0.1, 0.1), grey)
	b.add_box(Vector3(1.35, 7.05, 0), Vector3(0.7, 0.14, 0.28), Color(1.0, 0.85, 0.6), Transform3D.IDENTITY, true)
	return b.to_mesh()


# ------------------------------------------------------------------ sky and sun
func _setup_sky() -> void:
	var sun := $Sun as DirectionalLight3D
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	var az := deg_to_rad(SUN_AZIMUTH_DEG)
	var el := deg_to_rad(SUN_ELEVATION_DEG)
	var hdri := Vector3.ZERO
	var a := _asset(SKY_ID)
	if not a.is_empty() and a.has("path"):
		hdri = _brightest_dir(a["path"])
	if hdri != Vector3.ZERO:
		# Rotate the sky about Y only (no tilt) so the sun disc lands at our azimuth, and take its real elevation.
		el = maxf(asin(clampf(hdri.y, -1.0, 1.0)), deg_to_rad(11.0))
		var theta := atan2(hdri.x, -hdri.z)
		env.sky_rotation = Basis(Vector3.UP, theta - az).get_euler()
	var sun_dir := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)).normalized()
	sun.global_transform = Transform3D(Basis.looking_at(-sun_dir, Vector3.UP), Vector3.ZERO)


## Direction (in the panorama's own frame) of the brightest pixel of the upper hemisphere.
func _brightest_dir(res_path: String) -> Vector3:
	var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
	if img == null:
		return Vector3.ZERO
	img.resize(512, 256, Image.INTERPOLATE_BILINEAR)
	var best := -1.0
	var bx := 0
	var by := 0
	for y in 128:
		for x in 512:
			var c := img.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			if l > best:
				best = l
				bx = x
				by = y
	var theta := ((bx + 0.5) / 512.0 - 0.5) * TAU
	var phi := (by + 0.5) / 256.0 * PI
	return Vector3(sin(phi) * sin(theta), cos(phi), -sin(phi) * cos(theta)).normalized()


# ------------------------------------------------------------------ contract nodes
func _make_contract_nodes() -> void:
	# SpawnPoint: nearest decent street to the centre, facing along it
	var best := INF
	var bp := Vector2.ZERO
	var bd := Vector2(0, -1)
	for r in d.roads:
		var ty: String = r["t"]
		if r.has("b") or not CityGeo.SIDEWALK.has(ty):
			continue
		var pts := CityData.to_ring(r["p"])
		var plen := 0.0
		for i in pts.size() - 1:
			plen += pts[i].distance_to(pts[i + 1])
		if plen < 70.0:
			continue
		for i in pts.size() - 1:
			var cp := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, pts[i], pts[i + 1])
			var sc := cp.length() + (0.0 if ty in ["primary", "secondary", "tertiary"] else 12.0)
			if sc < best:
				best = sc
				bp = cp
				bd = (pts[i + 1] - pts[i]).normalized()
	spawn_xz = bp
	var gy := d.height(bp.x, bp.y) + 0.12
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	add_child(spawn)
	var fwd := Vector3(bd.x, 0.0, bd.y)
	spawn.global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), Vector3(bp.x, gy + 2.0, bp.y))
	_finish_contract()
	_make_bench_path()


## Antenna and debug camera (cheap enough to redo after loading a baked scene).
func _finish_contract() -> void:
	var spawn := get_node_or_null("SpawnPoint") as Marker3D
	var ant := get_node_or_null("Antenna") as Marker3D
	if ant == null:
		ant = Marker3D.new()
		ant.name = "Antenna"
		add_child(ant)
		var bi := -1
		var bt := -INF
		for i in d.buildings.size():
			var c := d.b_rect[i].get_center()
			var area := d.b_rect[i].get_area()
			if c.length() < 150.0 and area > 120.0 and d.b_top[i] > bt:
				bt = d.b_top[i]
				bi = i
		if bi >= 0:
			var c2 := d.b_rect[bi].get_center()
			ant.position = Vector3(c2.x, bt + 5.0, c2.y)
		elif spawn != null:
			ant.position = spawn.position + Vector3(0, 6, 0)
	var cam := get_node_or_null("DebugCamera") as Camera3D
	if cam != null and spawn != null:
		cam.global_transform = spawn.global_transform


func _make_bench_path() -> void:
	var pts := _bench_points()
	var curve := Curve3D.new()
	var ys := PackedFloat32Array()
	var smp := PackedVector2Array()
	var acc := 0.0
	for i in pts.size():
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		smp.append(pts[i])
		var g := d.height(pts[i].x, pts[i].y)
		var y := g + 32.0 + 5.0 * sin(acc / 80.0)
		var roof := d.roof_near(pts[i].x, pts[i].y, 14.0)
		if roof > -1e9:
			y = maxf(y, roof + 7.0)
		ys.append(y)
	for _pass in 4:
		var sm := ys.duplicate()
		for i in range(1, ys.size() - 1):
			sm[i] = ys[i - 1] * 0.25 + ys[i] * 0.5 + ys[i + 1] * 0.25
		ys = sm
	var cnt := smp.size()
	for i in cnt:
		var p := Vector3(smp[i].x, ys[i], smp[i].y)
		var prev := Vector3(smp[maxi(i - 1, 0)].x, ys[maxi(i - 1, 0)], smp[maxi(i - 1, 0)].y)
		var nxt := Vector3(smp[mini(i + 1, cnt - 1)].x, ys[mini(i + 1, cnt - 1)], smp[mini(i + 1, cnt - 1)].y)
		var tg := (nxt - prev) / 6.0
		curve.add_point(p, -tg, tg)
	curve.bake_interval = 1.0
	var path := Path3D.new()
	path.name = "BenchPath"
	path.curve = curve
	path.add_to_group("bench_path")
	add_child(path)
	print("[city] bench path %.0f m" % curve.get_baked_length())


## Long smooth route through the centre following the road graph, as 2D points ~12 m apart.
func _bench_points() -> PackedVector2Array:
	var nodes: Array = d.graph.get("nodes", [])
	var edges: Array = d.graph.get("edges", [])
	var line := PackedVector2Array()
	if nodes.size() > 1 and edges.size() > 0:
		var adj := {}
		for ei in edges.size():
			var e: Array = edges[ei]
			for pair in [[int(e[0]), int(e[1])], [int(e[1]), int(e[0])]]:
				if not adj.has(pair[0]):
					adj[pair[0]] = []
				(adj[pair[0]] as Array).append([ei, pair[1]])
		var start := -1
		var sd := INF
		for i in nodes.size():
			var dd := Vector2(nodes[i][0], nodes[i][1]).length()
			if adj.has(i) and (adj[i] as Array).size() >= 2 and dd < sd:
				sd = dd
				start = i
		if start >= 0:
			var used := {}
			var fw := _walk(nodes, edges, adj, start, Vector2.ZERO, used, 430.0)
			var dir0 := (fw[1] - fw[0]).normalized() if fw.size() > 1 else Vector2.RIGHT
			var bw := _walk(nodes, edges, adj, start, -dir0, used, 430.0)
			for i in range(bw.size() - 1, 0, -1):
				line.append(bw[i])
			line.append_array(fw)
	if line.size() < 2:
		line = PackedVector2Array([Vector2(-300, 0), Vector2(300, 0)])
	for _i in 3:  # Chaikin corner cutting
		var out := PackedVector2Array([line[0]])
		for i in line.size() - 1:
			out.append(line[i].lerp(line[i + 1], 0.25))
			out.append(line[i].lerp(line[i + 1], 0.75))
		out.append(line[line.size() - 1])
		line = out
	# resample every 12 m
	var res := PackedVector2Array([line[0]])
	var carry := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var l := a.distance_to(b)
		var pos := 12.0 - carry
		while pos <= l:
			res.append(a.lerp(b, pos / l))
			pos += 12.0
		carry = l - (pos - 12.0)
	if res.size() > 60:  # keep ~720 m centred on the middle of the route
		res = res.slice((res.size() - 60) / 2, (res.size() - 60) / 2 + 60)
	return res


func _walk(nodes: Array, edges: Array, adj: Dictionary, start: int, init_dir: Vector2, used: Dictionary, maxlen: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(nodes[start][0], nodes[start][1])])
	var cur := start
	var dir := init_dir
	var total := 0.0
	while total < maxlen:
		var best_e := -1
		var best_n := -1
		var best_s := -INF
		for pr in (adj.get(cur, []) as Array):
			var ei: int = pr[0]
			if used.has(ei):
				continue
			var o: int = pr[1]
			var dv := Vector2(nodes[o][0], nodes[o][1]) - pts[pts.size() - 1]
			if dv.length() < 1.0:
				continue
			var s := dv.normalized().dot(dir) if dir != Vector2.ZERO else float(edges[ei][2]) * 0.01
			if dir != Vector2.ZERO and s < -0.1:
				continue
			if s > best_s:
				best_s = s
				best_e = ei
				best_n = o
		if best_e < 0:
			break
		used[best_e] = true
		var np := Vector2(nodes[best_n][0], nodes[best_n][1])
		dir = (np - pts[pts.size() - 1]).normalized()
		total += np.distance_to(pts[pts.size() - 1])
		pts.append(np)
		cur = best_n
	return pts


# ------------------------------------------------------------------ bake
func _do_bake() -> void:
	var holder := Node3D.new()
	holder.name = "CityBaked"
	for c in get_children():
		if c.name in ["WorldEnvironment", "Sun", "DebugCamera"]:
			continue
		remove_child(c)
		holder.add_child(c)
		c.owner = holder
		_own(c, holder)
	var ps := PackedScene.new()
	var err := ps.pack(holder)
	if err == OK:
		var out := "res://cities/%s/city_baked.scn" % city_name
		err = ResourceSaver.save(ps, out)
		print("[city] bake -> %s (%d)" % [out, err])
	else:
		push_error("[city] pack failed %d" % err)


func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own(c, owner_node)


## --ctest: after physics has a few frames, ray-cast down at the spawn, the centre and a sidewalk-ish offset.
func _ground_test() -> void:
	for _i in 4:
		await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for p in [spawn_xz, Vector2.ZERO, spawn_xz + Vector2(8, 0), spawn_xz + Vector2(0, 8)]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400, p.y), Vector3(p.x, -50, p.y), 1)
		var hit := space.intersect_ray(q)
		print("[city] ground test (%.0f,%.0f): hit y=%s terrain y=%.2f" % [p.x, p.y, ("%.2f" % hit.position.y) if hit else "none", d.height(p.x, p.y)])


## Light-density physical props (bins, cones, barriers, crates) on sidewalks, placed asleep.
func _scatter_physics_props() -> void:
	if geo == null or geo.prop_spots.is_empty():
		return
	var sp := PropSpawner.new()
	sp.name = "PhysicsProps"
	add_child(sp)
	sp.rng.seed = 99
	for s in geo.prop_spots:
		sp.scatter(s[0] as String, PackedVector3Array([s[1] as Vector3]), true)
