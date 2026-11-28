class_name HitSpark
extends VfxEffect
## Anime hit spark: star-burst flash, impact ring, velocity streak sparks (+ shards and a light
## flash when `large`). ~0.45 s. Use on every landed hit; `dir` aims the sparks (e.g. hit normal
## or attacker -> victim), ZERO sprays in all directions.

const DEFAULT_COLOR := Color(1.0, 0.78, 0.25)
const SCENE_PATH := "res://vfx/hit_spark.tscn"

static var _scene: PackedScene
static var _pm_omni: ParticleProcessMaterial
static var _pm_cone: ParticleProcessMaterial
static var _pm_shard: ParticleProcessMaterial

var large: bool = false
var dir: Vector3 = Vector3.ZERO

var _star: MeshInstance3D
var _glow: MeshInstance3D
var _ring: MeshInstance3D
var _ring2: MeshInstance3D
var _light: OmniLight3D
var _spin: float = 0.0


static func spawn(parent: Node, pos: Vector3, p_color: Color = DEFAULT_COLOR, p_scale: float = 1.0,
		p_large: bool = false, p_dir: Vector3 = Vector3.ZERO) -> HitSpark:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as HitSpark
	fx.large = p_large
	fx.dir = p_dir
	VfxEffect._place(fx, parent, pos, p_color, p_scale)
	return fx


static func _res() -> void:
	if _pm_omni != null:
		return
	var sc: CurveTexture = Vfx.curve(PackedVector2Array([Vector2(0, 1), Vector2(0.6, 0.7), Vector2(1, 0)]))
	var rp: GradientTexture1D = Vfx.ramp(PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)]),
			PackedFloat32Array([0.0, 0.6, 1.0]))
	_pm_omni = ParticleProcessMaterial.new()
	_pm_omni.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_omni.emission_sphere_radius = 0.08
	_pm_omni.direction = Vector3(0, 1, 0)
	_pm_omni.spread = 180.0
	_pm_omni.initial_velocity_min = 7.0
	_pm_omni.initial_velocity_max = 16.0
	_pm_omni.damping_min = 18.0
	_pm_omni.damping_max = 26.0
	_pm_omni.gravity = Vector3(0, -6, 0)
	_pm_omni.particle_flag_align_y = true
	_pm_omni.scale_min = 0.5
	_pm_omni.scale_max = 1.1
	_pm_omni.scale_curve = sc
	_pm_omni.color_ramp = rp
	_pm_cone = _pm_omni.duplicate() as ParticleProcessMaterial
	_pm_cone.spread = 50.0
	_pm_cone.initial_velocity_min = 9.0
	_pm_cone.initial_velocity_max = 20.0
	_pm_shard = ParticleProcessMaterial.new()
	_pm_shard.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_shard.emission_sphere_radius = 0.1
	_pm_shard.direction = Vector3(0, 1, 0)
	_pm_shard.spread = 120.0
	_pm_shard.initial_velocity_min = 4.0
	_pm_shard.initial_velocity_max = 9.0
	_pm_shard.damping_min = 3.0
	_pm_shard.damping_max = 6.0
	_pm_shard.gravity = Vector3(0, -14, 0)
	_pm_shard.angle_min = -180.0
	_pm_shard.angle_max = 180.0
	_pm_shard.angular_velocity_min = -720.0
	_pm_shard.angular_velocity_max = 720.0
	_pm_shard.scale_min = 0.6
	_pm_shard.scale_max = 1.2
	_pm_shard.scale_curve = sc
	_pm_shard.color_ramp = rp


func _build() -> void:
	_res()
	var s: float = fx_scale * (1.6 if large else 1.0)
	lifetime = 0.55 if large else 0.42
	var c: Color = color
	_spin = randf() * TAU
	# streak sparks
	var pm: ParticleProcessMaterial = _pm_omni
	var holder: Node3D = self
	if dir.length_squared() > 0.001:
		pm = _pm_cone
		holder = Node3D.new()
		add_child(holder)
		var y: Vector3 = dir.normalized()
		var x: Vector3 = y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		holder.basis = Basis(x, y, x.cross(y))
	Vfx.particles(holder, pm, Vfx.quad(0.09, 0.9), Vfx.add_mat(Vfx.Shape.STREAK, Vfx.Bill.VELOCITY, 3.5, 0.9),
			28 if large else 14, 0.32, c, s, 1.0)
	if large:
		Vfx.particles(self, _pm_shard, Vfx.quad(0.22, 0.22), Vfx.add_mat(Vfx.Shape.SHARD, Vfx.Bill.CAMERA, 3.0, 0.7),
				10, 0.5, c, s, 1.0)
		_light = Vfx.flash_light(self, c, 4.0, 5.0 * s)
	# camera-facing flash layers (drawn on plain quads; animated in _tick)
	_glow = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 1.1 * Vfx.flash_scale, 0.3), c)
	_star = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.STAR, Vfx.Bill.CAMERA, 2.4 * Vfx.flash_scale, 0.8), c)
	_ring = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.RING, Vfx.Bill.CAMERA, 2.6, 0.25), c)
	_star.set_instance_shader_parameter("spin", _spin)
	if large:
		_ring2 = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.RING, Vfx.Bill.CAMERA, 2.5, 0.4), c)
	_tick(0.0, 0.0)


func _tick(t: float, _delta: float) -> void:
	var s: float = fx_scale * (1.6 if large else 1.0)
	var c: Color = color
	# star: pops to full size in 40 ms, then shrinks and fades
	var st: float = clampf(t / 0.2, 0.0, 1.0)
	var pop: float = Vfx.ease_out(t / 0.04, 2.0)
	var star_size: float = 2.4 * s * pop * (1.0 - 0.45 * st)
	_star.scale = Vector3.ONE * maxf(star_size, 0.001)
	_star.set_instance_shader_parameter("spin", _spin + t * 1.5)
	VfxEffect._set_tint(_star, c, 1.0 - st * st)
	_star.visible = st < 1.0
	var gt: float = clampf(t / 0.14, 0.0, 1.0)
	_glow.scale = Vector3.ONE * (1.5 * s * (0.6 + 0.4 * pop))
	VfxEffect._set_tint(_glow, c, (1.0 - gt) * 0.45)
	_glow.visible = gt < 1.0
	var rt: float = clampf((t - 0.03) / 0.24, 0.0, 1.0)
	_ring.scale = Vector3.ONE * (0.6 + 1.4 * Vfx.ease_out(rt)) * s
	_ring.set_instance_shader_parameter("progress", rt)
	VfxEffect._set_tint(_ring, c, 1.0 - rt * rt)
	_ring.visible = rt < 1.0 and t > 0.03
	if _ring2 != null:
		var r2: float = clampf((t - 0.05) / 0.3, 0.0, 1.0)
		_ring2.scale = Vector3.ONE * (0.2 + 2.0 * Vfx.ease_out(r2)) * s
		_ring2.set_instance_shader_parameter("progress", r2)
		VfxEffect._set_tint(_ring2, c, (1.0 - r2) * (1.0 if t > 0.05 else 0.0))
		_ring2.visible = r2 < 1.0
	if _light != null:
		_light.light_energy = 4.0 * Vfx.flash_scale * maxf(0.0, 1.0 - t / 0.15)
