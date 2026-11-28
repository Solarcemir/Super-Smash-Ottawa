class_name CameraShake
extends Node
## Trauma-based screen shake (shake = trauma^2, trauma decays linearly). Local visual only.
##   CameraShake.add(0.3)                       # from anywhere: hit = 0.15-0.3, explosion = 0.5-0.8
##   CameraShake.add_at(0.6, blast_pos, 30.0)   # attenuated by the camera's distance to the event
##   CameraShake.set_camera(cam)                # optional: the ActionCamera can register itself
## The shaker attaches itself as a child of the active Camera3D and moves it through h_offset /
## v_offset plus a tiny roll applied on top of whatever the camera controller set, so it never fights
## the controller. Keeps running (in real time) during hitstop.

## Settings: 0 disables shake (accessibility), 1 = default.
static var intensity: float = 1.0

static var _inst: CameraShake = null
static var _camera_override: Camera3D = null

@export var max_offset: float = 0.3     ## metres at trauma 1
@export var max_roll_deg: float = 1.6   ## degrees at trauma 1
@export var decay: float = 1.3          ## trauma per second
@export var frequency: float = 22.0

var trauma: float = 0.0
var _cam: Camera3D
var _noise: FastNoiseLite
var _time: float = 0.0
var _applied: Vector2 = Vector2.ZERO
var _applied_roll: float = 0.0
var _last_basis: Basis = Basis()


static func add(amount: float) -> void:
	if intensity <= 0.0 or amount <= 0.0:
		return
	var s: CameraShake = _shaker()
	if s != null:
		s.trauma = clampf(s.trauma + amount, 0.0, 1.0)


static func add_at(amount: float, world_pos: Vector3, radius: float = 30.0) -> void:
	var cam: Camera3D = find_active_camera()
	if cam == null:
		return
	var d: float = cam.global_position.distance_to(world_pos)
	add(amount * clampf(1.0 - d / maxf(radius, 0.1), 0.0, 1.0))


static func set_camera(cam: Camera3D) -> void:
	_camera_override = cam


static func find_active_camera() -> Camera3D:
	if is_instance_valid(_camera_override) and _camera_override.is_inside_tree():
		return _camera_override
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	# the game renders through the Feed SubViewport (signal/feed.gd)
	for n: Node in tree.get_nodes_in_group("feed_viewport"):
		var vp := n as Viewport
		if vp != null and vp.get_camera_3d() != null:
			return vp.get_camera_3d()
	return tree.root.get_camera_3d()


static func _shaker() -> CameraShake:
	var cam: Camera3D = find_active_camera()
	if cam == null:
		return null
	if is_instance_valid(_inst) and _inst._cam == cam:
		return _inst
	if is_instance_valid(_inst):
		_inst.queue_free()
	_inst = CameraShake.new()
	_inst.name = "CameraShake"
	_inst._cam = cam
	cam.add_child(_inst)
	return _inst


func _ready() -> void:
	_noise = FastNoiseLite.new()
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = randi()
	process_priority = 1000  # after the camera controller


func _process(delta: float) -> void:
	if _cam == null:
		return
	var real_dt: float = delta / maxf(Engine.time_scale, 0.001)
	_time += real_dt
	trauma = maxf(trauma - decay * real_dt, 0.0)
	var k: float = trauma * trauma * intensity
	var off := Vector2(_noise.get_noise_2d(_time * frequency, 0.0), _noise.get_noise_2d(0.0, _time * frequency)) * max_offset * k
	var roll: float = deg_to_rad(max_roll_deg) * k * _noise.get_noise_2d(_time * frequency, 50.0)
	# apply as a delta so a controller writing h/v_offset or the transform is preserved
	_cam.h_offset += off.x - _applied.x
	_cam.v_offset += off.y - _applied.y
	# roll: if the controller rewrote the transform since our last frame, our old roll is gone
	if _cam.basis.is_equal_approx(_last_basis):
		_cam.rotate_object_local(Vector3.BACK, roll - _applied_roll)
	else:
		_cam.rotate_object_local(Vector3.BACK, roll)
	_last_basis = _cam.basis
	_applied = off
	_applied_roll = roll


func _exit_tree() -> void:
	if _cam != null and is_instance_valid(_cam):
		_cam.h_offset -= _applied.x
		_cam.v_offset -= _applied.y
		if _cam.basis.is_equal_approx(_last_basis):
			_cam.rotate_object_local(Vector3.BACK, -_applied_roll)
	_applied = Vector2.ZERO
	_applied_roll = 0.0
