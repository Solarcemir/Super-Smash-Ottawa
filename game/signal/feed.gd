extends Control
## Analog FPV feed: hosts the 3D world in a low-res SubViewport and shows it through the VTX shader.
## OSD is drawn inside the SubViewport so it degrades together with the signal.

const SignalModelScript := preload("res://signal/signal_model.gd")
const OsdScript := preload("res://signal/osd.gd")

@export var profile: FeedProfile
## >= 0 overrides the computed signal quality (0 = lost, 1 = perfect).
var forced_signal: float = -1.0
var signal_quality: float = 1.0
var rig: Node3D

@onready var _vp: SubViewport = $Viewport
@onready var _screen: TextureRect = $Screen
@onready var _world: Node3D = $Viewport/World

var _model = SignalModelScript.new()
var _antenna: Node3D
var _mat: ShaderMaterial
var _osd_vp: SubViewport
var _osd: Control
var _profile_forced := false
var _sun: DirectionalLight3D
## Quality overrides from core/quality.gd (<= 0 / -1 = keep the profile's value).
var _q_scale := -1.0
var _q_lod := -1.0
var _q_aniso := -1


## Dynamic resolution (ultra): steer the 3D render scale so the GPU time of the 3D view stays near
## the target, i.e. use all the GPU headroom without dropping below 60 fps.
var _dyn := false
var _dyn_target_ms := 11.0
var dyn_min_scale := 0.75  ## below this FSR2 turns foliage to mush (was 0.5)
var _dyn_clock := 0.0
var _over_count := 0
## Called when dynamic resolution can't hold the budget; main uses it to step quality down.
var overbudget_callback: Callable


func set_quality(render_scale: float, lod_threshold: float, aniso: int, dynamic := false) -> void:
	_q_scale = render_scale
	_q_lod = lod_threshold
	_q_aniso = aniso
	_dyn = dynamic
	RenderingServer.viewport_set_measure_render_time(_vp.get_viewport_rid(), true)
	_apply_quality()


func _update_dynamic_res(delta: float) -> void:
	if not _dyn or not profile.use_upscaler:
		return
	_dyn_clock += delta
	if _dyn_clock < 0.5:
		return
	_dyn_clock = 0.0
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(_vp.get_viewport_rid())
	if gpu_ms <= 0.0:
		return
	var s := _vp.scaling_3d_scale
	# Already at the lowest scale and still over budget: the scene itself is too heavy for this
	# preset (e.g. dense forest at ultra). Ask main to step the quality down, once.
	if s <= dyn_min_scale + 0.001 and gpu_ms > _dyn_target_ms * 1.15:
		_over_count += 1
		if _over_count >= 3 and overbudget_callback.is_valid():
			_dyn = false
			overbudget_callback.call()
			return
	else:
		_over_count = 0
	if gpu_ms > _dyn_target_ms:
		s -= 0.05
	elif gpu_ms < _dyn_target_ms * 0.65:
		s += 0.05  # wide hysteresis: avoid oscillating (each change reallocates buffers)
	s = clampf(s, dyn_min_scale, 1.0)
	if not is_equal_approx(s, _vp.scaling_3d_scale):
		_vp.scaling_3d_scale = s
		_q_scale = s


func _apply_quality() -> void:
	if _q_scale > 0.0 and profile.use_upscaler:
		_vp.scaling_3d_scale = maxf(_q_scale, dyn_min_scale) if _dyn else _q_scale
	_vp.fsr_sharpness = 0.0  # 0 = sharpest (default 0.2)
	if _q_lod > 0.0:
		_vp.mesh_lod_threshold = _q_lod
	if _q_aniso >= 0:
		_vp.anisotropic_filtering_level = _q_aniso
## Real-world origin of the level (lat, lon in degrees) for GPS readouts; set by main for real cities.
var geo_origin := Vector2.ZERO
var geo_valid := false
var _hold_left := 0
var _last_cam: Camera3D
var _cam_clock := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profile="):
			var path := "res://signal/profiles/%s.tres" % a.substr(10)
			if ResourceLoader.exists(path):
				profile = load(path)
				_profile_forced = true
	if profile == null:
		profile = load("res://signal/profiles/vtx_analog.tres")
	_mat = _screen.material as ShaderMaterial
	_screen.texture = _vp.get_texture()
	profile.apply_to_viewport(_vp, Vector2i(get_viewport().get_visible_rect().size))
	profile.apply_to_material(_mat)
	# The OSD gets its own transparent SubViewport. On a real quad the flight controller overlays it
	# after the camera lens, so it must not bend with the fisheye; the shader mixes it in before the
	# transmission stage, so it still jitters and drowns in snow with the signal.
	_osd_vp = SubViewport.new()
	_osd_vp.name = "OsdViewport"
	_osd_vp.size = profile.internal_size  # analog OSD chips draw on a low-res canvas
	_osd_vp.transparent_bg = true
	_osd_vp.disable_3d = true
	_osd_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_osd_vp)
	var layer := CanvasLayer.new()
	layer.layer = 10
	_osd = Control.new()
	_osd.set_script(OsdScript)
	_osd.set("feed", self)
	_osd.set("style", profile.osd_style)
	layer.add_child(_osd)
	_osd_vp.add_child(layer)
	_mat.set_shader_parameter("osd_tex", _osd_vp.get_texture())


## Switch the camera look at runtime (main does this per rig: drone=vtx_analog, walker=bodycam,
## car=dashcam). Ignored when the user forced a profile with --profile=<name>.
func set_profile_name(profile_name: String) -> void:
	if _profile_forced:
		return
	var path := "res://signal/profiles/%s.tres" % profile_name
	if not ResourceLoader.exists(path):
		push_warning("[feed] unknown profile: %s" % profile_name)
		return
	profile = load(path)
	profile.apply_to_viewport(_vp, Vector2i(get_viewport().get_visible_rect().size))
	_apply_quality()
	profile.apply_to_material(_mat)
	_osd_vp.size = profile.internal_size
	_osd.set("style", profile.osd_style)
	_last_cam = null  # re-apply FOV/exposure on the next tick
	_cam_clock = 0.0


func get_world_root() -> Node:
	return _world


func set_tracking(p_rig: Node3D, p_antenna: Node3D) -> void:
	rig = p_rig
	_antenna = p_antenna


func _physics_process(delta: float) -> void:
	_model.update_physics(rig, _antenna, delta)


func _process(delta: float) -> void:
	var target: float = forced_signal if forced_signal >= 0.0 else _model.step(delta)
	if not profile.uses_signal and forced_signal < 0.0:
		signal_quality = 1.0  # local recording: no radio link to lose
	elif forced_signal >= 0.0:
		signal_quality = target
	else:
		# link drops fast, recovers slowly
		var rate := 9.0 if target < signal_quality else 3.0
		signal_quality = lerpf(signal_quality, target, clampf(delta * rate, 0.0, 1.0))
	_mat.set_shader_parameter("signal_q", signal_quality)
	_update_sun()
	_update_dynamic_res(delta)
	_update_hold()
	_cam_clock -= delta
	if _cam_clock <= 0.0:
		_cam_clock = 0.5
		var cam := _vp.get_camera_3d()
		if cam and cam != _last_cam:
			_last_cam = cam
			profile.apply_to_camera(cam)


## Tells the shader where the sun is on screen so it can draw lens flare and veiling glare.
## The shader itself checks that the sun disc is not hidden behind trunks or buildings.
func _update_sun() -> void:
	var cam := _vp.get_camera_3d()
	if _sun == null or not is_instance_valid(_sun):
		var lights := _world.find_children("*", "DirectionalLight3D", true, false)
		_sun = lights[0] as DirectionalLight3D if lights.size() > 0 else null
	if cam == null or _sun == null:
		_mat.set_shader_parameter("sun_in_view", 0.0)
		return
	# A directional light shines along its -Z, so the sun sits along +Z.
	var sun_point := cam.global_position + _sun.global_basis.z * 5000.0
	if cam.is_position_behind(sun_point):
		_mat.set_shader_parameter("sun_in_view", 0.0)
		return
	var uv := cam.unproject_position(sun_point) / Vector2(_vp.size)
	var edge := minf(minf(uv.x, 1.0 - uv.x), minf(uv.y, 1.0 - uv.y))
	_mat.set_shader_parameter("sun_uv", uv)
	_mat.set_shader_parameter("sun_in_view", clampf(edge / 0.06, 0.0, 1.0))
	if Engine.get_frames_drawn() % 60 == 0 and "--debug-sun" in OS.get_cmdline_user_args():
		print("[feed] sun uv=%s in_view=%.2f sun_dir=%s" % [uv, clampf(edge / 0.06, 0.0, 1.0), _sun.global_basis.z])


## Deep drops freeze the picture for a few frames (the receiver keeps showing the last good frame).
## Not rendering the 3D scene on those frames also saves GPU.
func _update_hold() -> void:
	if _hold_left > 0:
		_hold_left -= 1
		if _hold_left == 0:
			_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		return
	if signal_quality < profile.hold_below and Engine.get_frames_drawn() > 30:
		var k := 1.0 - signal_quality / profile.hold_below
		if _rng.randf() < profile.hold_chance * k * k + 0.002 * k:
			_hold_left = _rng.randi_range(3, 10)
			_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
