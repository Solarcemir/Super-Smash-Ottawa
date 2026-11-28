class_name Explosion
extends VfxEffect
## Big anime explosion: white flash + light, eroding two-tone fireball, cel-shaded smoke, hot
## debris + embers, ground shockwave ring and an air blast ring with screen distortion. ~2.4 s.
## `color` tints the fire (default warm orange; pass a character aura_color for coloured blasts).
## p_scale 1 = ~3 m fireball radius.

const DEFAULT_COLOR := Color(1.0, 0.62, 0.28)
const SCENE_PATH := "res://vfx/explosion.tscn"

static var _scene: PackedScene
static var _pm_fire: ParticleProcessMaterial
static var _pm_smoke: ParticleProcessMaterial
static var _pm_debris: ParticleProcessMaterial
static var _pm_embers: ParticleProcessMaterial
static var _pm_core: ParticleProcessMaterial

var with_smoke: bool = true

var _flash: MeshInstance3D
var _core: MeshInstance3D
var _ground_ring: MeshInstance3D
var _air_ring: MeshInstance3D
var _light: OmniLight3D
var _center: Node3D
var _smoke_started: bool = false


static func spawn(parent: Node, pos: Vector3, p_color: Color = DEFAULT_COLOR, p_scale: float = 1.0,
		p_smoke: bool = true) -> Explosion:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as Explosion
	fx.with_smoke = p_smoke
	VfxEffect._place(fx, parent, pos, p_color, p_scale)
	return fx


static func _res() -> void:
	if _pm_fire != null:
		return
	_pm_fire = ParticleProcessMaterial.new()
	_pm_fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_fire.emission_sphere_radius = 0.7
	_pm_fire.direction = Vector3(0, 1, 0)
	_pm_fire.spread = 180.0
	_pm_fire.initial_velocity_min = 4.0
	_pm_fire.initial_velocity_max = 9.5
	_pm_fire.damping_min = 5.0
	_pm_fire.damping_max = 8.0
	_pm_fire.gravity = Vector3(0, 2.0, 0)
	_pm_fire.angle_min = -180.0
	_pm_fire.angle_max = 180.0
	_pm_fire.angular_velocity_min = -40.0
	_pm_fire.angular_velocity_max = 40.0
	_pm_fire.scale_min = 3.0
	_pm_fire.scale_max = 4.4
	_pm_fire.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.45), Vector2(0.25, 1.0), Vector2(1, 1.25)]))
	_pm_fire.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 0.95, 1), Color(1, 0.85, 0.5, 1), Color(1, 0.5, 0.22, 1), Color(0.3, 0.17, 0.15, 0.9), Color(0.13, 0.12, 0.13, 0.0)]),
			PackedFloat32Array([0.0, 0.12, 0.38, 0.7, 1.0]))
	_pm_core = _pm_fire.duplicate() as ParticleProcessMaterial
	_pm_core.emission_sphere_radius = 0.4
	_pm_core.initial_velocity_min = 1.0
	_pm_core.initial_velocity_max = 3.0
	_pm_core.scale_min = 1.6
	_pm_core.scale_max = 2.4
	_pm_core.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.7, 0.4, 0.8), Color(1, 0.4, 0.2, 0.0)]),
			PackedFloat32Array([0.0, 0.4, 1.0]))
	_pm_smoke = ParticleProcessMaterial.new()
	_pm_smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_smoke.emission_sphere_radius = 1.0
	_pm_smoke.direction = Vector3(0, 1, 0)
	_pm_smoke.spread = 75.0
	_pm_smoke.initial_velocity_min = 1.5
	_pm_smoke.initial_velocity_max = 4.0
	_pm_smoke.damping_min = 1.2
	_pm_smoke.damping_max = 2.0
	_pm_smoke.gravity = Vector3(0, 1.2, 0)
	_pm_smoke.angle_min = -180.0
	_pm_smoke.angle_max = 180.0
	_pm_smoke.angular_velocity_min = -25.0
	_pm_smoke.angular_velocity_max = 25.0
	_pm_smoke.scale_min = 3.0
	_pm_smoke.scale_max = 4.4
	_pm_smoke.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.5), Vector2(0.4, 1.0), Vector2(1, 1.35)]))
	_pm_smoke.color_ramp = Vfx.ramp(PackedColorArray([Color(1.0, 0.55, 0.3, 0.0), Color(0.7, 0.45, 0.38, 0.9), Color(0.42, 0.4, 0.44, 0.8), Color(0.36, 0.36, 0.4, 0.0)]),
			PackedFloat32Array([0.0, 0.08, 0.35, 1.0]))
	_pm_debris = ParticleProcessMaterial.new()
	_pm_debris.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_debris.emission_sphere_radius = 0.5
	_pm_debris.direction = Vector3(0, 1, 0)
	_pm_debris.spread = 70.0
	_pm_debris.initial_velocity_min = 8.0
	_pm_debris.initial_velocity_max = 16.0
	_pm_debris.damping_min = 0.5
	_pm_debris.damping_max = 1.5
	_pm_debris.gravity = Vector3(0, -22, 0)
	_pm_debris.angle_min = -180.0
	_pm_debris.angle_max = 180.0
	_pm_debris.angular_velocity_min = -900.0
	_pm_debris.angular_velocity_max = 900.0
	_pm_debris.scale_min = 0.6
	_pm_debris.scale_max = 1.3
	_pm_debris.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.6, 0.3, 1), Color(0.5, 0.15, 0.1, 0.0)]),
			PackedFloat32Array([0.0, 0.3, 1.0]))
	_pm_embers = ParticleProcessMaterial.new()
	_pm_embers.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_embers.emission_sphere_radius = 0.6
	_pm_embers.direction = Vector3(0, 1, 0)
	_pm_embers.spread = 180.0
	_pm_embers.initial_velocity_min = 10.0
	_pm_embers.initial_velocity_max = 24.0
	_pm_embers.damping_min = 8.0
	_pm_embers.damping_max = 14.0
	_pm_embers.gravity = Vector3(0, -5, 0)
	_pm_embers.particle_flag_align_y = true
	_pm_embers.scale_min = 0.8
	_pm_embers.scale_max = 1.6
	_pm_embers.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 1), Vector2(1, 0)]))
	_pm_embers.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 0.8, 0.5, 1), Color(1, 0.5, 0.3, 0)]),
			PackedFloat32Array([0.0, 0.4, 1.0]))


func _build() -> void:
	_res()
	lifetime = 2.6
	var s: float = fx_scale
	var c: Color = color
	# everything bursts from ~1 m above the impact point so nothing is swallowed by the ground
	_center = Node3D.new()
	add_child(_center)
	_center.position.y = 1.1 * s
	# opaque cel-shaded fireball (HDR bright, readable on snow and sky) + additive hot core
	var fire: GPUParticles3D = Vfx.particles(_center, _pm_fire, Vfx.quad(1, 1),
			Vfx.mix_mat(0, 2.6, Color(0.85, 0.36, 0.2), 0.9), 18, 1.15, c, s, 0.95)
	fire.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	Vfx.particles(_center, _pm_core, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.FIRE, Vfx.Bill.CAMERA, 2.2, 0.8, 1.0), 8, 0.45, c, s, 1.0)
	Vfx.particles(_center, _pm_embers, Vfx.quad(0.12, 1.2), Vfx.add_mat(Vfx.Shape.STREAK, Vfx.Bill.VELOCITY, 3.5, 0.9), 26, 0.55, c, s, 1.0)
	Vfx.particles(_center, _pm_debris, Vfx.quad(0.3, 0.3), Vfx.add_mat(Vfx.Shape.SHARD, Vfx.Bill.CAMERA, 2.5, 0.6), 16, 1.3, c, s, 1.0)
	_light = Vfx.flash_light(_center, c.lerp(Color.WHITE, 0.3), 12.0, 14.0 * s)
	_flash = Vfx.sprite(_center, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 2.2 * Vfx.flash_scale, 0.7), c)
	_core = Vfx.sprite(_center, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.STAR, Vfx.Bill.CAMERA, 3.5 * Vfx.flash_scale, 0.9, 0.0, 12.0), c)
	_core.set_instance_shader_parameter("spin", randf() * TAU)
	_ground_ring = Vfx.sprite(self, Vfx.plane(2.0), Vfx.ring_mat(false, 0.05, 0.03, 3.0, 0.5), c)
	_ground_ring.position.y = 0.05
	_air_ring = Vfx.sprite(self, Vfx.quad(2, 2), Vfx.ring_mat(true, 0.05, 0.06, 0.35, 0.2), Color.WHITE)
	_air_ring.position.y = 0.8 * s
	_tick(0.0, 0.0)


func _tick(t: float, _delta: float) -> void:
	var s: float = fx_scale
	var c: Color = color
	if with_smoke and not _smoke_started and t >= 0.08:
		_smoke_started = true
		var smoke: GPUParticles3D = Vfx.particles(self, _pm_smoke, Vfx.quad(1, 1),
				Vfx.mix_mat(0, 1.0, Color(0.5, 0.5, 0.62), 0.9), 14, 2.2, Color.WHITE, s, 0.9)
		smoke.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
		smoke.position.y = 1.3 * s
	var ft: float = clampf(t / 0.22, 0.0, 1.0)
	_flash.scale = Vector3.ONE * (5.0 * s * (0.5 + 0.5 * Vfx.ease_out(t / 0.06)))
	VfxEffect._set_tint(_flash, c, (1.0 - ft) * (1.0 - ft))
	_flash.visible = ft < 1.0
	var ct: float = clampf(t / 0.16, 0.0, 1.0)
	_core.scale = Vector3.ONE * (3.8 * s * Vfx.ease_out(t / 0.05, 2.0) * (1.0 - 0.3 * ct))
	VfxEffect._set_tint(_core, c, 1.0 - ct)
	_core.visible = ct < 1.0
	_light.light_energy = 12.0 * Vfx.flash_scale * pow(maxf(0.0, 1.0 - t / 0.6), 2.0)
	var gt: float = clampf(t / 0.55, 0.0, 1.0)
	_ground_ring.scale = Vector3.ONE * (6.5 * s)
	_ground_ring.set_instance_shader_parameter("progress", 0.05 + 0.95 * Vfx.ease_out(gt))
	_ground_ring.set_instance_shader_parameter("fade", 1.0 - gt)
	_ground_ring.visible = gt < 1.0
	var at: float = clampf(t / 0.28, 0.0, 1.0)
	_air_ring.scale = Vector3.ONE * (4.5 * s)
	_air_ring.set_instance_shader_parameter("progress", Vfx.ease_out(at, 2.5))
	_air_ring.set_instance_shader_parameter("fade", 1.0 - at)
	_air_ring.visible = at < 1.0
