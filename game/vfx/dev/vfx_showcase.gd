extends Node3D
## VFX showcase / test bench: every shared effect in a row on a snowy ground, looping, with a few
## character-tinted variants in a second row. Run:
##   bash tools/godot.sh run res://vfx/dev/vfx_showcase.tscn --resolution 1280x720
## User args (after `--`):
##   --vfx-shot=PATH          wait --vfx-t seconds (default 1.0), save a screenshot, quit
##   --vfx-t=1.0              shot time (effects are phased so each is at its best moment at t)
##   --vfx-focus=NAME         frame one slot close up (names below)
##   --vfx-sheet=DIR          for each slot (or --vfx-only=a,b): frame it, spawn it, save
##                            DIR/<name>_<ms>.png at each --vfx-times=0.05,0.2,0.5, then quit
##   --vfx-selftest           spawn everything, exercise CameraShake/Hitstop, check self-freeing
## Use Godot's `--fixed-fps 30` with shots so effect time does not depend on render speed.
## Keys (interactive): 1-9 spawn a slot's effect, Space = big explosion + shake + hitstop.

const SPACING := 7.0
const PERIOD := 2.4
const NAMES: PackedStringArray = ["hit_small", "hit_large", "explosion", "shockwave", "beam", "trail", "aura", "decals", "snow_burst"]
## Best-looking moment of each one-shot (seconds after spawn), used to phase the overview shot.
const BEST_T: Dictionary = {"hit_small": 0.05, "hit_large": 0.07, "explosion": 0.22, "shockwave": 0.3, "decals": 0.4, "snow_burst": 0.22}
const SANTA_RED := Color(1.0, 0.12, 0.1)
const SANTA_GOLD := Color(1.0, 0.78, 0.25)
const JENSEN_GREEN := Color(0.46, 1.0, 0.0)
const FROSTY_ICE := Color(0.45, 0.85, 1.0)
const GRINCH_GREEN := Color(0.55, 1.0, 0.2)
const GRINCH_PURPLE := Color(0.7, 0.3, 1.0)
const KIM_RED := Color(1.0, 0.2, 0.3)

var _args: Dictionary = {}
var _clock: float = 0.0
var _cam: Camera3D
var _fx_root: Node3D
var _next_spawn: Dictionary = {}
var _persistent: Array[Node] = []
var _beam: Beam
var _beam_slot: float = 0.0
var _orbiter: Node3D
var _orbit_center: Vector3 = Vector3.ZERO
var _decal_timer: float = 0.0
var _shot_mode: bool = false


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	_shot_mode = _args.has("vfx-shot") or _args.has("vfx-sheet")
	if _shot_mode:
		CameraShake.intensity = 0.0
	_build_world()
	_fx_root = Node3D.new()
	_fx_root.name = "Fx"
	add_child(_fx_root)
	if _args.has("vfx-sheet"):
		_run_sheet()
		return
	if _args.has("vfx-selftest"):
		_selftest()
		return
	_overview_camera()
	if _args.has("vfx-focus"):
		_focus(String(_args["vfx-focus"]))
	var shot_t: float = float(String(_args.get("vfx-t", "1.0")))
	for n: String in NAMES:
		if BEST_T.has(n):
			_next_spawn[n] = fposmod(shot_t - float(BEST_T[n]), PERIOD)
	_spawn_persistent(-1)
	_spawn_variants_persistent()
	if _args.has("vfx-shot"):
		_shot_after(shot_t, String(_args["vfx-shot"]))


func _process(delta: float) -> void:
	_clock += delta
	for n: String in _next_spawn.keys():
		if _clock >= float(_next_spawn[n]):
			_next_spawn[n] = float(_next_spawn[n]) + PERIOD
			_spawn_one_shot(n)
			_spawn_variant(n)
	_update_persistent(delta)


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.keycode >= KEY_1 and k.keycode <= KEY_9:
		var n: String = NAMES[k.keycode - KEY_1]
		if BEST_T.has(n):
			_spawn_one_shot(n)
	elif k.keycode == KEY_SPACE:
		Explosion.spawn(_fx_root, _slot_pos("explosion"), Explosion.DEFAULT_COLOR, 1.4)
		CameraShake.add(0.7)
		Hitstop.freeze_global(80)


# ------------------------------------------------------------------ effects

func _slot_x(n: String) -> float:
	return (float(NAMES.find(n)) - float(NAMES.size() - 1) * 0.5) * SPACING


func _slot_pos(n: String, z: float = 0.0) -> Vector3:
	return Vector3(_slot_x(n), 0.0, z)


func _spawn_one_shot(n: String, z: float = 0.0) -> void:
	var p: Vector3 = _slot_pos(n, z)
	match n:
		"hit_small":
			HitSpark.spawn(_fx_root, p + Vector3(0.45, 1.3, 0.4), HitSpark.DEFAULT_COLOR, 1.0, false)
		"hit_large":
			HitSpark.spawn(_fx_root, p + Vector3(0.45, 1.2, 0.4), SANTA_RED, 1.0, true, Vector3(1, 0.3, 0.3))
			if not _shot_mode:
				CameraShake.add(0.25)
		"explosion":
			Explosion.spawn(_fx_root, p, Explosion.DEFAULT_COLOR, 0.8)
			if not _shot_mode:
				CameraShake.add_at(0.6, p, 60.0)
		"shockwave":
			Shockwave.spawn(_fx_root, p, Shockwave.DEFAULT_COLOR, 0.8)
		"decals":
			var d1: ImpactDecal = ImpactDecal.spawn(_fx_root, p + Vector3(-1.3, 0, 0), Vector3.UP, ImpactDecal.Kind.SCORCH, Color(1.0, 0.5, 0.15), 1.0)
			var d2: ImpactDecal = ImpactDecal.spawn(_fx_root, p + Vector3(1.3, 0, 0), Vector3.UP, ImpactDecal.Kind.SNOW, Color.WHITE, 1.0)
			d1.hold_time = 1.8
			d1.fade_time = 0.5
			d2.hold_time = 1.8
			d2.fade_time = 0.5
		"snow_burst":
			SnowBurst.spawn(_fx_root, p + Vector3(0, 0.3, 0), SnowBurst.DEFAULT_COLOR, 1.0)


## Second row: the same effects tinted with character colours (tintability check).
func _spawn_variant(n: String) -> void:
	if _args.has("vfx-focus"):
		return
	var p: Vector3 = _slot_pos(n, -9.0)
	match n:
		"hit_small":
			HitSpark.spawn(_fx_root, p + Vector3(0.45, 1.3, 0.4), GRINCH_GREEN, 1.0, false)
		"hit_large":
			HitSpark.spawn(_fx_root, p + Vector3(0.45, 1.2, 0.4), FROSTY_ICE, 1.0, true)
		"explosion":
			Explosion.spawn(_fx_root, p, KIM_RED, 0.8)
		"shockwave":
			Shockwave.spawn(_fx_root, p, GRINCH_PURPLE, 0.8)
		"snow_burst":
			SnowBurst.spawn(_fx_root, p + Vector3(0, 0.3, 0), Color(1.0, 0.85, 0.4), 1.0)


func _spawn_persistent(only: int) -> void:
	# beam: a dummy fires an eye laser that sweeps the ground and leaves scorch marks
	if only < 0 or NAMES[only] == "beam":
		var bx: float = _slot_x("beam")
		_beam_slot = bx
		_dummy(Vector3(bx - 2.2, 0, 0), Color(0.75, 0.2, 0.2))
		_beam = Beam.spawn(_fx_root, Vector3(bx - 2.0, 1.65, 0.2), Vector3(bx + 2.0, 0.0, 0.5), SANTA_RED, 1.0)
		_persistent.append(_beam)
	if only < 0 or NAMES[only] == "trail":
		_orbit_center = _slot_pos("trail") + Vector3(0, 1.4, 0)
		_orbiter = _projectile(SANTA_GOLD)
		_fx_root.add_child(_orbiter)
		_orbiter.global_position = _orbit_center + Vector3(1.8, 0, 0)
		var tr: ProjectileTrail = ProjectileTrail.attach(_orbiter, SANTA_GOLD, 0.3, 0.35, _fx_root)
		_persistent.append(_orbiter)
		_persistent.append(tr)
	if only < 0 or NAMES[only] == "aura":
		var d: Node3D = _dummy(_slot_pos("aura"), Color(0.25, 0.3, 0.25))
		var au: Aura = Aura.attach(d, JENSEN_GREEN, 1.0, -1.0, _fx_root)
		_persistent.append(au)
	for n: String in ["hit_small", "hit_large"]:
		if only < 0:
			_dummy(_slot_pos(n) + Vector3(0.9, 0, 0), Color(0.3, 0.45, 0.8))


func _spawn_variants_persistent() -> void:
	if _args.has("vfx-focus"):
		return
	var d: Node3D = _dummy(_slot_pos("aura", -9.0), Color(0.3, 0.3, 0.35))
	Aura.attach(d, FROSTY_ICE, 1.0, -1.0, _fx_root)
	var d2: Node3D = _dummy(_slot_pos("beam", -9.0) + Vector3(-2.2, 0, 0), Color(0.6, 0.35, 0.2))
	Beam.spawn(_fx_root, _slot_pos("beam", -9.0) + Vector3(-2.0, 1.4, 0.2), _slot_pos("beam", -9.0) + Vector3(2.5, 0.0, 0.0), Color(1.0, 0.25, 0.1), 0.7)
	var orb: Node3D = _projectile(JENSEN_GREEN)
	_fx_root.add_child(orb)
	orb.global_position = _slot_pos("trail", -9.0) + Vector3(0, 1.4, 0)
	orb.set_meta(&"orbit", _slot_pos("trail", -9.0) + Vector3(0, 1.4, 0))
	ProjectileTrail.attach(orb, JENSEN_GREEN, 0.25, 0.3, _fx_root)
	if d2 == null:
		pass


func _update_persistent(delta: float) -> void:
	if is_instance_valid(_beam):
		var sweep: float = sin(_clock * 1.3)
		var to := Vector3(_beam_slot + 1.6 + sweep * 0.9, 0.0, 0.4 + cos(_clock * 1.3) * 1.2)
		_beam.set_points(Vector3(_beam_slot - 2.0, 1.65, 0.2), to, Vector3.UP)
		_decal_timer -= delta
		if _decal_timer <= 0.0:
			_decal_timer = 0.12
			var dc: ImpactDecal = ImpactDecal.spawn(_fx_root, to, Vector3.UP, ImpactDecal.Kind.SCORCH, SANTA_RED, 0.35)
			dc.hold_time = 1.5
			dc.fade_time = 1.0
	if is_instance_valid(_orbiter):
		var a: float = _clock * 5.0
		_orbiter.global_position = _orbit_center + Vector3(cos(a) * 2.2, sin(a * 2.0) * 0.5, sin(a) * 1.4)
	for c: Node in _fx_root.get_children():
		if c.has_meta(&"orbit"):
			var o: Vector3 = c.get_meta(&"orbit")
			var b: float = _clock * 4.0
			(c as Node3D).global_position = o + Vector3(cos(b) * 1.6, 0.3 * sin(b * 3.0), sin(b) * 1.6)


func _dummy(pos: Vector3, col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.32
	cap.height = 1.8
	mi.mesh = cap
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.6
	m.rim_enabled = true
	m.rim = 0.6
	mi.material_override = m
	mi.position = Vector3(0, 0.9, 0)
	var root := Node3D.new()
	root.add_child(mi)
	add_child(root)
	root.global_position = pos
	return root


func _projectile(col: Color) -> Node3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 4.0
	mi.material_override = m
	return mi


# ------------------------------------------------------------------ world

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.48, 0.68)
	env.ambient_light_energy = 0.55
	match String(_args.get("vfx-tonemap", "aces")):
		"agx":
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
		"filmic":
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		_:
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.glow_enabled = true
	env.glow_normalized = false
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 1.5
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.set_glow_level(0, 0.0)
	env.set_glow_level(1, 0.6)
	env.set_glow_level(2, 0.8)
	env.set_glow_level(3, 1.0)
	env.set_glow_level(4, 0.7)
	env.set_glow_level(5, 0.4)
	env.set_glow_level(6, 0.0)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.7, 0.78, 1.0)
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)
	# snowy ground with faint tiles so screen distortion is readable
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y: int in 64:
		for x: int in 64:
			var t: bool = ((x / 32) + (y / 32)) % 2 == 0
			var v: float = 0.55 if t else 0.52
			var line: bool = x % 32 == 0 or y % 32 == 0
			if line:
				v = 0.45
			img.set_pixel(x, y, Color(v * 0.95, v * 0.98, v * 1.03))
	img.generate_mipmaps()
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(img)
	gm.uv1_scale = Vector3(70, 35, 1)
	gm.roughness = 0.85
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(140, 70)
	ground.mesh = pm
	ground.material_override = gm
	add_child(ground)
	# a row of dark "buildings" behind, for distortion and light context
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.16, 0.17, 0.22)
	for i: int in 14:
		var b := MeshInstance3D.new()
		var bx := BoxMesh.new()
		var h: float = 6.0 + float((i * 7) % 5) * 2.5
		bx.size = Vector3(7.5, h, 4.0)
		b.mesh = bx
		b.material_override = bm
		b.position = Vector3(-48.0 + float(i) * 7.6, h * 0.5, -22.0)
		add_child(b)
	for n: String in NAMES:
		var l := Label3D.new()
		l.text = n
		l.font_size = 64
		l.pixel_size = 0.008
		l.outline_size = 12
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.modulate = Color(0.85, 0.9, 1.0)
		l.position = _slot_pos(n, 3.2) + Vector3(0, 0.3, 0)
		add_child(l)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	add_child(_cam)
	_cam.current = true


func _overview_camera() -> void:
	_cam.look_at_from_position(Vector3(0, 19, 31), Vector3(0, 0, -4), Vector3.UP)


func _focus(n: String) -> void:
	var p: Vector3 = _slot_pos(n)
	var dist: float = 9.0
	var h: float = 2.6
	if n == "explosion" or n == "shockwave":
		dist = 13.0
		h = 5.0
	elif n == "trail":
		dist = 6.5
		h = 5.0
	elif n == "decals":
		dist = 6.0
		h = 4.5
	_cam.look_at_from_position(p + Vector3(0, h, dist), p + Vector3(0, 1.2 if n != "decals" else 0.0, 0), Vector3.UP)


# ------------------------------------------------------------------ shots

func _shot_after(t: float, path: String) -> void:
	while _clock < t:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_save(path)
	get_tree().quit()


func _run_sheet() -> void:
	var dir: String = _resolve(String(_args["vfx-sheet"]))
	DirAccess.make_dir_recursive_absolute(dir)
	var names: PackedStringArray = NAMES
	if _args.has("vfx-only"):
		names = String(_args["vfx-only"]).split(",")
	var times: PackedFloat32Array = []
	for s: String in String(_args.get("vfx-times", "0.05,0.2,0.5")).split(","):
		times.append(float(s))
	# warm-up frames (shader compiles)
	for i: int in 6:
		await get_tree().process_frame
	for n: String in names:
		for c: Node in _fx_root.get_children():
			c.queue_free()
		for c: Node in get_children():
			if c is Node3D and c.get_child_count() == 1 and c.get_child(0) is MeshInstance3D and c != _fx_root:
				c.queue_free()  # dummies
		_beam = null
		_orbiter = null
		await get_tree().process_frame
		_focus(n)
		var t0: float = _clock
		if BEST_T.has(n):
			_spawn_one_shot(n)
			if n.begins_with("hit"):
				_dummy(_slot_pos(n) + Vector3(0.9, 0, 0), Color(0.3, 0.45, 0.8))
		else:
			_spawn_persistent(NAMES.find(n))
		for tm: float in times:
			while _clock - t0 < tm:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			_save(dir.path_join("%s_%03d.png" % [n, roundi(tm * 1000.0)]))
	get_tree().quit()


## --vfx-selftest: spawns every effect, exercises CameraShake + Hitstop, checks self-freeing.
func _selftest() -> void:
	_overview_camera()
	var ok: bool = true
	var d: Node3D = _dummy(Vector3.ZERO, Color.GRAY)
	var p := GPUParticles3D.new()
	d.add_child(p)
	var cam_h0: float = _cam.h_offset
	HitSpark.spawn(_fx_root, Vector3(0, 1, 0))
	HitSpark.spawn(_fx_root, Vector3(0, 1, 0), Color.RED, 1.0, true, Vector3.RIGHT)
	Explosion.spawn(_fx_root, Vector3.ZERO)
	Shockwave.spawn(_fx_root, Vector3.ZERO)
	SnowBurst.spawn(_fx_root, Vector3.ZERO)
	ImpactDecal.spawn(_fx_root, Vector3.ZERO).hold_time = 0.5
	var b: Beam = Beam.spawn(_fx_root, Vector3(0, 2, 0), Vector3(3, 0, 0), Color.RED, 1.0, 0.5)
	var orb: Node3D = _projectile(Color.YELLOW)
	_fx_root.add_child(orb)
	ProjectileTrail.attach(orb, Color.YELLOW, 0.3, 0.3, _fx_root)
	var au: Aura = Aura.attach(d, Color.GREEN, 1.0, 0.6, _fx_root)
	CameraShake.intensity = 1.0
	CameraShake.add(0.8)
	var frozen_nodes: Array[Node] = [d]
	Hitstop.freeze(frozen_nodes, 80)
	var frozen: bool = p.speed_scale == 0.0
	Hitstop.freeze_global(80)
	var slowed: bool = Engine.time_scale < 0.5
	print("[vfx] selftest: spawned %d nodes, hitstop node=%s global=%s" % [_fx_root.get_child_count(), frozen, slowed])
	ok = ok and frozen and slowed
	var max_off: float = 0.0
	for i: int in 20:
		orb.global_position += Vector3(0.2, 0, 0)
		await get_tree().process_frame
		max_off = maxf(max_off, absf(_cam.h_offset - cam_h0) + absf(_cam.v_offset))
	var shaken: bool = max_off > 0.001
	orb.queue_free()
	await get_tree().create_timer(0.3, true, false, true).timeout
	print("[vfx] selftest: shake moved camera=%s, time_scale=%.2f, particles speed=%.1f" % [shaken, Engine.time_scale, p.speed_scale])
	ok = ok and shaken and Engine.time_scale > 0.99 and p.speed_scale == 1.0
	await get_tree().create_timer(3.5, true, false, true).timeout
	var left: int = _fx_root.get_child_count()
	print("[vfx] selftest: nodes left after 3.8 s = %d (beam valid=%s aura valid=%s)" % [left, is_instance_valid(b), is_instance_valid(au)])
	ok = ok and left == 0
	print("[vfx] selftest ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func _resolve(p: String) -> String:
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://").path_join(p).simplify_path()


func _save(path: String) -> void:
	var out: String = _resolve(path)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png(out)
	print("[vfx] shot saved: ", out, " t=", snappedf(_clock, 0.01))
