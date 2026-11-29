class_name ActionCamera
extends Node3D
## Third-person action camera (T1.2): mouse orbit, wheel zoom, over-the-shoulder offset, collision with
## the city (never clips through buildings), V toggles first person, add_trauma() shakes it on hits.
## Lives next to the fighter (not as a child) and follows its interpolated transform.
## Input arrives through handle_input() (the session forwards events; the feed's SubViewport gets none).

const MIN_DIST := 2.0 * Fighter.BODY_SCALE
const MAX_DIST := 16.0 * Fighter.BODY_SCALE
const SHOULDER := Vector3(0.6, 1.75, 0.0) * Fighter.BODY_SCALE
const HEAD_HEIGHT := 1.6 * Fighter.BODY_SCALE
const SENSITIVITY := 0.0025
const WORLD_STATIC := 1
const AIM_MASK := (1 << 0) | (1 << 2) | (1 << 4)  ## world_static, player, npc

var target: Fighter
var yaw := 0.0
var pitch := deg_to_rad(-14.0)
var distance := 4.8 * 1.3  ## closer than BODY_SCALE so the bigger fighters also read bigger on screen
var first_person := false
var camera: Camera3D

var _dist_smooth := 4.8 * 1.3
var _trauma := 0.0
var _t := 0.0


func _ready() -> void:
	add_to_group("action_camera")  # Fx.shake() finds local cameras through this group
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 4000.0
	add_child(camera)
	camera.make_current()


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(MIN_DIST, distance * 0.88)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(MAX_DIST, distance * 1.13)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * SENSITIVITY
		pitch = clampf(pitch - mm.relative.y * SENSITIVITY, deg_to_rad(-80.0), deg_to_rad(65.0))
	elif event.is_action_pressed("camera_mode"):
		first_person = not first_person


## Screen shake: 0.2 small hit, 0.5 heavy hit, 1.0 ultimate.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)


## Cinematic push-in (ultimates): pull the camera closer by `amount` (0..1) for `duration` seconds.
func push_in(amount := 0.35, duration := 0.7) -> void:
	_push = clampf(amount, 0.0, 0.8)
	_push_left = duration
	_push_total = duration


var _push := 0.0
var _push_left := 0.0
var _push_total := 1.0


## World point under the crosshair (what abilities aim at).
func get_aim_point() -> Vector3:
	var from := camera.global_position
	var to := from - camera.global_basis.z * 400.0
	var q := PhysicsRayQueryParameters3D.create(from, to, AIM_MASK)
	if target:
		q.exclude = [target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else to


func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_t += dt
	var origin := target.get_global_transform_interpolated().origin
	var rot := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var pos: Vector3
	if first_person:
		pos = origin + Vector3.UP * HEAD_HEIGHT
		target.visual.visible = false
	else:
		target.visual.visible = true
		var push_k := 0.0
		if _push_left > 0.0:
			_push_left -= dt
			push_k = _push * sin(PI * clampf(1.0 - _push_left / _push_total, 0.0, 1.0))
		_dist_smooth = lerpf(_dist_smooth, distance * (1.0 - push_k), clampf(dt * 10.0, 0.0, 1.0))
		var pivot := origin + Vector3.UP * SHOULDER.y
		var desired := pivot + rot * Vector3(SHOULDER.x, 0.0, _dist_smooth)
		var q := PhysicsRayQueryParameters3D.create(pivot, desired, WORLD_STATIC)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		pos = (hit.position as Vector3) + (pivot - desired).normalized() * 0.3 if hit else desired
	# Trauma-based shake (squared for a nicer falloff).
	var s := _trauma * _trauma
	var shake_rot := Vector3(sin(_t * 37.0) * 0.03, sin(_t * 41.0 + 1.3) * 0.03, sin(_t * 29.0 + 2.1) * 0.05) * s
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0) + shake_rot), pos)
	_trauma = maxf(_trauma - dt * 1.6, 0.0)
