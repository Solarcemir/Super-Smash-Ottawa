class_name SnowBurst
extends VfxEffect
## Christmas snow puff: cel-shaded snow cloud, flying snow clumps, icy glints, a soft flash and a
## small ground ring. ~1.6 s. Snowball impacts, landings, dashes, Frosty, presents opening.

const DEFAULT_COLOR := Color(0.7, 0.9, 1.0)
const SCENE_PATH := "res://vfx/snow_burst.tscn"

static var _scene: PackedScene
static var _pm_puff: ParticleProcessMaterial
static var _pm_chunk: ParticleProcessMaterial
static var _pm_glint: ParticleProcessMaterial

var _flash: MeshInstance3D
var _ring: MeshInstance3D


static func spawn(parent: Node, pos: Vector3, p_color: Color = DEFAULT_COLOR, p_scale: float = 1.0) -> SnowBurst:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as SnowBurst
	VfxEffect._place(fx, parent, pos, p_color, p_scale)
	return fx


static func _res() -> void:
	if _pm_puff != null:
		return
	_pm_puff = ParticleProcessMaterial.new()
	_pm_puff.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_puff.emission_sphere_radius = 0.35
	_pm_puff.direction = Vector3(0, 1, 0)
	_pm_puff.spread = 100.0
	_pm_puff.initial_velocity_min = 2.0
	_pm_puff.initial_velocity_max = 5.0
	_pm_puff.damping_min = 4.0
	_pm_puff.damping_max = 6.0
	_pm_puff.gravity = Vector3(0, -0.6, 0)
	_pm_puff.angle_min = -180.0
	_pm_puff.angle_max = 180.0
	_pm_puff.angular_velocity_min = -30.0
	_pm_puff.angular_velocity_max = 30.0
	_pm_puff.scale_min = 1.0
	_pm_puff.scale_max = 1.7
	_pm_puff.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.35), Vector2(0.25, 1.0), Vector2(1, 1.25)]))
	_pm_puff.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.95), Color(1, 1, 1, 0)]),
			PackedFloat32Array([0.0, 0.55, 1.0]))
	_pm_chunk = ParticleProcessMaterial.new()
	_pm_chunk.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_chunk.emission_sphere_radius = 0.25
	_pm_chunk.direction = Vector3(0, 1, 0)
	_pm_chunk.spread = 65.0
	_pm_chunk.initial_velocity_min = 4.0
	_pm_chunk.initial_velocity_max = 9.0
	_pm_chunk.gravity = Vector3(0, -16, 0)
	_pm_chunk.scale_min = 0.08
	_pm_chunk.scale_max = 0.2
	_pm_chunk.color_ramp = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)]), PackedFloat32Array([0.75, 1.0]))
	_pm_glint = ParticleProcessMaterial.new()
	_pm_glint.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_glint.emission_sphere_radius = 0.5
	_pm_glint.direction = Vector3(0, 1, 0)
	_pm_glint.spread = 120.0
	_pm_glint.initial_velocity_min = 1.5
	_pm_glint.initial_velocity_max = 4.5
	_pm_glint.damping_min = 2.0
	_pm_glint.damping_max = 3.0
	_pm_glint.gravity = Vector3(0, -1.5, 0)
	_pm_glint.angle_min = -45.0
	_pm_glint.angle_max = 45.0
	_pm_glint.scale_min = 0.35
	_pm_glint.scale_max = 0.7
	_pm_glint.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 0.0), Vector2(0.15, 1.0), Vector2(0.6, 0.7), Vector2(1, 0)]))


func _build() -> void:
	_res()
	lifetime = 1.6
	var s: float = fx_scale
	var c: Color = color
	var puff: GPUParticles3D = Vfx.particles(self, _pm_puff, Vfx.quad(1, 1),
			Vfx.mix_mat(0, 1.12, Color(0.6, 0.74, 1.0), 0.85), 16, 1.2, Color(0.96, 0.98, 1.0), s, 0.95)
	puff.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	Vfx.particles(self, _pm_chunk, Vfx.quad(1, 1), Vfx.mix_mat(1, 1.12, Color(0.62, 0.76, 1.0)), 22, 0.95,
			Color(0.97, 0.99, 1.0), s, 1.0)
	Vfx.particles(self, _pm_glint, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLINT, Vfx.Bill.CAMERA, 4.0, 0.8), 18, 1.0, c, s, 0.9)
	_flash = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 1.6 * Vfx.flash_scale, 0.6), c)
	_ring = Vfx.sprite(self, Vfx.plane(2.0), Vfx.ring_mat(false, 0.06, 0.0, 3.0, 0.5), c)
	_ring.position.y = 0.05
	_ring.scale = Vector3.ONE * (2.2 * s)
	_tick(0.0, 0.0)


func _tick(t: float, _delta: float) -> void:
	var s: float = fx_scale
	var ft: float = clampf(t / 0.15, 0.0, 1.0)
	_flash.scale = Vector3.ONE * (2.4 * s)
	VfxEffect._set_tint(_flash, color, 1.0 - ft)
	_flash.visible = ft < 1.0
	var rt: float = clampf(t / 0.4, 0.0, 1.0)
	_ring.set_instance_shader_parameter("progress", 0.05 + 0.95 * Vfx.ease_out(rt))
	_ring.set_instance_shader_parameter("fade", 1.0 - rt)
	_ring.visible = rt < 1.0
