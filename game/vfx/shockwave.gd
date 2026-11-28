class_name Shockwave
extends VfxEffect
## Ground slam / stomp shockwave: expanding ground ring with screen-space distortion, a second
## white ring, radial snow-dust puffs, rising flecks and a ground glow. ~1.1 s.
## p_scale 1 = 6 m final radius (Tung Tung's 25 m stun ring: p_scale ~4).

const DEFAULT_COLOR := Color(1.0, 0.55, 0.15)
const SCENE_PATH := "res://vfx/shockwave.tscn"

static var _scene: PackedScene
static var _pm_dust: ParticleProcessMaterial
static var _pm_flecks: ParticleProcessMaterial

var radius: float = 6.0
var with_distortion: bool = true

var _ring: MeshInstance3D
var _ring2: MeshInstance3D
var _glow: MeshInstance3D
var _flash: MeshInstance3D
var _light: OmniLight3D


static func spawn(parent: Node, pos: Vector3, p_color: Color = DEFAULT_COLOR, p_scale: float = 1.0,
		p_distortion: bool = true) -> Shockwave:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as Shockwave
	fx.with_distortion = p_distortion
	VfxEffect._place(fx, parent, pos, p_color, p_scale)
	return fx


static func _res() -> void:
	if _pm_dust != null:
		return
	_pm_dust = ParticleProcessMaterial.new()
	_pm_dust.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_pm_dust.emission_ring_axis = Vector3(0, 1, 0)
	_pm_dust.emission_ring_radius = 0.8
	_pm_dust.emission_ring_inner_radius = 0.6
	_pm_dust.emission_ring_height = 0.1
	_pm_dust.direction = Vector3(0, 1, 0)
	_pm_dust.spread = 20.0
	_pm_dust.initial_velocity_min = 0.5
	_pm_dust.initial_velocity_max = 2.0
	_pm_dust.radial_velocity_min = 8.0
	_pm_dust.radial_velocity_max = 11.0
	_pm_dust.damping_min = 8.0
	_pm_dust.damping_max = 11.0
	_pm_dust.gravity = Vector3(0, -1.0, 0)
	_pm_dust.angle_min = -180.0
	_pm_dust.angle_max = 180.0
	_pm_dust.scale_min = 1.3
	_pm_dust.scale_max = 2.1
	_pm_dust.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.4), Vector2(0.3, 1.0), Vector2(1, 1.3)]))
	_pm_dust.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)]),
			PackedFloat32Array([0.0, 0.08, 0.5, 1.0]))
	_pm_flecks = ParticleProcessMaterial.new()
	_pm_flecks.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_pm_flecks.emission_ring_axis = Vector3(0, 1, 0)
	_pm_flecks.emission_ring_radius = 1.2
	_pm_flecks.emission_ring_inner_radius = 0.3
	_pm_flecks.emission_ring_height = 0.1
	_pm_flecks.direction = Vector3(0, 1, 0)
	_pm_flecks.spread = 25.0
	_pm_flecks.initial_velocity_min = 5.0
	_pm_flecks.initial_velocity_max = 11.0
	_pm_flecks.radial_velocity_min = 2.0
	_pm_flecks.radial_velocity_max = 5.0
	_pm_flecks.damping_min = 3.0
	_pm_flecks.damping_max = 5.0
	_pm_flecks.gravity = Vector3(0, -6, 0)
	_pm_flecks.particle_flag_align_y = true
	_pm_flecks.scale_min = 0.7
	_pm_flecks.scale_max = 1.3
	_pm_flecks.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 1), Vector2(1, 0)]))
	_pm_flecks.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)]), PackedFloat32Array([0.6, 1.0]))


func _build() -> void:
	_res()
	lifetime = 1.2
	var s: float = fx_scale
	var c: Color = color
	var R: float = radius * s
	_ring = Vfx.sprite(self, Vfx.plane(2.0), Vfx.ring_mat(false, 0.08, 0.05 if with_distortion else 0.0, 3.5, 0.3), c)
	_ring.scale = Vector3.ONE * R
	_ring.position.y = 0.06
	_ring2 = Vfx.sprite(self, Vfx.plane(2.0), Vfx.ring_mat(false, 0.025, 0.0, 3.0, 0.6), Color(1.0, 0.95, 0.85))
	_ring2.scale = Vector3.ONE * (R * 0.8)
	_ring2.position.y = 0.08
	_glow = Vfx.sprite(self, Vfx.plane(2.0), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.NONE, 1.8 * Vfx.flash_scale, 0.4), c)
	_glow.position.y = 0.04
	_flash = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.STAR, Vfx.Bill.CAMERA, 3.0 * Vfx.flash_scale, 0.85, 0.0, 10.0), c)
	_flash.position.y = 0.5 * s
	_flash.set_instance_shader_parameter("spin", randf() * TAU)
	_light = Vfx.flash_light(self, c, 6.0, R * 1.2)
	_light.position.y = 1.0 * s
	var dust: GPUParticles3D = Vfx.particles(self, _pm_dust, Vfx.quad(1, 1),
			Vfx.mix_mat(0, 1.12, Color(0.62, 0.75, 1.0), 0.45), 28, 0.9, Color(0.95, 0.97, 1.0), s, 1.0)
	dust.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	Vfx.particles(self, _pm_flecks, Vfx.quad(0.1, 1.0), Vfx.add_mat(Vfx.Shape.STREAK, Vfx.Bill.VELOCITY, 3.0, 0.8),
			24, 0.7, c, s, 0.9)
	_tick(0.0, 0.0)


func _tick(t: float, _delta: float) -> void:
	var c: Color = color
	var R: float = radius * fx_scale
	# ring reaches ~90% radius in 0.3 s (ease-out), fades over 0.8 s
	var rt: float = clampf(t / 0.8, 0.0, 1.0)
	_ring.set_instance_shader_parameter("progress", 0.04 + 0.96 * Vfx.ease_out(t / 0.8, 4.0))
	_ring.set_instance_shader_parameter("fade", 1.0 - rt * rt)
	_ring.visible = rt < 1.0
	var r2: float = clampf((t - 0.06) / 0.7, 0.0, 1.0)
	_ring2.set_instance_shader_parameter("progress", 0.03 + 0.97 * Vfx.ease_out(r2, 4.0))
	_ring2.set_instance_shader_parameter("fade", (1.0 - r2) if t > 0.06 else 0.0)
	_ring2.visible = r2 < 1.0
	var ft: float = clampf(t / 0.18, 0.0, 1.0)
	_flash.scale = Vector3.ONE * (R * 0.55 * Vfx.ease_out(t / 0.04, 2.0) * (1.0 - 0.3 * ft))
	VfxEffect._set_tint(_flash, c, 1.0 - ft)
	_flash.visible = ft < 1.0
	_light.light_energy = 6.0 * Vfx.flash_scale * pow(maxf(0.0, 1.0 - t / 0.4), 2.0)
	var gt: float = clampf(t / 0.35, 0.0, 1.0)
	_glow.scale = Vector3.ONE * (R * (0.25 + 0.35 * Vfx.ease_out(gt)))
	VfxEffect._set_tint(_glow, c, (1.0 - gt) * 0.9)
	_glow.visible = gt < 1.0
