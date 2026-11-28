extends RigidBody3D
## Raycast-suspension car (no VehicleBody3D: Jolt support is uncertain). RWD, automatic gearbox.
## Per wheel each tick: ray down -> spring + damper (+ anti-roll bar) -> tyre force in the ground
## plane limited by a friction circle (mu * normal load). Handbrake locks the rear and cuts rear
## lateral grip. Car forward is -Z, origin near the chassis centre (ground is ~0.57 m below).
## Everything visual is built in code from primitives; chase camera uses a SpringArm3D.

@export var wheel_radius := 0.34
@export var susp_len := 0.34              ## m, mount to wheel centre at full droop
@export var spring_k := 32000.0           ## N/m per wheel (~12 cm sag with 1300 kg)
@export var damp_c := 3000.0              ## N s/m per wheel
@export var arb_k := 14000.0              ## anti-roll bar, N per m of left/right compression difference
@export var grip_front := 1.15
@export var grip_rear := 1.25
@export var handbrake_grip := 0.45        ## rear lateral grip multiplier while the handbrake is held
@export var lateral_gain := 0.55          ## fraction of lateral momentum a wheel tries to cancel per tick
@export var peak_torque := 340.0          ## N m
@export var brake_force := 4200.0         ## N per wheel
@export var handbrake_force := 9000.0     ## N per rear wheel
@export var steer_low_deg := 32.0
@export var steer_high_deg := 6.5
@export var steer_rate := 3.2             ## rad/s
@export var drag_coeff := 0.9             ## N per (m/s)^2
@export var cam_distance := 5.8
@export var cam_height := 1.3

const WHEELS: Array[Vector3] = [
	Vector3(-0.82, 0.0, -1.32), Vector3(0.82, 0.0, -1.32),   # front left / right
	Vector3(-0.82, 0.0, 1.28), Vector3(0.82, 0.0, 1.28)]     # rear left / right
const GEARS: Array[float] = [3.6, 2.2, 1.5, 1.1, 0.85]
const REVERSE_RATIO := 3.4
const FINAL_DRIVE := 3.9
const DRIVE_EFF := 0.85
const IDLE_RPM := 900.0
const REDLINE := 6800.0

var inp := RigInput.new()
var cam: Camera3D

var _pivot: Node3D
var _arm: SpringArm3D
var _wheel_steer: Array[Node3D] = []
var _wheel_spin: Array[Node3D] = []
var _len := PackedFloat32Array([0.34, 0.34, 0.34, 0.34])
var _contact: Array[bool] = [false, false, false, false]
var _steer := 0.0
var _throttle := 0.0
var _brake := 0.0
var _reverse := false
var _gear := 0                           ## index into GEARS
var _shift_cd := 0.0
var _rpm := IDLE_RPM
var _t := 0.0
var _agl := 0.0
var _agl_timer := 0.0
var _flipped_t := 0.0
var _auto := false
var _path: Path3D
var _cam_yaw := 0.0
var _cam_pos := Vector3.ZERO
var _safe_pos := Vector3.ZERO
var _safe_yaw := 0.0
var _safe_next := Vector3.ZERO
var _safe_timer := 0.0
var _sweep_q: PhysicsShapeQueryParameters3D
var breaks := 0                          ## poles broken so far (tests)


func _ready() -> void:
	add_to_group("rig")
	collision_layer = PhysicsLayers.VEHICLE
	collision_mask = PhysicsLayers.CAR_MASK
	mass = 1300.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.2, 0.05)
	continuous_cd = true
	can_sleep = false
	angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.25
	pm.bounce = 0.05
	physics_material_override = pm
	_build_shapes()
	_build_visuals()
	_build_camera()
	_safe_pos = global_position
	_safe_next = global_position
	_safe_yaw = _heading()
	_cam_pos = global_position
	_cam_yaw = _heading()


# ---------------------------------------------------------------- public API

func handle_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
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


func place_on_path(path: Path3D, t: float) -> void:
	_path = path
	var pose := RigUtil.path_pose(path, clampf(t, 0.0, 1.0) * path.curve.get_baked_length(), 6.0)
	var p: Vector3 = pose["pos"]
	var ground: Variant = RigUtil.ground_below(self, p)
	if ground != null:
		p = (ground as Vector3) + Vector3.UP * 0.7
	_teleport(Transform3D(Basis(Vector3.UP, pose["yaw"] as float), p))
	_auto = false


func start_autopilot(path: Path3D) -> void:
	_path = path
	_auto = true


## Flip the car upright where it is (or at the last safe point after a long fall).
func reset_rig() -> void:
	var p := global_position + Vector3.UP * 1.0
	var yaw := _heading()
	if global_position.y < -50.0:
		p = _safe_pos + Vector3.UP * 1.0
		yaw = _safe_yaw
	_teleport(Transform3D(Basis(Vector3.UP, yaw), p))


func set_virtual_input(d: Dictionary) -> void:
	inp.set_virtual(d)


func get_telemetry() -> Dictionary:
	var flipped := global_basis.y.y < 0.2
	return {
		"alt_m": _agl,
		"speed_ms": linear_velocity.length(),
		"throttle": _throttle,
		"flight_time_s": _t,
		"battery_v": 13.8 - _throttle * 0.3 + sin(_t * 9.0) * 0.03,
		"crashed": false,
		"warning": "FLIPPED" if flipped and _flipped_t > 1.5 else "",
		"gear": -1 if _reverse else _gear + 1,
		"rpm": _rpm,
	}


# ---------------------------------------------------------------- simulation

func _heading() -> float:
	var f := -global_basis.z
	return atan2(-f.x, -f.z)


func _teleport(xf: Transform3D) -> void:
	global_transform = xf
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	sleeping = false
	_steer = 0.0
	_gear = 0
	_reverse = false
	_len = PackedFloat32Array([susp_len, susp_len, susp_len, susp_len])
	_safe_pos = xf.origin
	_safe_next = xf.origin
	_safe_yaw = _heading()
	_cam_pos = xf.origin
	_cam_yaw = _heading()
	_update_camera(0.0, true)
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if _t == 0.0:
		_safe_pos = global_position
		_safe_next = global_position
		_safe_yaw = _heading()
		_cam_pos = global_position
		_cam_yaw = _heading()
	_t += dt
	_shift_cd = maxf(_shift_cd - dt, 0.0)
	var up := global_basis.y
	var fwd := -global_basis.z
	var v_fwd := linear_velocity.dot(fwd)
	_read_input(v_fwd, dt)
	_check_breakables(dt)

	var max_steer := deg_to_rad(lerpf(steer_low_deg, steer_high_deg, clampf(absf(v_fwd) / 30.0, 0.0, 1.0)))
	var steer_in := -inp.move().x if not _auto else _steer_cmd
	_steer = move_toward(_steer, clampf(steer_in, -1.0, 1.0) * max_steer, steer_rate * dt)

	var hand := inp.handbrake() and not _auto
	var space := get_world_3d().direct_space_state
	var m_corner := mass * 0.25
	var com_w := global_transform * center_of_mass
	var fz := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var comp := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var hits: Array[Dictionary] = [{}, {}, {}, {}]
	var mounts: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var q_mask := PhysicsLayers.WORLD_STATIC | PhysicsLayers.WORLD_DYNAMIC | PhysicsLayers.VEHICLE | PhysicsLayers.NPC

	# Pass 1: suspension rays and spring forces.
	for i in 4:
		mounts[i] = global_transform * WHEELS[i]
		var q := PhysicsRayQueryParameters3D.create(mounts[i], mounts[i] - up * (susp_len + wheel_radius), q_mask)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		_contact[i] = not hit.is_empty()
		if hit.is_empty():
			_len[i] = lerpf(_len[i], susp_len, 1.0 - exp(-12.0 * dt))   # wheel droops back out
			continue
		hits[i] = hit
		var new_len := clampf(mounts[i].distance_to(hit.position as Vector3) - wheel_radius, 0.0, susp_len)
		var compress_v := (_len[i] - new_len) / dt
		_len[i] = new_len
		comp[i] = susp_len - new_len
		fz[i] = maxf(spring_k * comp[i] + damp_c * compress_v, 0.0)
	# Anti-roll bars couple left/right wheels of an axle.
	for axle in [[0, 1], [2, 3]]:
		var a: int = axle[0]
		var b: int = axle[1]
		if _contact[a] and _contact[b]:
			var f: float = arb_k * (comp[a] - comp[b])
			fz[a] = maxf(fz[a] + f, 0.0)
			fz[b] = maxf(fz[b] - f, 0.0)

	# Drivetrain: wheel speed -> rpm -> engine force.
	var rear_speed := 0.0
	var n_rear := 0
	for i in range(2, 4):
		if _contact[i]:
			rear_speed += absf(_wheel_long_speed(i, com_w, fwd))
			n_rear += 1
	rear_speed = rear_speed / maxf(n_rear, 1.0) if n_rear > 0 else absf(v_fwd)
	var ratio := (REVERSE_RATIO if _reverse else GEARS[_gear]) * FINAL_DRIVE
	var wheel_w := rear_speed / wheel_radius
	_rpm = lerpf(_rpm, maxf(IDLE_RPM, wheel_w * ratio * 60.0 / TAU), 1.0 - exp(-14.0 * dt))
	_auto_shift(rear_speed)
	var torque := _torque_at(_rpm) * _throttle if _rpm < REDLINE else 0.0
	var drive_total := torque * ratio * DRIVE_EFF / wheel_radius * (-1.0 if _reverse else 1.0)

	# Pass 2: apply forces.
	var steered_basis := global_basis * Basis(Vector3.UP, _steer)
	for i in 4:
		var wheel_pos := mounts[i] - up * _len[i]
		if _contact[i]:
			apply_force(up * fz[i], wheel_pos - global_position)
		else:
			continue
		var n := hits[i].normal as Vector3
		var front := i < 2
		var wb := steered_basis if front else global_basis
		var wf := (wb * Vector3.FORWARD).slide(n).normalized()
		var wr := (wb * Vector3.RIGHT).slide(n).normalized()
		var contact_pt := hits[i].position as Vector3
		var v := linear_velocity + angular_velocity.cross(contact_pt - com_w)
		var v_long := v.dot(wf)
		var v_lat := v.dot(wr)
		var load: float = fz[i]
		var mu := grip_front if front else grip_rear
		var lat_mu := mu
		var f_long := 0.0
		if not front:
			f_long += drive_total * 0.5
			if hand:
				lat_mu *= handbrake_grip
				f_long += -signf(v_long) * minf(handbrake_force, absf(v_long) * m_corner / dt)
		var brake := _brake * brake_force
		if brake > 0.0:
			f_long += -signf(v_long) * minf(brake, absf(v_long) * m_corner / dt)
		# Rolling resistance + engine braking when coasting.
		var coast := 40.0 + (110.0 if not front and _throttle < 0.05 else 0.0)
		f_long += -signf(v_long) * minf(coast, absf(v_long) * m_corner / dt)
		var f_lat := -v_lat * m_corner * lateral_gain / dt
		# Friction circle: longitudinal and lateral demands share the same grip budget.
		var limit := mu * load
		var lat_limit := lat_mu * load
		f_lat = clampf(f_lat, -lat_limit, lat_limit)
		var demand := Vector2(f_long, f_lat)
		if demand.length() > limit and limit > 0.0:
			demand = demand.normalized() * limit
		apply_force(wf * demand.x + wr * demand.y, contact_pt - global_position)
	# Aerodynamic drag (quadratic) at the centre of mass.
	apply_central_force(-linear_velocity * linear_velocity.length() * drag_coeff)

	_animate_wheels(dt, com_w, fwd)
	_update_camera(dt, false)
	_bookkeeping(dt)


## Longitudinal ground speed of the contact patch of wheel i.
func _wheel_long_speed(i: int, com_w: Vector3, fwd: Vector3) -> float:
	var p := global_transform * WHEELS[i] - global_basis.y * _len[i]
	var v := linear_velocity + angular_velocity.cross(p - com_w)
	return v.dot(fwd)


func _torque_at(rpm: float) -> float:
	var x := (rpm - 4200.0) / 4200.0
	return peak_torque * clampf(1.0 - x * x * 0.75, 0.25, 1.0)


func _auto_shift(speed: float) -> void:
	if _reverse or _shift_cd > 0.0:
		return
	var w := speed / wheel_radius * FINAL_DRIVE * 60.0 / TAU
	if _gear < GEARS.size() - 1 and w * GEARS[_gear] > 5800.0:
		_gear += 1
		_shift_cd = 0.4
	elif _gear > 0 and w * GEARS[_gear - 1] < 4600.0:
		_gear -= 1
		_shift_cd = 0.4


var _steer_cmd := 0.0


func _read_input(v_fwd: float, dt: float) -> void:
	var mv := inp.move()
	if _auto and _path:
		mv = _autopilot_input(v_fwd)
	var fk := maxf(-mv.y, 0.0)
	var bk := maxf(mv.y, 0.0)
	if _reverse:
		if fk > 0.05 and v_fwd > -0.5:
			_reverse = false
	elif bk > 0.05 and v_fwd < 0.5 and fk < 0.05:
		_reverse = true
		_gear = 0
	if _reverse:
		_throttle = bk
		_brake = fk if v_fwd < -0.3 else 0.0
	else:
		_throttle = fk
		_brake = bk
	if _auto:
		_brake = maxf(_brake, 0.0)
	# Hill-hold (automatic-car style): no input and nearly stopped -> full brake on all wheels.
	var v_tan := linear_velocity - global_basis.y * linear_velocity.dot(global_basis.y)   # ignore fall speed
	if _throttle < 0.02 and _brake < 0.02 and not inp.handbrake():
		_brake = clampf(1.0 - (v_tan.length() - 1.0) / 2.0, 0.0, 1.0)   # full below 1 m/s, fades out by 3 m/s


func _bookkeeping(dt: float) -> void:
	if global_basis.y.y < 0.2:
		_flipped_t += dt
	else:
		_flipped_t = 0.0
	var grounded := _contact[0] or _contact[1] or _contact[2] or _contact[3]
	if grounded and global_basis.y.y > 0.8:
		_safe_timer += dt
		if _safe_timer >= 1.0:
			_safe_timer = 0.0
			_safe_pos = _safe_next
			_safe_yaw = _heading()
			_safe_next = global_position
	if global_position.y < -300.0:
		reset_rig()
	_agl_timer -= dt
	if _agl_timer <= 0.0:
		_agl_timer = 0.1
		_agl = RigUtil.agl(self, PhysicsLayers.GROUND_MASK, [get_rid()])


# ---------------------------------------------------------------- autopilot

## Pure pursuit: aim at a point ahead on the path, slow down for corners.
func _autopilot_input(v_fwd: float) -> Vector2:
	var curve := _path.curve
	var length := curve.get_baked_length()
	var d := curve.get_closest_offset(_path.to_local(global_position))
	if d > length - 3.0:
		place_on_path(_path, 0.0)
		_auto = true
		return Vector2.ZERO
	var look := clampf(4.0 + absf(v_fwd) * 0.8, 5.0, 14.0)
	var tgt := _path.to_global(curve.sample_baked(minf(d + look, length), true))
	var local := global_transform.affine_inverse() * tgt
	var ang := atan2(-local.x, -local.z)       # + = target on the left
	_steer_cmd = clampf(ang * 1.6, -1.0, 1.0)
	var target_speed := lerpf(11.0, 4.0, clampf(absf(ang) / 0.6, 0.0, 1.0))
	var err := target_speed - v_fwd
	return Vector2(0.0, -clampf(err * 0.5, -1.0, 0.7))


# ---------------------------------------------------------------- visuals + camera

func _animate_wheels(dt: float, com_w: Vector3, fwd: Vector3) -> void:
	for i in 4:
		var w := _wheel_steer[i]
		w.position = Vector3(WHEELS[i].x, WHEELS[i].y - _len[i], WHEELS[i].z)
		if i < 2:
			w.rotation.y = _steer
		var vl := _wheel_long_speed(i, com_w, fwd) if _contact[i] else linear_velocity.dot(fwd)
		_wheel_spin[i].rotation.x -= vl / wheel_radius * dt


func _update_camera(dt: float, snap: bool) -> void:
	var f := -global_basis.z
	var yaw := atan2(-f.x, -f.z)
	var v_h := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	# Blend toward the velocity heading when driving forward fast (feels like a real chase cam).
	if v_h.length() > 4.0 and v_h.dot(Vector3(f.x, 0.0, f.z)) > 0.0:
		yaw = lerp_angle(yaw, atan2(-v_h.x, -v_h.z), 0.35)
	snap = snap or _cam_pos.distance_to(global_position) > 8.0
	var k := 1.0 if snap else 1.0 - exp(-4.0 * dt)
	_cam_yaw = lerp_angle(_cam_yaw, yaw, k)
	_cam_pos = global_position if snap else _cam_pos.lerp(global_position, 1.0 - exp(-14.0 * dt))
	_pivot.global_transform = Transform3D(Basis(Vector3.UP, _cam_yaw), _cam_pos + Vector3.UP * cam_height)
	if snap:
		_pivot.reset_physics_interpolation()


func _build_shapes() -> void:
	var chassis := CollisionShape3D.new()
	var b1 := BoxShape3D.new()
	b1.size = Vector3(1.9, 0.55, 4.2)
	chassis.shape = b1
	chassis.position = Vector3(0.0, 0.05, 0.0)
	add_child(chassis)
	var cabin := CollisionShape3D.new()
	var b2 := BoxShape3D.new()
	b2.size = Vector3(1.5, 0.5, 1.9)
	cabin.shape = b2
	cabin.position = Vector3(0.0, 0.58, 0.25)
	add_child(cabin)


func _mat(c: Color, metal: float, rough: float, coat: bool = false, emit: Color = Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if coat:
		m.clearcoat_enabled = true
		m.clearcoat = 1.0
		m.clearcoat_roughness = 0.08
	if emit != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = 1.5
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_visuals() -> void:
	var paint := _mat(Color(0.62, 0.05, 0.06), 0.65, 0.22, true)
	var glass := _mat(Color(0.03, 0.04, 0.05), 0.2, 0.05)
	var trim := _mat(Color(0.04, 0.04, 0.045), 0.0, 0.7)
	var vis := Node3D.new()
	vis.name = "Visual"
	add_child(vis)
	_box(vis, Vector3(1.85, 0.45, 4.3), Vector3(0.0, 0.08, 0.0), paint)          # body
	_box(vis, Vector3(1.56, 0.46, 2.0), Vector3(0.0, 0.56, 0.25), glass)         # greenhouse
	_box(vis, Vector3(1.5, 0.06, 1.55), Vector3(0.0, 0.82, 0.3), paint)          # roof
	_box(vis, Vector3(1.8, 0.14, 0.12), Vector3(0.0, -0.08, -2.17), trim)        # bumpers
	_box(vis, Vector3(1.8, 0.14, 0.12), Vector3(0.0, -0.08, 2.17), trim)
	for sx in [-1.0, 1.0]:
		_box(vis, Vector3(0.42, 0.12, 0.05), Vector3(0.62 * sx, 0.12, -2.15), _mat(Color(1, 1, 0.85), 0.0, 0.2, false, Color(1.0, 0.95, 0.8)))
		_box(vis, Vector3(0.42, 0.1, 0.05), Vector3(0.62 * sx, 0.14, 2.15), _mat(Color(0.5, 0.0, 0.0), 0.0, 0.3, false, Color(0.9, 0.05, 0.03)))
	var tyre := _mat(Color(0.025, 0.025, 0.03), 0.0, 0.85)
	var rim := _mat(Color(0.72, 0.74, 0.78), 0.9, 0.3)
	for i in 4:
		var steer := Node3D.new()
		steer.name = "Wheel%d" % i
		steer.position = WHEELS[i] + Vector3(0.0, -susp_len, 0.0)
		vis.add_child(steer)
		var spin := Node3D.new()
		steer.add_child(spin)
		var tire_mi := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = wheel_radius
		cyl.bottom_radius = wheel_radius
		cyl.height = 0.25
		cyl.radial_segments = 20
		tire_mi.mesh = cyl
		tire_mi.material_override = tyre
		tire_mi.rotation.z = PI * 0.5
		spin.add_child(tire_mi)
		var hub_mi := MeshInstance3D.new()
		var hub := CylinderMesh.new()
		hub.top_radius = wheel_radius * 0.62
		hub.bottom_radius = wheel_radius * 0.62
		hub.height = 0.27
		hub.radial_segments = 8                  # 8 sides: visible rotation
		hub_mi.mesh = hub
		hub_mi.material_override = rim
		hub_mi.rotation.z = PI * 0.5
		spin.add_child(hub_mi)
		_wheel_steer.append(steer)
		_wheel_spin.append(spin)


func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.name = "ChaseCam"
	_pivot.top_level = true
	add_child(_pivot)
	_arm = SpringArm3D.new()
	_arm.spring_length = cam_distance
	_arm.shape = SphereShape3D.new()
	(_arm.shape as SphereShape3D).radius = 0.3
	_arm.collision_mask = PhysicsLayers.WORLD_STATIC
	_arm.margin = 0.05
	_arm.rotation.x = deg_to_rad(-11.0)         # arm rises behind the car, camera looks slightly down
	_pivot.add_child(_arm)
	cam = Camera3D.new()
	cam.fov = 72.0
	cam.near = 0.05
	cam.far = 3000.0
	_arm.add_child(cam)
	cam.current = true


## Breakaway street furniture: look a little ahead of the chassis; poles with enough closing speed
## are broken BEFORE the solid step so the car keeps most of its momentum. Slower hits stay solid.
func _check_breakables(dt: float) -> void:
	var sp := linear_velocity.length()
	if sp < 1.5:
		return
	if _sweep_q == null:
		_sweep_q = PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.1, 1.0, 4.4)
		_sweep_q.shape = bs
		_sweep_q.collision_mask = PhysicsLayers.WORLD_STATIC
		_sweep_q.margin = 0.12
		_sweep_q.exclude = [get_rid()]
	_sweep_q.transform = Transform3D(global_basis, global_transform * Vector3(0.0, 0.2, 0.0) + linear_velocity * dt * 2.5)
	var hits := get_world_3d().direct_space_state.intersect_shape(_sweep_q, 8)
	for h in hits:
		var col := h["collider"] as Node3D
		if col == null or not col.is_in_group("breakable"):
			continue
		var to := col.global_position - global_position
		to.y = 0.0
		var closing := linear_velocity.dot(to.normalized())
		var m := BreakableField.break_hit(col, closing, linear_velocity)
		if m > 0.0:
			# breakaway pole: keep 70-90 % of the speed, less for heavier debris
			var retain := clampf(1.0 - m / (m + mass) * 1.6, 0.7, 0.9)
			apply_central_impulse(-linear_velocity * (1.0 - retain) * mass)
			breaks += 1
