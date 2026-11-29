extends CharacterBody3D
## First-person walker (bodycam view): capsule r 0.3 / h 1.75, eye at 1.65 m.
## Step-up (curbs, stairs) is done with body_test_motion: if the capsule is blocked by something
## lower than step_height, lift it, move forward, then drop it on top. Camera smooths the pop.
## Rig contract: see CLAUDE.md "Architecture facts". Everything is built in code so the scene is just the root.

@export var walk_speed := 1.6
@export var sprint_speed := 5.5
@export var jump_velocity := 4.3
@export var ground_accel := 16.0
@export var ground_decel := 24.0
@export var air_accel := 3.0
@export var step_height := 0.36           ## m, max obstacle the capsule climbs on its own
@export var max_slope_deg := 45.0
@export var mouse_sens := 0.0022
@export var eye_height := 1.65
@export var bob_scale := 1.0
@export var push_strength := 0.6          ## fraction of the speed difference given to props

const HEIGHT := 1.75
const RADIUS := 0.3

var inp := RigInput.new()
var head: Node3D
var cam: Camera3D

var _yaw_acc := 0.0
var _pitch := 0.0
var _pitch_acc := 0.0
var _bob_phase := 0.0
var _bob_amp := 0.0
var _step_offset := 0.0                   ## camera lag after a step: negative = camera lower than body
var _land_dip := 0.0
var _auto := false
var _path: Path3D
var _t := 0.0
var _agl := 0.0
var _agl_timer := 0.0
var _safe_pos := Vector3.ZERO
var _safe_yaw := 0.0
var _safe_next := Vector3.ZERO
var _safe_timer := 0.0
var _speed_h := 0.0


func _ready() -> void:
	add_to_group("rig")
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.WALKER_MASK
	motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
	floor_max_angle = deg_to_rad(max_slope_deg)
	floor_snap_length = 0.4
	floor_stop_on_slope = true
	max_slides = 6
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	shape.shape = cap
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	head = Node3D.new()
	head.name = "Head"
	head.position.y = eye_height
	add_child(head)
	cam = Camera3D.new()
	cam.name = "Cam"
	cam.fov = 78.0
	cam.near = 0.05
	cam.far = 3000.0
	head.add_child(cam)
	cam.current = true
	_safe_pos = global_position
	_safe_next = global_position
	_safe_yaw = rotation.y


# ---------------------------------------------------------------- public API

func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw_acc -= event.relative.x * mouse_sens
		_pitch_acc -= event.relative.y * mouse_sens
		return true
	if event.is_action_pressed("interact"):
		interact()
		return true
	if event.is_action_pressed("reset_rig"):
		reset_rig()
		return true
	if event.is_action_pressed("toggle_autopilot"):
		if _auto:
			_auto = false
		else:
			var paths := get_tree().get_nodes_in_group("bench_path")
			if _path == null and paths.size() > 0:
				_path = paths[0]
			if _path:
				start_autopilot(_path)
		return true
	return false


## Put the walker on the ground under the path point at t (0..1), facing along the path.
func place_on_path(path: Path3D, t: float) -> void:
	_path = path
	var d := clampf(t, 0.0, 1.0) * path.curve.get_baked_length()
	var pose := RigUtil.path_pose(path, d)
	var p: Vector3 = pose["pos"]
	var ground: Variant = RigUtil.ground_below(self, p)
	if ground != null:
		p = (ground as Vector3) + Vector3.UP * 0.05
	_teleport(p, pose["yaw"] as float)
	_auto = false


func start_autopilot(path: Path3D) -> void:
	_path = path
	_auto = true


## Respawn at the last safe ground position.
func reset_rig() -> void:
	_teleport(_safe_pos + Vector3.UP * 0.05, _safe_yaw)


func set_virtual_input(d: Dictionary) -> void:
	inp.set_virtual(d)


## Ray from the eye; calls interact(self) on the first collider that has it. Returns it or null.
func interact(reach: float = 2.5) -> Object:
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * reach,
		PhysicsLayers.WORLD_STATIC | PhysicsLayers.WORLD_DYNAMIC | PhysicsLayers.VEHICLE | PhysicsLayers.NPC | PhysicsLayers.TRIGGER)
	q.collide_with_areas = true
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	var c := hit.collider as Object
	if c and c.has_method("interact"):
		c.call("interact", self)
		return c
	return null


func get_telemetry() -> Dictionary:
	return {
		"alt_m": _agl,
		"speed_ms": velocity.length(),
		"throttle": clampf(_speed_h / sprint_speed, 0.0, 1.0),
		"flight_time_s": _t,
		"battery_v": clampf(4.2 - _t * 0.0002, 3.3, 4.2),   # bodycam Li-ion cell
		"crashed": false,
		"warning": "",
	}


# ---------------------------------------------------------------- movement

func _teleport(p: Vector3, yaw: float) -> void:
	global_position = p
	rotation = Vector3(0.0, yaw, 0.0)
	velocity = Vector3.ZERO
	_pitch = 0.0
	_step_offset = 0.0
	_safe_pos = p
	_safe_next = p
	_safe_yaw = yaw
	_apply_camera(0.0)
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if _t == 0.0:
		_safe_pos = global_position
		_safe_next = global_position
		_safe_yaw = rotation.y
	_t += dt
	# Look: accumulated mouse deltas (applied here so the body rotates in the physics tick).
	var lk := inp.look()
	rotation.y += _yaw_acc + lk.x * dt
	_pitch = clampf(_pitch + _pitch_acc + lk.y * dt, deg_to_rad(-85.0), deg_to_rad(85.0))
	_yaw_acc = 0.0
	_pitch_acc = 0.0

	var mv := inp.move()
	if _auto and _path:
		mv = _autopilot_move(dt)
	if mv.length() > 1.0:
		mv = mv.normalized()
	var sprint := inp.sprint() and mv.y < -0.1 and not _auto
	var top := sprint_speed if sprint else walk_speed
	if mv.y > 0.1:
		top *= 0.7                         # backpedalling is slower
	var wish := global_basis * Vector3(mv.x, 0.0, mv.y) * top
	var on_floor := is_on_floor()
	var h := Vector2(velocity.x, velocity.z)
	var w2 := Vector2(wish.x, wish.z)
	var rate := ground_accel if on_floor else air_accel
	if w2.length() < 0.01 and on_floor:
		rate = ground_decel
	h = h.move_toward(w2, rate * dt)
	velocity.x = h.x
	velocity.z = h.y
	if on_floor:
		velocity.y = 0.0
		if inp.jump():
			velocity.y = jump_velocity
	else:
		velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * dt

	var y0 := global_position.y
	var vy_before := velocity.y
	if on_floor and velocity.y <= 0.0 and h.length() > 0.05:
		_try_step_up(Vector3(velocity.x, 0.0, velocity.z) * dt)
	move_and_slide()
	_push_props()
	_post_move(dt, y0, on_floor, vy_before)


## Climb a low obstacle: lift, move, drop. `h` = intended horizontal motion this tick.
func _try_step_up(h_move: Vector3) -> bool:
	# Probe at least 15 cm ahead: a tiny per-tick motion never gets the capsule over the edge.
	var h := h_move.normalized() * maxf(h_move.length(), 0.15)
	var xf := global_transform
	var r := PhysicsTestMotionResult3D.new()
	if not _test(xf, h, r):
		return false                       # free path, nothing to climb
	# Walkable slope contact (ramp): normal slide handles it, no stepping.
	if r.get_collision_count() == 0 or r.get_collision_normal(0).y > cos(floor_max_angle):
		return false
	_test(xf, Vector3.UP * step_height, r)
	var up_xf := xf.translated(r.get_travel())
	if up_xf.origin.y - xf.origin.y < 0.02:
		return false                       # no headroom
	var r2 := PhysicsTestMotionResult3D.new()
	if _test(up_xf, h, r2):
		return false                       # still blocked at step height: it is a wall
	var over := up_xf.translated(h)
	var r3 := PhysicsTestMotionResult3D.new()
	if not _test(over, Vector3.DOWN * (step_height + 0.05), r3):
		return false                       # nothing to land on
	if r3.get_collision_count() == 0 or r3.get_collision_normal(0).y < cos(floor_max_angle):
		return false
	var landed := over.translated(r3.get_travel())
	var rise := landed.origin.y - xf.origin.y
	if rise < 0.01:
		return false
	# Lift only: the regular slide then carries us over the edge with the real motion.
	global_position.y += rise + 0.002
	return true


func _test(from: Transform3D, motion: Vector3, result: PhysicsTestMotionResult3D) -> bool:
	var p := PhysicsTestMotionParameters3D.new()
	p.from = from
	p.motion = motion
	p.margin = 0.002
	p.max_collisions = 2
	return PhysicsServer3D.body_test_motion(get_rid(), p, result)


func _push_props() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb:
			var n := c.get_normal()
			var into := -Vector3(velocity.x, 0.0, velocity.z).dot(n)
			RigUtil.push_body(rb, n, maxf(into, _speed_h * 0.8), c.get_position(), push_strength)


func _post_move(dt: float, y0: float, was_floor: bool, vy_before: float) -> void:
	_speed_h = Vector2(velocity.x, velocity.z).length()
	var now_floor := is_on_floor()
	# Stairs descending / floor snap: ease the camera instead of popping.
	var dy := global_position.y - y0
	if was_floor and now_floor and absf(dy) > 0.1 and absf(dy) < 0.5:
		_step_offset -= dy
	if now_floor and not was_floor and vy_before < -3.0:
		_land_dip = clampf(-vy_before * 0.012, 0.0, 0.14)

	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-10.0 * dt))
	_land_dip = lerpf(_land_dip, 0.0, 1.0 - exp(-7.0 * dt))
	# Head bob: stride length grows with speed (about 1.8 m walking, 3.4 m sprinting).
	var moving := now_floor and _speed_h > 0.3
	_bob_amp = lerpf(_bob_amp, 1.0 if moving else 0.0, 1.0 - exp(-8.0 * dt))
	if moving:
		var stride := 1.8 + maxf(_speed_h - walk_speed, 0.0) * 0.4
		_bob_phase += _speed_h / stride * TAU * dt
	_apply_camera(dt)
	# Safe point bookkeeping.
	if now_floor:
		_safe_timer += dt
		if _safe_timer >= 1.0:
			_safe_timer = 0.0
			_safe_pos = _safe_next
			_safe_yaw = rotation.y
			_safe_next = global_position
	if global_position.y < -300.0:
		reset_rig()
	_agl_timer -= dt
	if _agl_timer <= 0.0:
		_agl_timer = 0.1
		_agl = 0.0 if now_floor else RigUtil.agl(self, PhysicsLayers.GROUND_MASK, [get_rid()])



func _apply_camera(_dt: float) -> void:
	var s := clampf(_speed_h / sprint_speed, 0.0, 1.0)
	var amp := lerpf(0.018, 0.04, s) * _bob_amp * bob_scale
	var y := sin(_bob_phase * 2.0) * amp
	var x := sin(_bob_phase) * amp * 0.7
	var roll := sin(_bob_phase) * deg_to_rad(0.35) * _bob_amp * bob_scale * (0.4 + s)
	head.position = Vector3(x, eye_height + y + _step_offset - _land_dip, 0.0)
	head.rotation = Vector3(_pitch, 0.0, roll)


# ---------------------------------------------------------------- autopilot

## Follow the path on foot: steer toward a point ahead of the closest path offset.
func _autopilot_move(dt: float) -> Vector2:
	var curve := _path.curve
	var length := curve.get_baked_length()
	var d := curve.get_closest_offset(_path.to_local(global_position))
	if d > length - 1.5:
		place_on_path(_path, 0.0)          # loop: back to the start
		_auto = true
		return Vector2.ZERO
	var tgt := _path.to_global(curve.sample_baked(minf(d + 2.5, length), true))
	var dir := tgt - global_position
	dir.y = 0.0
	if dir.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-6.0 * dt))
	return Vector2(0.0, -1.0)
