class_name Aura
extends VfxEffect
## Looping character-coloured power-up aura: flame shell (rim-lit capsule), rising flame wisps,
## sparkles, pulsing ground ring + glow and a coloured light. Starts with a short power-up burst.
## Follows `target` (feet position = target origin) until stop() / duration / target freed.

const DEFAULT_COLOR := Color(1.0, 0.75, 0.2)
const SCENE_PATH := "res://vfx/aura.tscn"

static var _scene: PackedScene
static var _capsule: CapsuleMesh
static var _pm_wisps: ParticleProcessMaterial
static var _pm_sparkle: ParticleProcessMaterial

var target: Node3D
## Character height in metres (shell and emitters fit it).
var height: float = 1.8
var duration: float = -1.0
var with_light: bool = true

var _shell: MeshInstance3D
var _ring: MeshInstance3D
var _glow: MeshInstance3D
var _burst: MeshInstance3D
var _wisps: GPUParticles3D
var _sparkles: GPUParticles3D
var _light: OmniLight3D
var _stop_t: float = -1.0


static func attach(p_target: Node3D, p_color: Color = DEFAULT_COLOR, p_scale: float = 1.0,
		p_duration: float = -1.0, parent: Node = null) -> Aura:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as Aura
	fx.target = p_target
	fx.duration = p_duration
	var host: Node = parent if parent != null else p_target.get_parent()
	VfxEffect._place(fx, host, p_target.global_position, p_color, p_scale)
	return fx


static func _res() -> void:
	if _capsule != null:
		return
	_capsule = CapsuleMesh.new()
	_capsule.radius = 0.5
	_capsule.height = 2.0
	_capsule.radial_segments = 24
	_capsule.rings = 8
	_pm_wisps = ParticleProcessMaterial.new()
	_pm_wisps.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_pm_wisps.emission_ring_axis = Vector3(0, 1, 0)
	_pm_wisps.emission_ring_radius = 0.55
	_pm_wisps.emission_ring_inner_radius = 0.3
	_pm_wisps.emission_ring_height = 1.2
	_pm_wisps.direction = Vector3(0, 1, 0)
	_pm_wisps.spread = 12.0
	_pm_wisps.initial_velocity_min = 2.5
	_pm_wisps.initial_velocity_max = 4.5
	_pm_wisps.gravity = Vector3(0, 4.0, 0)
	_pm_wisps.particle_flag_align_y = true
	_pm_wisps.scale_min = 0.6
	_pm_wisps.scale_max = 1.1
	_pm_wisps.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.2), Vector2(0.3, 1.0), Vector2(1, 0)]))
	_pm_wisps.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)]),
			PackedFloat32Array([0.0, 0.2, 1.0]))
	_pm_sparkle = ParticleProcessMaterial.new()
	_pm_sparkle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_pm_sparkle.emission_box_extents = Vector3(0.7, 0.9, 0.7)
	_pm_sparkle.direction = Vector3(0, 1, 0)
	_pm_sparkle.spread = 20.0
	_pm_sparkle.initial_velocity_min = 0.8
	_pm_sparkle.initial_velocity_max = 2.2
	_pm_sparkle.gravity = Vector3(0, 0.5, 0)
	_pm_sparkle.angle_min = -45.0
	_pm_sparkle.angle_max = 45.0
	_pm_sparkle.scale_min = 0.15
	_pm_sparkle.scale_max = 0.35
	_pm_sparkle.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0), Vector2(0.2, 1.0), Vector2(1, 0)]))


## Fade out and free.
func stop() -> void:
	if _stop_t < 0.0:
		_stop_t = _t
		_wisps.emitting = false
		_sparkles.emitting = false


func _build() -> void:
	_res()
	looping = true
	var s: float = fx_scale
	var c: Color = color
	var h: float = height * s
	_shell = Vfx.sprite(self, _capsule, Vfx.shader_mat("aura", Vfx.SH_AURA, {"energy": 2.2, "rim_power": 2.2, "flame_height": 0.8}), c)
	_shell.scale = Vector3(1.25 * s * height / 1.8, h * 0.5 * 1.08, 1.25 * s * height / 1.8)
	_shell.position.y = h * 0.5
	_ring = Vfx.sprite(self, Vfx.plane(2.0), Vfx.add_mat(Vfx.Shape.RING, Vfx.Bill.NONE, 2.6, 0.5), c)
	_ring.position.y = 0.04
	_glow = Vfx.sprite(self, Vfx.plane(2.0), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.NONE, 1.6, 0.4), c)
	_glow.position.y = 0.03
	_glow.scale = Vector3.ONE * (1.6 * s)
	_burst = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.RING, Vfx.Bill.CAMERA, 3.0, 0.6), c)
	_burst.position.y = h * 0.5
	var holder := Node3D.new()
	add_child(holder)
	holder.position.y = h * 0.4
	_wisps = Vfx.particles(holder, _pm_wisps, Vfx.quad(0.26, 1.5),
			Vfx.add_mat(Vfx.Shape.STREAK, Vfx.Bill.VELOCITY, 2.6, 0.6), 32, 0.7, c, s, 0.0, false, true)
	_sparkles = Vfx.particles(holder, _pm_sparkle, Vfx.quad(1, 1),
			Vfx.add_mat(Vfx.Shape.GLINT, Vfx.Bill.CAMERA, 3.5, 0.8), 14, 1.0, c, s, 0.0, false, false)
	if with_light:
		_light = Vfx.flash_light(self, c, 2.0, 4.5 * s)
		_light.position.y = h * 0.55
	_tick(0.0, 0.0)


func _tick(t: float, _delta: float) -> void:
	if is_instance_valid(target) and target.is_inside_tree():
		global_position = target.global_position
	elif _stop_t < 0.0:
		stop()
	if duration > 0.0 and _stop_t < 0.0 and t >= duration:
		stop()
	var k: float = clampf(t / 0.25, 0.0, 1.0)
	if _stop_t >= 0.0:
		k *= clampf(1.0 - (t - _stop_t) / 0.35, 0.0, 1.0)
		if t - _stop_t > 1.1:
			queue_free()
			return
	var s: float = fx_scale
	var c: Color = color
	var pulse: float = 0.5 + 0.5 * sin(t * 7.0)
	_shell.set_instance_shader_parameter("intensity", k * (0.85 + 0.15 * pulse))
	var rp: float = fmod(t * 1.6, 1.0)
	_ring.scale = Vector3.ONE * ((0.6 + 0.9 * Vfx.ease_out(rp, 2.0)) * s)
	_ring.set_instance_shader_parameter("progress", rp)
	VfxEffect._set_tint(_ring, c, k * (1.0 - rp))
	VfxEffect._set_tint(_glow, c, k * (0.7 + 0.3 * pulse))
	# one-shot power-up burst ring at the start
	var bt: float = clampf(t / 0.35, 0.0, 1.0)
	_burst.scale = Vector3.ONE * ((0.5 + 3.5 * Vfx.ease_out(bt)) * s)
	_burst.set_instance_shader_parameter("progress", bt)
	VfxEffect._set_tint(_burst, c, 1.0 - bt)
	_burst.visible = bt < 1.0
	if _light != null:
		_light.light_energy = (2.0 + 0.6 * pulse + 6.0 * (1.0 - bt)) * k * Vfx.flash_scale
