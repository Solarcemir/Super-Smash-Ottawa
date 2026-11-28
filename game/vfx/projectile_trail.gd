class_name ProjectileTrail
extends VfxEffect
## Ribbon trail that follows a moving node (projectile, dashing fighter, thrown present):
## camera-facing tapered ribbon with a white-hot centre line, a glowing head and sparkles shed along
## the path. When the target is freed (or stop() is called) the trail stops growing, fades its tail
## and frees itself. The ribbon is rebuilt in a preallocated ring buffer (no per-frame allocations).

const DEFAULT_COLOR := Color(1.0, 0.8, 0.3)
const SCENE_PATH := "res://vfx/projectile_trail.tscn"
const MAX_POINTS := 32

static var _scene: PackedScene
static var _pm_sparkle: ParticleProcessMaterial

var target: Node3D
var width: float = 0.35
var trail_time: float = 0.3   # seconds of history shown
var with_sparkles: bool = true

var _pts: PackedVector3Array = PackedVector3Array()
var _times: PackedFloat32Array = PackedFloat32Array()
var _head: int = 0
var _count: int = 0
var _mesh: ImmediateMesh
var _mi: MeshInstance3D
var _head_glow: MeshInstance3D
var _sparkles: GPUParticles3D
var _stopped: bool = false
var _stop_t: float = 0.0
var _last: Vector3 = Vector3.ZERO


static func attach(p_target: Node3D, p_color: Color = DEFAULT_COLOR, p_width: float = 0.35,
		p_trail_time: float = 0.3, parent: Node = null) -> ProjectileTrail:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as ProjectileTrail
	fx.target = p_target
	fx.width = p_width
	fx.trail_time = p_trail_time
	var host: Node = parent if parent != null else p_target.get_parent()
	VfxEffect._place(fx, host, p_target.global_position, p_color, p_width / 0.35)
	return fx


static func _res() -> void:
	if _pm_sparkle != null:
		return
	_pm_sparkle = ParticleProcessMaterial.new()
	_pm_sparkle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_pm_sparkle.emission_sphere_radius = 0.12
	_pm_sparkle.direction = Vector3(0, 1, 0)
	_pm_sparkle.spread = 180.0
	_pm_sparkle.initial_velocity_min = 0.3
	_pm_sparkle.initial_velocity_max = 1.5
	_pm_sparkle.gravity = Vector3(0, -1.5, 0)
	_pm_sparkle.angle_min = -45.0
	_pm_sparkle.angle_max = 45.0
	_pm_sparkle.scale_min = 0.12
	_pm_sparkle.scale_max = 0.3
	_pm_sparkle.scale_curve = Vfx.curve(PackedVector2Array([Vector2(0, 1), Vector2(1, 0)]))


## Stop following; the trail fades out and frees itself.
func stop() -> void:
	if not _stopped:
		_stopped = true
		_stop_t = _t
		if _sparkles != null:
			_sparkles.emitting = false
		if _head_glow != null:
			_head_glow.visible = false


func _build() -> void:
	_res()
	looping = true
	_pts.resize(MAX_POINTS)
	_times.resize(MAX_POINTS)
	_mesh = ImmediateMesh.new()
	_mi = MeshInstance3D.new()
	_mi.mesh = _mesh
	_mi.material_override = Vfx.shader_mat("trail", Vfx.SH_TRAIL, {"energy": 1.7, "flow_speed": 3.0})
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.extra_cull_margin = 16384.0
	add_child(_mi)
	_mi.set_instance_shader_parameter("tint", color)
	_head_glow = Vfx.sprite(self, Vfx.quad(1, 1), Vfx.add_mat(Vfx.Shape.GLOW, Vfx.Bill.CAMERA, 2.0, 0.7), color)
	_head_glow.scale = Vector3.ONE * (width * 3.0)
	if with_sparkles:
		var holder := Node3D.new()
		add_child(holder)
		_sparkles = Vfx.particles(holder, _pm_sparkle, Vfx.quad(1, 1),
				Vfx.add_mat(Vfx.Shape.GLINT, Vfx.Bill.CAMERA, 3.5, 0.8), 24, 0.5, color, fx_scale, 0.0, false)
	_last = global_position
	_push(_last)


func _push(p: Vector3) -> void:
	_head = (_head + 1) % MAX_POINTS
	_pts[_head] = p
	_times[_head] = _t
	_count = mini(_count + 1, MAX_POINTS)


func _tick(t: float, _delta: float) -> void:
	if not _stopped:
		if not is_instance_valid(target) or not target.is_inside_tree():
			stop()
		else:
			var p: Vector3 = target.global_position
			# only the children move; this node stays at the origin of the first point
			if p.distance_squared_to(_last) > 0.0025 or _count < 2:
				_push(p)
				_last = p
			else:
				_pts[_head] = p
				_times[_head] = t
			_head_glow.global_position = p
			if _sparkles != null:
				(_sparkles.get_parent() as Node3D).global_position = p
	# drop expired points from the tail
	while _count > 1 and t - _times[(_head - _count + 1 + MAX_POINTS) % MAX_POINTS] > trail_time:
		_count -= 1
	if _stopped and (t - _stop_t > trail_time + 0.6 or _count <= 1) and t - _stop_t > 0.55:
		queue_free()
		return
	_rebuild(t)


func _rebuild(t: float) -> void:
	_mesh.clear_surfaces()
	if _count < 2:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_pos: Vector3 = cam.global_position if cam != null else Vector3(0, 100, 0)
	var origin: Vector3 = global_position
	var fade: float = 1.0
	if _stopped:
		fade = clampf(1.0 - (t - _stop_t) / 0.35, 0.0, 1.0)
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var n: int = _count
	for i: int in n:
		var idx: int = (_head - i + MAX_POINTS) % MAX_POINTS
		var p: Vector3 = _pts[idx]
		var nb: Vector3 = _pts[(idx - 1 + MAX_POINTS) % MAX_POINTS] if i < n - 1 else _pts[(idx + 1) % MAX_POINTS]
		var seg: Vector3 = (nb - p) if i < n - 1 else (p - nb)
		var side: Vector3 = seg.cross(cam_pos - p)
		if side.length_squared() < 1e-8:
			side = Vector3.UP
		side = side.normalized() * width
		var u: float = clampf((t - _times[idx]) / trail_time, 0.0, 1.0)
		if i == n - 1:
			u = 1.0
		var col := Color(1, 1, 1, fade)
		_mesh.surface_set_color(col)
		_mesh.surface_set_uv(Vector2(u, 0.0))
		_mesh.surface_add_vertex(p - origin + side)
		_mesh.surface_set_color(col)
		_mesh.surface_set_uv(Vector2(u, 1.0))
		_mesh.surface_add_vertex(p - origin - side)
	_mesh.surface_end()
