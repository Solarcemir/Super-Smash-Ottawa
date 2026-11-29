class_name LookController
extends Node
## Time-of-day / weather presets for any level that has a WorldEnvironment and a DirectionalLight3D "Sun".
## Usage: LookController.attach(level)  (after the level is in the tree). Args: --look=golden_snow|snowy_day|christmas_eve|golden|noon|overcast_wet|night_rain.
## L (action cycle_look) cycles. Sets the global shader uniforms wetness / rain / night, the sky, sun, fog, exposure,
## rain particles and (when the level exposes `lamp_positions`) a pool of OmniLight3D on the lamps nearest the camera.
## If the level has a `refresh_probes()` method it is called after every change (reflection probes re-capture).

const ORDER: Array[String] = ["christmas_eve", "golden_snow", "snowy_day", "golden", "blue_hour", "noon", "overcast_wet", "night_rain"]
const LAMP_POOL := 48

# pano = Poly Haven HDRI id (sun azimuth/elevation follow the HDRI), else a procedural sky from the colours.
const PRESETS := {
	# Default jam look (2026-11-28): the forest's golden-hour light on snowy Ottawa — low warm sun, physical sky,
	# volumetric light shafts, warm highlights / blue snow shadows, more contrast. Built for realistic fighters.
	"golden_snow": {
		"pano": "", "sky": "physical", "az": 150.0, "el": 12.0, "sun_color": Color(1.0, 0.8, 0.58), "sun_energy": 4.4, "sun_soft": 0.6,
		"turb": 2.2, "ray": 3.4, "ray_col": Color(0.22, 0.45, 1.0), "mie_col": Color(1.0, 0.72, 0.48), "ground": Color(0.55, 0.6, 0.68),
		"ambient": 1.0, "exposure": 0.9, "fog": 0.0005, "fog_color": Color(0.6, 0.7, 0.86), "fog_sky": 0.2, "vfog": 0.004,
		"glow": 0.4, "glow_thr": 1.25, "wet": 0.0, "rain": 0.0, "night": 0.0, "snow": 1.0, "snowfall": 0.3, "ssr": false, "auto_ev": false,
		"ev_mult": 1.0, "ev_min": 50.0, "ev_max": 1600.0, "sat": 1.1, "contrast": 1.14,
	},
	# Christmas jam looks: clean, bright, a touch saturated, soft shadows, bloom-friendly, so cel-shaded anime fighters read well.
	"snowy_day": {
		"pano": "", "az": 235.0, "el": 30.0, "sky_top": Color(0.5, 0.67, 0.9), "sky_hor": Color(0.88, 0.92, 0.97), "sky_ground": Color(0.78, 0.76, 0.74),
		"sky_energy": 1.0, "sun_color": Color(1.0, 0.94, 0.86), "sun_energy": 2.4, "sun_soft": 1.2,
		"ambient": 1.35, "exposure": 0.5, "fog": 0.0011, "fog_color": Color(0.74, 0.83, 0.95), "vfog": 0.0,
		"glow": 0.45, "glow_thr": 1.5, "wet": 0.0, "rain": 0.0, "night": 0.0, "snow": 1.0, "snowfall": 0.55, "ssr": false, "auto_ev": false,
		"ev_mult": 1.0, "ev_min": 50.0, "ev_max": 1600.0, "sat": 1.15, "contrast": 1.1,
	},
	# Default since v2: snowy cyberpunk Christmas night. Deep violet sky with a magenta horizon, coloured haze
	# (volumetric on high/ultra), dimmer ambient so neon tubes, holograms, windows and string lights carry the
	# image; slightly wet streets + SSR (high/ultra) reflect them. `neon` lights world/neon.
	"christmas_eve": {
		"pano": "", "az": 215.0, "el": 34.0, "sky_top": Color(0.01, 0.012, 0.06), "sky_hor": Color(0.3, 0.07, 0.38), "sky_ground": Color(0.05, 0.04, 0.1), "sky_energy": 1.0, "sun_color": Color(0.45, 0.6, 1.0), "sun_energy": 0.7, "sun_soft": 1.5,
		"ambient": 1.15, "exposure": 1.4, "fog": 0.0036, "fog_color": Color(0.24, 0.07, 0.32), "fog_sky": 0.6, "vfog": 0.012,
		"glow": 1.25, "glow_thr": 0.8, "wet": 0.3, "rain": 0.0, "night": 1.0, "snow": 1.0, "snowfall": 0.8, "ssr": true, "auto_ev": false,
		"ev_mult": 1.0, "ev_min": 50.0, "ev_max": 800.0, "sat": 1.32, "contrast": 1.12, "neon": 1.0,
	},
	"golden": {
		"pano": "", "sky": "physical", "az": 250.0, "el": 16.0, "sun_color": Color(1.0, 0.88, 0.7), "sun_energy": 3.8,
		"turb": 2.2, "ray": 3.2, "ray_col": Color(0.26, 0.5, 1.0), "mie_col": Color(1.0, 0.8, 0.62), "ground": Color(0.28, 0.3, 0.34),
		"ambient": 1.7, "exposure": 1.15, "fog": 0.00035, "fog_color": Color(0.55, 0.7, 0.92), "vfog": 0.0,
		"glow": 0.25, "glow_thr": 1.8, "wet": 0.0, "rain": 0.0, "night": 0.0, "ssr": false, "auto_ev": false, "ev_mult": 1.0,
		"ev_min": 50.0, "ev_max": 1600.0, "sat": 1.12, "contrast": 1.1,
	},
	"blue_hour": {
		"pano": "", "az": 250.0, "el": 1.5, "sky_top": Color(0.035, 0.07, 0.27), "sky_hor": Color(0.95, 0.5, 0.4), "sky_ground": Color(0.08, 0.07, 0.1),
		"sky_energy": 1.0, "sun_color": Color(1.0, 0.55, 0.4), "sun_energy": 0.7,
		"ambient": 1.6, "exposure": 1.5, "fog": 0.0014, "fog_color": Color(0.55, 0.45, 0.55), "vfog": 0.003,
		"glow": 0.7, "glow_thr": 1.0, "wet": 0.0, "rain": 0.0, "night": 0.4, "ssr": false, "auto_ev": false, "ev_mult": 1.0,
		"ev_min": 50.0, "ev_max": 1600.0, "sat": 1.12, "contrast": 1.1,
	},
	"noon": {
		"pano": "", "sky": "physical", "az": 215.0, "el": 56.0, "sun_color": Color(1.0, 0.96, 0.9), "sun_energy": 3.4,
		"turb": 1.6, "ray": 2.8, "ray_col": Color(0.2, 0.45, 1.0), "mie_col": Color(1.0, 0.95, 0.9), "ground": Color(0.35, 0.34, 0.33),
		"ambient": 1.2, "exposure": 0.95, "fog": 0.0004, "fog_color": Color(0.7, 0.8, 0.95), "vfog": 0.0,
		"glow": 0.2, "glow_thr": 2.4, "wet": 0.0, "rain": 0.0, "night": 0.0, "ssr": false, "auto_ev": false, "ev_mult": 1.0,
		"ev_min": 50.0, "ev_max": 1600.0, "sat": 1.15, "contrast": 1.1,
	},
	"overcast_wet": {
		"pano": "", "az": 200.0, "el": 50.0, "sky_top": Color(0.42, 0.46, 0.52), "sky_hor": Color(0.62, 0.65, 0.68), "sky_ground": Color(0.25, 0.26, 0.27),
		"sky_energy": 1.1, "sun_color": Color(0.85, 0.9, 1.0), "sun_energy": 0.5,
		"ambient": 1.5, "exposure": 1.0, "fog": 0.0035, "fog_color": Color(0.6, 0.63, 0.66), "vfog": 0.004,
		"glow": 0.2, "glow_thr": 2.0, "wet": 0.9, "rain": 0.35, "night": 0.0, "ssr": true, "ev_min": 50.0, "ev_max": 1600.0, "sat": 0.9,
	},
	"night_rain": {
		"pano": "", "sky": "night", "az": 200.0, "el": 38.0, "sun_color": Color(0.5, 0.62, 1.0), "sun_energy": 0.5,
		"ambient": 2.1, "exposure": 2.1, "fog": 0.0028, "fog_color": Color(0.2, 0.15, 0.14), "vfog": 0.02,
		"glow": 0.9, "glow_thr": 0.9, "wet": 1.0, "rain": 0.5, "night": 1.0, "ssr": true, "ev_min": 50.0, "ev_max": 800.0, "auto_ev": false, "ev_mult": 1.0, "sat": 1.05, "contrast": 1.08,
	},
}

var level: Node3D
var look := "christmas_eve"
var env: Environment
var sun: DirectionalLight3D
var cam_attr: CameraAttributesPractical
var _rain: GPUParticles3D
var _snowfall: GPUParticles3D
var _sun_soft0 := 0.0
var _lights: Array[OmniLight3D] = []
var _lamp_t := 0.0
var _pano_cache: Dictionary = {}
var _night := 0.0
var _fx: Array[MultiMeshInstance3D] = []  # fake lamp pools + halos (night only)


static func attach(lvl: Node3D) -> LookController:
	var c := LookController.new()
	c.name = "LookController"
	c.level = lvl
	lvl.add_child(c)
	return c


func _ready() -> void:
	var we := _find_env(level)
	if we == null:
		push_warning("[look] no WorldEnvironment in level")
		return
	env = we.environment.duplicate() as Environment  # never modify the shared resource
	we.environment = env
	cam_attr = we.camera_attributes as CameraAttributesPractical
	sun = level.find_child("Sun", true, false) as DirectionalLight3D
	if sun != null:
		_sun_soft0 = sun.light_angular_distance
	_make_rain()
	_make_snowfall()
	_make_lights()
	var want := "christmas_eve" if level.has_method("get_city_meta") else "golden"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--look="):
			want = a.substr(7)
	apply(want)


func _find_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n as WorldEnvironment
	for c in n.get_children():
		var r := _find_env(c)
		if r != null:
			return r
	return null


func apply(name: String) -> void:
	if not PRESETS.has(name):
		push_warning("[look] unknown look %s" % name)
		return
	look = name
	var p: Dictionary = PRESETS[name]
	var az := deg_to_rad(float(p["az"]))
	var el := deg_to_rad(float(p.get("el", 30.0)))
	var sky := Sky.new()
	var pano_id: String = p["pano"]
	var kind: String = p.get("sky", "")
	var sd0 := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)).normalized()
	if kind == "physical":
		var pm := PhysicalSkyMaterial.new()
		pm.rayleigh_coefficient = p.get("ray", 2.6)
		pm.rayleigh_color = p.get("ray_col", Color(0.3, 0.5, 0.95))
		pm.mie_coefficient = 0.008
		pm.mie_eccentricity = 0.8
		pm.mie_color = p.get("mie_col", Color(1.0, 0.76, 0.52))
		pm.turbidity = p.get("turb", 4.5)
		pm.sun_disk_scale = 1.0
		pm.ground_color = p.get("ground", Color(0.2, 0.19, 0.2))
		pm.energy_multiplier = 1.0
		sky.sky_material = pm
		env.sky_rotation = Vector3.ZERO
	elif kind == "night":
		var sh := ShaderMaterial.new()
		sh.shader = load("res://looks/night_sky.gdshader") as Shader
		sh.set_shader_parameter("moon_dir", Vector3(-sd0.x, 0.5, -sd0.z).normalized())
		sky.sky_material = sh
		env.sky_rotation = Vector3.ZERO
	elif pano_id != "":
		var path := "res://assets/ph/hdri/%s_2k.hdr" % pano_id
		var tex := load(path) as Texture2D
		var pm := PanoramaSkyMaterial.new()
		pm.panorama = tex
		sky.sky_material = pm
		var h := _brightest(path)
		if h != Vector3.ZERO:
			el = maxf(asin(clampf(h.y, -1.0, 1.0)), deg_to_rad(float(p["min_el"])))
			env.sky_rotation = Basis(Vector3.UP, atan2(h.x, -h.z) - az).get_euler()
	else:
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = p["sky_top"]
		sm.sky_horizon_color = p["sky_hor"]
		sm.ground_horizon_color = p["sky_hor"]
		sm.ground_bottom_color = p["sky_ground"]
		sm.sky_energy_multiplier = p["sky_energy"]
		sm.sun_angle_max = 0.0
		sm.use_debanding = true
		sky.sky_material = sm
		env.sky_rotation = Vector3.ZERO
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = p["ambient"]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_exposure = p["exposure"]
	env.fog_enabled = true
	env.fog_density = p["fog"]
	env.fog_light_color = p["fog_color"]
	env.fog_sky_affect = float(p.get("fog_sky", 1.0))
	var hq := Quality.current != "low"
	env.volumetric_fog_enabled = float(p["vfog"]) > 0.0 and hq
	env.volumetric_fog_density = p["vfog"]
	env.volumetric_fog_albedo = p["fog_color"].lightened(0.3)
	env.volumetric_fog_length = 120.0
	env.volumetric_fog_anisotropy = 0.6
	env.glow_enabled = true
	env.glow_intensity = p["glow"]
	env.glow_hdr_threshold = p["glow_thr"]
	env.glow_bloom = 0.03 if float(p["night"]) < 0.3 else 0.12
	env.ssr_enabled = bool(p["ssr"]) and hq
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.5
	env.adjustment_enabled = true
	env.adjustment_saturation = p["sat"]
	env.adjustment_contrast = p.get("contrast", 1.0)
	env.fog_sun_scatter = 0.5 if float(p["night"]) < 0.3 else 0.0
	env.fog_aerial_perspective = 0.6 if float(p["night"]) < 0.3 else 0.0
	if cam_attr != null:
		cam_attr.auto_exposure_enabled = p.get("auto_ev", true)
		cam_attr.exposure_multiplier = p.get("ev_mult", 1.0)
		cam_attr.auto_exposure_min_sensitivity = p["ev_min"]
		cam_attr.auto_exposure_max_sensitivity = p["ev_max"]
	if sun != null:
		var sd := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)).normalized()
		sun.global_transform = Transform3D(Basis.looking_at(-sd, Vector3.UP), sun.global_position)
		sun.light_color = p["sun_color"]
		sun.light_energy = p["sun_energy"]
		sun.light_angular_distance = float(p.get("sun_soft", _sun_soft0))
		sun.light_volumetric_fog_energy = 1.0 if float(p["night"]) < 0.3 else 0.25
	RenderingServer.global_shader_parameter_set("wetness", float(p["wet"]))
	RenderingServer.global_shader_parameter_set("rain", float(p["rain"]))
	RenderingServer.global_shader_parameter_set("night", float(p["night"]))
	RenderingServer.global_shader_parameter_set("snow", float(p.get("snow", 0.0)))
	RenderingServer.global_shader_parameter_set("neon", float(p.get("neon", 0.0)))
	var sf := float(p.get("snowfall", 0.0))
	_snowfall.emitting = sf > 0.02
	_snowfall.amount_ratio = clampf(sf, 0.05, 1.0)
	_night = p["night"]
	_rain.emitting = float(p["rain"]) > 0.02
	_rain.amount_ratio = clampf(float(p["rain"]), 0.05, 1.0)
	for l in _lights:
		l.visible = false
	_lamp_t = 1.0
	_update_lamp_fx()
	if level.has_method("refresh_probes"):
		level.call_deferred("refresh_probes")
	print("[look] %s" % name)


## Lamp colour: matches neon_lamp() in looks/lamp_pool.gdshader / lamp_halo.gdshader (keep in sync).
func lamp_color(p: Vector3) -> Color:
	var warm := Color(1.0, 0.82, 0.55)
	var n := posmod(int(floor(p.x * 0.37) + floor(p.z * 0.53)), 4)
	var c := Color(0.1, 0.85, 1.0) if n == 2 else (Color(1.0, 0.15, 0.75) if n == 3 else warm)
	return warm.lerp(c, float(PRESETS[look].get("neon", 0.0)))


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("cycle_look"):
		apply(ORDER[(ORDER.find(look) + 1) % ORDER.size()])
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _rain.emitting:
		_rain.global_position = cam.global_position + Vector3(0, 16, 0)
	if _snowfall.emitting:
		_snowfall.global_position = cam.global_position + Vector3(0, 9, 0)
	_lamp_t -= delta
	if _lamp_t <= 0.0:
		_lamp_t = 0.3
		_update_lamp_lights(cam.global_position)


func _make_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 7000
	_rain.lifetime = 0.9
	_rain.local_coords = false
	_rain.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	_rain.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(24, 0.5, 24)
	pm.direction = Vector3(0.08, -1, 0.04)
	pm.spread = 1.5
	pm.initial_velocity_min = 26.0
	pm.initial_velocity_max = 31.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	_rain.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.014, 0.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.8, 0.9, 0.3)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	qm.material = mat
	_rain.draw_pass_1 = qm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain)


func _make_snowfall() -> void:
	_snowfall = GPUParticles3D.new()
	_snowfall.name = "Snowfall"
	_snowfall.amount = 9000
	_snowfall.lifetime = 9.0
	_snowfall.preprocess = 9.0
	_snowfall.local_coords = false
	_snowfall.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 50, 80))
	_snowfall.emitting = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(26, 0.5, 26)
	pm.direction = Vector3(0.25, -1, 0.1)
	pm.spread = 12.0
	pm.initial_velocity_min = 1.2
	pm.initial_velocity_max = 2.4
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.5
	pm.turbulence_noise_scale = 2.0
	pm.turbulence_influence_min = 0.05
	pm.turbulence_influence_max = 0.15
	_snowfall.process_material = pm
	var qm := QuadMesh.new()
	qm.size = Vector2(0.075, 0.075)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 32
	gt.height = 32
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = gt
	mat.albedo_color = Color(1.4, 1.45, 1.6, 0.9)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.disable_receive_shadows = true
	qm.material = mat
	_snowfall.draw_pass_1 = qm
	_snowfall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_snowfall)


func _make_lights() -> void:
	for i in LAMP_POOL:
		var l := OmniLight3D.new()
		l.omni_range = 17.0
		l.light_energy = 5.0
		l.light_color = Color(1.0, 0.82, 0.55)
		l.omni_attenuation = 1.6
		l.shadow_enabled = false
		l.light_volumetric_fog_energy = 1.5
		l.visible = false
		add_child(l)
		_lights.append(l)


## Assign the pooled lights to the lamps nearest the camera (only at night).
func _update_lamp_lights(cp: Vector3) -> void:
	if _night < 0.3:
		for l in _lights:
			l.visible = false
		return
	var lp: Variant = level.get("lamp_positions")
	if not (lp is PackedVector3Array) or (lp as PackedVector3Array).is_empty():
		return
	var pos: PackedVector3Array = lp
	var d2 := PackedFloat32Array()
	d2.resize(pos.size())
	for i in pos.size():
		d2[i] = pos[i].distance_squared_to(cp)
	var sorted := d2.duplicate()
	sorted.sort()
	var thr := sorted[mini(LAMP_POOL, sorted.size()) - 1]
	var k := 0
	for i in pos.size():
		if d2[i] <= thr and k < LAMP_POOL:
			_lights[k].global_position = pos[i]
			_lights[k].light_color = lamp_color(pos[i])
			_lights[k].visible = true
			k += 1
	while k < LAMP_POOL:
		_lights[k].visible = false
		k += 1


func _brightest(res_path: String) -> Vector3:
	if _pano_cache.has(res_path):
		return _pano_cache[res_path]
	var tx := load(res_path) as Texture2D
	var img: Image = tx.get_image() if tx != null else null
	if img != null and img.is_compressed():
		img.decompress()
	var out := Vector3.ZERO
	if img != null:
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
		out = Vector3(sin(phi) * sin(theta), cos(phi), -sin(phi) * cos(theta)).normalized()
	_pano_cache[res_path] = out
	return out


## Cheap lamp lighting for the whole city: one additive depth-reading pool box and one glow sprite per lamp (MultiMesh).
func _update_lamp_fx() -> void:
	if _fx.is_empty() and _night > 0.3:
		var lp: Variant = level.get("lamp_positions")
		if lp is PackedVector3Array and not (lp as PackedVector3Array).is_empty():
			var pos: PackedVector3Array = lp
			_fx.append(_fx_mm(pos, "res://looks/lamp_pool.gdshader", Vector3(1, 1, 1), 2, 6.95 - 1.5, 260.0))
			_fx.append(_fx_mm(pos, "res://looks/lamp_halo.gdshader", Vector3(1, 1, 1), 1, 0.0, 600.0))
	for m in _fx:
		m.visible = _night > 0.3


func _fx_mm(pos: PackedVector3Array, shader_path: String, _unused: Vector3, layer: int, drop: float, vis_end: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var is_pool := layer == 2
	if is_pool:
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 1, 1)
		mm.mesh = bm
	else:
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		mm.mesh = qm
	mm.instance_count = pos.size()
	var radius := 12.0
	for i in pos.size():
		var t := Transform3D.IDENTITY
		if is_pool:
			t.basis = Basis.from_scale(Vector3(radius * 2.0, 6.0, radius * 2.0))
			t.origin = pos[i] - Vector3(0, drop, 0) + Vector3(0, 0.0, 0)
		else:
			t.origin = pos[i]
		mm.set_instance_transform(i, t)
	var mat := ShaderMaterial.new()
	mat.shader = load(shader_path) as Shader
	if is_pool:
		mat.set_shader_parameter("radius", radius)
		mat.set_shader_parameter("y_off", 1.5)
	var mi := MultiMeshInstance3D.new()
	mi.name = "LampPools" if is_pool else "LampHalos"
	mi.multimesh = mm
	mi.material_override = mat
	mi.layers = layer
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	mi.extra_cull_margin = 30.0
	add_child(mi)
	return mi
