class_name Beam
extends VfxEffect
## Continuous beam (eye lasers, nose beam): white-hot core cylinder + wide tinted glow with
## scrolling noise, muzzle flare at `from`, impact flare + spark spray at `to`.
## Steer it every frame with set_points(); end it with stop() (or pass a duration > 0).
## The caller does the raycast and damage; this is visuals only.

const DEFAULT_COLOR := Color(1.0, 0.12, 0.1)
const SCENE_PATH := "res://vfx/beam.tscn"
const FADE_IN := 0.08
const FADE_OUT := 0.18

static var _scene: PackedScene
static var _cyl: CylinderMesh
static var _pm_sparks: ParticleProcessMaterial

var from_pos: Vector3 = Vector3.ZERO
var to_pos: Vector3 = Vector3.FORWARD
var width: float = 1.0
var duration: float = 0.0
## Impact normal used to aim the sparks (default: back toward the source).
var impact_normal: Vector3 = Vector3.ZERO
var show_impact: bool = true

var _core: MeshInstance3D
var _glow: MeshInstance3D
var _muzzle: MeshInstance3D
var _muzzle_glow: MeshInstance3D
var _hit: MeshInstance3D
var _hit_star: MeshInstance3D
var _sparks: GPUParticles3D
var _sparks_holder: Node3D
var _light: OmniLight3D
var _stop_t: float = -1.0


static func spawn(parent: Node, p_from: Vector3, p_to: Vector3, p_color: Color = DEFAULT_COLOR,
		p_width: float = 1.0, p_duration: float = 0.0) -> Beam:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as Beam
	fx.from_pos = p_from
	fx.to_pos = p_to
	fx.width = p_width
	fx.duration = p_duration
	VfxEffect._place(fx, parent, Vector3.ZERO, p_color, p_width)
	return fx


static func _res() -> void:
	if _cyl != null:
		return
	_cyl = CylinderMesh.new()
	_cyl.top_radius = 1.0
	_cyl.bottom_radius = 1.0
	_cyl.height = 1.0
	_cyl.radial_segments = 16
	_cyl.rings = 1
	_cyl.cap_top = false
	_cyl.cap_bottom = false
	_pm_sparks = ParticleProcessMaterial.new()
	_pm_sparks.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_sparks.emission_sphere_radius = 0.1
	_pm_sparks.direction = Vector3(0, 1, 0)
	_pm_sparks.spread = 70.0
	_pm_sparks.initial_velocity_min = 5.0
	_pm_sparks.initial_velocity_max = 13.0
	_pm_sparks.damping_min = 6.0
	_pm_sparks.damping_max = 10.0
	_pm_sparks.gravity = Vector3(0, -14, 0)
	_pm_sparks.particle_flag_align_y = true
	_pm_sparks.scale_min = 0.5
	_pm_sparks.scale_max = 1.0
	_pm_sparks.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 1), Vector2(1, 0)]))


## Move the beam (call every frame while steering).
func set_points(p_from: Vector3, p_to: Vector3, p_normal: Vector3 = Vector3.ZERO) -> void:
	from_pos = p_from
	to_pos = p_to
	impact_normal = p_normal
	if is_inside_tree():
		_layout()


## Fade out and free.
func stop() -> void:
	if _stop_t < 0.0:
		_stop_t = _t
		if _sparks != null:
			_sparks.emitting = false


func _build() -> void:
	_res()
	looping = true
	var c: Color = color
	var w: float = width
	_glow = Vfx.sprite(self, _cyl, Vfx.shader_mat("beam_glow", Vfx.SH_BEAM, {"energy": 1.1, "falloff": 3.0, "core_amount": 0.0, "noise_amount": 0.8, "flow_speed": 10.0}), c)
	_core = Vfx.sprite(self, _cyl, Vfx.shader_mat("beam_core", Vfx.SH_BEAM, {"energy": 2.6, "falloff": 0.7, "core_amount": 1.0, "noise_amount": 0.5, "flow_speed": 14.0}), c)
	_muzzle_glow = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 2.0, 0.6), c)
	_muzzle_glow.scale = Vector3.ONE * (1.1 * w)
	_muzzle = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.STAR, Vfx.Bill.CAMERA, 3.2, 0.9, 0.0, 6.0), c)
	_muzzle.scale = Vector3.ONE * (0.7 * w)
	if show_impact:
		_hit = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 2.2, 0.6), c)
		_hit_star = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.STAR, Vfx.Bill.CAMERA, 3.2, 0.9, 0.0, 8.0), c)
		_sparks_holder = Node3D.new()
		add_child(_sparks_holder)
		_sparks = Vfx.particles(_sparks_holder, _pm_sparks, Vfx.quad(0.07, 0.7),
				Vfx.add_mat(Vfx.Shape.STREAK, Vfx.Bill.VELOCITY, 3.5, 0.9), 40, 0.4, c, w, 0.0, false)
		_light = Vfx.flash_light(self, c, 3.0, 6.0 * w)
	_layout()
	_tick(0.0, 0.0)


func _layout() -> void:
	var d: Vector3 = to_pos - from_pos
	var length: float = maxf(d.length(), 0.01)
	var y: Vector3 = d / length
	var x: Vector3 = y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z: Vector3 = x.cross(y)
	var mid: Vector3 = (from_pos + to_pos) * 0.5
	var w: float = width
	_core.transform = Transform3D(Basis(x * 0.09 * w, y * length, z * 0.09 * w), mid)
	_glow.transform = Transform3D(Basis(x * 0.32 * w, y * length, z * 0.32 * w), mid)
	_core.set_instance_shader_parameter("beam_length", length)
	_glow.set_instance_shader_parameter("beam_length", length)
	_muzzle.position = from_pos
	_muzzle_glow.position = from_pos
	if _hit != null:
		_hit.position = to_pos
		_hit_star.position = to_pos
		_light.position = to_pos - y * 0.3
		var n: Vector3 = impact_normal if impact_normal.length_squared() > 0.01 else -y
		n = n.normalized()
		var sx: Vector3 = n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
		_sparks_holder.transform = Transform3D(Basis(sx, n, sx.cross(n)), to_pos)


func _tick(t: float, _delta: float) -> void:
	if duration > 0.0 and _stop_t < 0.0 and t >= duration:
		stop()
	var k: float = clampf(t / FADE_IN, 0.0, 1.0)
	if _stop_t >= 0.0:
		k *= clampf(1.0 - (t - _stop_t) / FADE_OUT, 0.0, 1.0)
		if t - _stop_t > maxf(FADE_OUT, 0.45):
			queue_free()
			return
	var flick: float = 0.9 + 0.1 * sin(t * 47.0) * sin(t * 31.0)
	var c: Color = color
	_core.set_instance_shader_parameter("intensity", k * flick)
	_glow.set_instance_shader_parameter("intensity", k * (0.85 + 0.15 * sin(t * 23.0)))
	VfxEffect._set_tint(_muzzle, c, k)
	VfxEffect._set_tint(_muzzle_glow, c, k * flick)
	_muzzle.set_instance_shader_parameter("spin", t * 6.0)
	if _hit != null:
		var w: float = width
		_hit.scale = Vector3.ONE * (1.8 * w * (0.9 + 0.2 * sin(t * 38.0)))
		VfxEffect._set_tint(_hit, c, k)
		_hit_star.scale = Vector3.ONE * (1.2 * w * (0.85 + 0.3 * absf(sin(t * 19.0))))
		_hit_star.set_instance_shader_parameter("spin", -t * 4.0)
		VfxEffect._set_tint(_hit_star, c, k)
		_light.light_energy = 3.0 * k * flick
