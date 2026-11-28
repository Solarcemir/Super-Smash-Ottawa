extends CharacterBody3D
## FPV drone rig: manual flight (keyboard + mouse) or autopilot along a Path3D.
## The camera is fixed to the body like a real FPV quad, so the horizon tilts when it
## accelerates or banks; that motion is a big part of why FPV footage reads as real.
## Input arrives through handle_input() (main.gd forwards it), because the rig lives
## inside the feed's SubViewport, which does not receive input events by itself.
## Collisions: small hits bounce, hits above crash_speed cut the motors (crash).

@export var max_speed := 16.0            ## m/s, manual
@export var accel := 12.0                ## m/s^2
@export var climb_speed := 6.0           ## m/s
@export var drag := 1.4
@export var mouse_sens := 0.0022
@export var cam_uptilt_deg := 15.0       ## FPV camera tilted up on the frame
@export var max_tilt_deg := 30.0
@export var autopilot_speed := 7.0       ## m/s
@export var cruise_tilt_deg := 11.0      ## nose-down tilt needed to hold cruise speed
@export var vibration := 1.0             ## prop "jello" + wind sway scale
@export var crash_speed := 6.5           ## m/s into a surface above which it is a crash
@export var bounce_speed := 1.5          ## m/s into a surface above which it bounces

@onready var body: Node3D = $Body
@onready var cam: Camera3D = $Body/Cam

var inp := RigInput.new()
var last_impact := 0.0                   ## m/s into the surface of the hardest recent hit

var _tilt := Vector2.ZERO                ## x = pitch (nose down +), y = roll (right +), radians
var _path: Path3D
var _path_d := 0.0
var _auto := false
var _parked := false                     ## placed by a tool: hold position, keep cruise attitude
var _prev_heading := 0.0
var _t := 0.0
var _flight_time := 0.0
var _throttle := 0.42
var _battery_v := 16.4
var _speed := 0.0
var _agl := 0.0
var _agl_timer := 0.0
var _crashed := false
var _tumble := Vector3.ZERO              ## crash tumble angle / rate (visual only)
var _tumble_rate := Vector3.ZERO
var _safe_pos := Vector3.ZERO
var _safe_yaw := 0.0
var _safe_next := Vector3.ZERO
var _safe_timer := 0.0


func _ready() -> void:
	add_to_group("rig")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = PhysicsLayers.PLAYER
	collision_mask = PhysicsLayers.DRONE_MASK
	_prev_heading = rotation.y
	_safe_pos = global_position
	_safe_next = global_position
	_safe_yaw = rotation.y


# ---------------------------------------------------------------- public API

func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * mouse_sens
		_parked = false
		return true
	if event.is_action_pressed("reset_rig"):
		reset_rig()
		return true
	if event.is_action_pressed("toggle_autopilot"):
		if _auto:
			_auto = false
		elif _path:
			start_autopilot(_path)
		else:
			var paths := get_tree().get_nodes_in_group("bench_path")
			if paths.size() > 0:
				start_autopilot(paths[0])
		return true
	return false


func place_on_path(path: Path3D, t: float) -> void:
	_path = path
	var length := path.curve.get_baked_length()
	_path_d = clampf(t, 0.0, 1.0) * length
	var p := path.to_global(path.curve.sample_baked(_path_d, true))
	var ahead := path.to_global(path.curve.sample_baked(minf(_path_d + 8.0, length), true))
	global_position = p
	var dir := ahead - p
	if Vector2(dir.x, dir.z).length() > 0.01:
		rotation = Vector3(0.0, atan2(-dir.x, -dir.z), 0.0)
	_prev_heading = rotation.y
	velocity = Vector3.ZERO
	_auto = false
	_parked = true
	_crashed = false
	_tumble = Vector3.ZERO
	_tilt = Vector2(deg_to_rad(cruise_tilt_deg), 0.0)
	_safe_pos = global_position
	_safe_next = global_position
	_safe_yaw = rotation.y
	_apply_body()
	reset_physics_interpolation()


func start_autopilot(path: Path3D) -> void:
	_path = path
	_auto = true
	_parked = false
	_path_d = _closest_offset(path)


## Respawn at the last safe point (where it was flying normally a couple of seconds ago).
func reset_rig() -> void:
	global_position = _safe_pos
	rotation = Vector3(0.0, _safe_yaw, 0.0)
	velocity = Vector3.ZERO
	_crashed = false
	_tumble = Vector3.ZERO
	_tumble_rate = Vector3.ZERO
	_auto = false
	_parked = true
	_tilt = Vector2(deg_to_rad(cruise_tilt_deg), 0.0)
	_prev_heading = rotation.y
	_apply_body()
	reset_physics_interpolation()


## Virtual input for tests / AI; see RigInput for the keys.
func set_virtual_input(d: Dictionary) -> void:
	inp.set_virtual(d)


func get_telemetry() -> Dictionary:
	return {
		"alt_m": _agl,
		"speed_ms": _speed,
		"throttle": _throttle,
		"flight_time_s": _flight_time,
		"battery_v": _battery_v,
		"crashed": _crashed,
		"warning": "CRASH" if _crashed else "",
	}


# ---------------------------------------------------------------- flight

func _physics_process(dt: float) -> void:
	if _t == 0.0:                            # first tick: spawn point may have been set after _ready
		_safe_pos = global_position
		_safe_next = global_position
		_safe_yaw = rotation.y
	_t += dt
	_flight_time += dt
	var prev_pos := global_position
	if _crashed:
		_crash_step(dt)
	elif _auto and _path:
		_autopilot_step(dt)
	elif _parked and not _has_input():
		_tilt = _tilt.lerp(Vector2(deg_to_rad(cruise_tilt_deg), 0.0), 1.0 - exp(-4.0 * dt))
	else:
		_parked = false
		_manual_step(dt)
	_speed = lerpf(_speed, (global_position - prev_pos).length() / maxf(dt, 1e-4), 1.0 - exp(-5.0 * dt))
	_apply_body()
	_update_sim(dt)
	_track_safe_point(dt)


func _has_input() -> bool:
	return inp.move().length() > 0.01 or inp.up() != 0.0


## Remember where we flew fine; reset_rig() returns to a point ~1-2 s old so we do not
## respawn inside the thing we just hit.
func _track_safe_point(dt: float) -> void:
	if _crashed:
		return
	_safe_timer += dt
	if _safe_timer >= 1.0:
		_safe_timer = 0.0
		_safe_pos = _safe_next
		_safe_yaw = rotation.y
		_safe_next = global_position


## Look at what we slid into: bounce on small hits, crash on hard ones, shove light props.
func _handle_impacts(v0: Vector3) -> void:
	var worst := 0.0
	var worst_n := Vector3.ZERO
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var into := -v0.dot(n)
		if into > worst:
			worst = into
			worst_n = n
		var rb := c.get_collider() as RigidBody3D
		if rb and into > 0.0:
			RigUtil.push_body(rb, n, into, c.get_position(), 0.5, 20.0)
	if worst <= 0.0:
		return
	last_impact = worst
	if worst > crash_speed:
		_crashed = true
		_auto = false
		velocity = v0.bounce(worst_n) * 0.3
		_tumble_rate = Vector3(randf_range(-6.0, 6.0), randf_range(-4.0, 4.0), randf_range(-6.0, 6.0))
	elif worst > bounce_speed:
		velocity += worst_n * worst * 0.35
		_tilt += Vector2(randf_range(-0.12, 0.12), randf_range(-0.12, 0.12))


## Motors cut: ballistic fall, a few damped bounces, then it lies still.
func _crash_step(dt: float) -> void:
	velocity.y -= 9.8 * dt
	var v0 := velocity
	move_and_slide()
	if get_slide_collision_count() > 0:
		var n := get_slide_collision(0).get_normal()
		var into := -v0.dot(n)
		if into > 0.5:
			velocity += n * into * 0.3
		velocity.x *= 1.0 - 4.0 * dt
		velocity.z *= 1.0 - 4.0 * dt
		_tumble_rate *= 1.0 - 6.0 * dt
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			var rb := c.get_collider() as RigidBody3D
			if rb:
				RigUtil.push_body(rb, c.get_normal(), maxf(-v0.dot(c.get_normal()), 0.0), c.get_position(), 0.5, 20.0)
	_tumble += _tumble_rate * dt


func _manual_step(dt: float) -> void:
	var move := inp.move()
	var climb := inp.up()
	var yaw_basis := Basis(Vector3.UP, rotation.y)
	var target := yaw_basis * Vector3(move.x, 0.0, move.y) * max_speed
	target.y = climb * climb_speed
	var prev_v := velocity
	if move.length() > 0.01 or climb != 0.0:
		velocity = velocity.move_toward(target, accel * dt)
	else:
		velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-drag * dt))
	var v0 := velocity
	move_and_slide()
	_handle_impacts(v0)
	# Attitude follows acceleration (to accelerate, a quad must tilt) plus a steady
	# tilt proportional to speed (to fight drag).
	var a_local := yaw_basis.inverse() * ((velocity - prev_v) / maxf(dt, 1e-4))
	var v_local := yaw_basis.inverse() * velocity
	var pitch := atan2(-a_local.z, 9.8) + (-v_local.z / max_speed) * deg_to_rad(cruise_tilt_deg * 1.6)
	var roll := atan2(a_local.x, 9.8) + (v_local.x / max_speed) * deg_to_rad(cruise_tilt_deg)
	var lim := deg_to_rad(max_tilt_deg)
	_tilt = _tilt.lerp(Vector2(clampf(pitch, -lim, lim), clampf(roll, -lim, lim)), 1.0 - exp(-6.0 * dt))


func _autopilot_step(dt: float) -> void:
	var curve := _path.curve
	var length := curve.get_baked_length()
	_path_d = fmod(_path_d + autopilot_speed * dt, length)
	var p := _path.to_global(curve.sample_baked(_path_d, true))
	var ahead := _path.to_global(curve.sample_baked(fmod(_path_d + 8.0, length), true))
	if p.distance_to(global_position) > 20.0:
		_prev_heading = rotation.y  # wrapped to the start: avoid a huge fake bank
		global_position = p
		reset_physics_interpolation()
	global_position = p
	var dir := ahead - p
	if Vector2(dir.x, dir.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-3.0 * dt))
	var yaw_rate := angle_difference(_prev_heading, rotation.y) / maxf(dt, 1e-4)
	_prev_heading = rotation.y
	# Bank into turns (turning left = positive yaw rate = roll left).
	var target := Vector2(deg_to_rad(cruise_tilt_deg), clampf(-yaw_rate * 0.35, -0.5, 0.5))
	_tilt = _tilt.lerp(target, 1.0 - exp(-4.0 * dt))


func _closest_offset(path: Path3D) -> float:
	return path.curve.get_closest_offset(path.to_local(global_position))


# ---------------------------------------------------------------- visuals + sim

func _apply_body() -> void:
	# Nose down = negative X rotation; right bank = negative Z rotation.
	body.rotation = Vector3(-_tilt.x, 0.0, -_tilt.y) + (_tumble if _crashed else Vector3.ZERO)
	# Prop vibration (fast, tiny) + wind sway (slow): sub-pixel to few-pixel motion
	# that makes the image feel physically captured.
	var shake := vibration * (0.4 + _throttle)
	var jitter := Vector3(
		sin(_t * 47.0) * 0.0012 + sin(_t * 71.3) * 0.0007,
		sin(_t * 53.7) * 0.0009,
		sin(_t * 61.1) * 0.0014 + sin(_t * 89.9) * 0.0006)
	var wind := Vector3(sin(_t * 0.71) * 0.004, sin(_t * 0.53 + 1.3) * 0.003, sin(_t * 0.93 + 0.4) * 0.006)
	cam.rotation = Vector3(deg_to_rad(cam_uptilt_deg), 0.0, 0.0) + (jitter + wind) * shake


func _update_sim(dt: float) -> void:
	var vz := velocity.y
	_throttle = 0.0 if _crashed else clampf(0.42 + vz * 0.03 + _tilt.length() * 0.45, 0.0, 1.0)
	# 4S LiPo: sags under throttle, drains slowly over the flight.
	_battery_v = clampf(16.5 - _flight_time * 0.004 - _throttle * 0.9 + sin(_t * 13.0) * 0.02, 13.0, 16.8)
	_agl_timer -= dt
	if _agl_timer <= 0.0:
		_agl_timer = 0.1
		_agl = RigUtil.agl(self, PhysicsLayers.GROUND_MASK, [get_rid()])
