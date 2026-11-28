extends Node
## Drives the rigs through set_virtual_input on the playground and writes shots/physics_tests.json.
## Args (after --): --speed=3 (time scale), --only=name1,name2, --timeout=<real seconds, default 150>.

const WALKER := "res://physics/walker/walker_rig.tscn"
const CAR := "res://physics/vehicle/car_rig.tscn"
const DRONE := "res://core/drone_rig.tscn"

var results: Array[Dictionary] = []
var _args := {}
var _only: Array = []
var _t0 := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	if _args.has("only"):
		_only = String(_args["only"]).split(",")
	# The Cli autoload's timeout counts scaled time; this runner has its own real-time watchdog.
	var cli := get_node_or_null("/root/Cli")
	if cli:
		cli.set_process(false)
	Engine.time_scale = float(_args.get("speed", "1"))
	Engine.max_physics_steps_per_frame = 16
	_t0 = Time.get_ticks_msec()
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _run_all()


func _process(_dt: float) -> void:
	if (Time.get_ticks_msec() - _t0) / 1000.0 > float(_args.get("timeout", "240")):
		push_error("[phys] watchdog timeout")
		_finish(true)


func _run_all() -> void:
	var tests: Array[Callable] = [
		t_walker_walk, t_walker_curb, t_walker_stairs, t_walker_stairs_sprint, t_walker_thick_wall,
		t_walker_thin_wall, t_walker_ledge, t_walker_ramp, t_walker_autopilot,
		t_car_accel, t_car_turn, t_car_brake, t_car_thick_wall, t_car_thin_wall, t_car_autopilot,
		t_drone_soft_hit, t_drone_crash, t_props, t_lamp_slow_car, t_lamp_fast_car, t_lamp_drone, t_lamp_chain_70]
	for t in tests:
		var nm: String = String(t.get_method()).trim_prefix("t_")
		if not _only.is_empty() and not _only.has(nm):
			continue
		await t.call()
	_finish(false)


# ---------------------------------------------------------------- helpers

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _spawn(path: String, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var r := (load(path) as PackedScene).instantiate() as Node3D
	get_parent().add_child(r)
	r.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	r.reset_physics_interpolation()
	return r


func _drop(r: Node3D) -> void:
	r.queue_free()
	await _frames(2)


func _rec(name: String, ok: bool, info: Dictionary) -> void:
	results.append({"name": name, "pass": ok, "info": info})
	print("[phys] %s %s %s" % ["PASS" if ok else "FAIL", name, JSON.stringify(info)])


func _r(v: float) -> float:
	return snappedf(v, 0.001)


## Run a rig for `frames` physics frames, calling `sampler` each frame.
func _run(frames: int, sampler: Callable = Callable()) -> void:
	for i in frames:
		await get_tree().physics_frame
		if sampler.is_valid():
			sampler.call()


# ---------------------------------------------------------------- walker

func t_walker_walk() -> void:
	var w := _spawn(WALKER, Vector3(-60.0, 0.05, 0.0))
	await _frames(30)
	var p0 := w.global_position
	var head := w.get("head") as Node3D
	var ys: Array[float] = []
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	await _run(150, func() -> void: ys.append(head.position.y))
	var d := p0.distance_to(w.global_position)
	var spd: float = (w.call("get_telemetry") as Dictionary)["speed_ms"]
	var bob: float = (ys.max() as float) - (ys.min() as float)
	var eye: float = ys[ys.size() - 1]
	_rec("walker_walk", spd > 1.4 and spd < 1.8 and d > 2.8 and bob > 0.01 and bob < 0.1,
		{"speed": _r(spd), "dist_2.5s": _r(d), "bob_range_m": _r(bob), "eye_y": _r(eye)})
	await _drop(w)


func t_walker_curb() -> void:
	var w := _spawn(WALKER, Vector3(-50.0, 0.05, 0.0))
	await _frames(20)
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	await _frames(330)
	var y := w.global_position.y
	var z := w.global_position.z
	_rec("walker_curb", absf(y - 0.15) < 0.05 and z < -5.0, {"y": _r(y), "z": _r(z)})
	await _drop(w)


func t_walker_stairs() -> void:
	var w := _spawn(WALKER, Vector3(-40.0, 0.05, 0.0))
	await _frames(20)
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	var st := {"y": 0.0}
	await _run(400, func() -> void: st["y"] = maxf(st["y"] as float, w.global_position.y))
	var y: float = st["y"]
	_rec("walker_stairs_walk", y > 1.4 and y < 1.5, {"y": _r(y), "z": _r(w.global_position.z)})
	await _drop(w)


func t_walker_stairs_sprint() -> void:
	var w := _spawn(WALKER, Vector3(-40.0, 0.05, 3.0))
	await _frames(20)
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0), "sprint": true})
	var st := {"y": 0.0}
	await _run(200, func() -> void: st["y"] = maxf(st["y"] as float, w.global_position.y))
	var y: float = st["y"]
	_rec("walker_stairs_sprint", y > 1.4 and y < 1.5, {"y": _r(y), "z": _r(w.global_position.z)})
	await _drop(w)


func _wall_test(name: String, x: float, wall_z: float) -> void:
	var w := _spawn(WALKER, Vector3(x, 0.05, 0.0))
	await _frames(20)
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0), "sprint": true})
	var st := {"min_z": 0.0, "peak": 0.0}
	await _run(220, func() -> void:
		st["min_z"] = minf(st["min_z"] as float, w.global_position.z)
		st["peak"] = maxf(st["peak"] as float, (w.call("get_telemetry") as Dictionary)["speed_ms"] as float))
	var min_z: float = st["min_z"]
	var peak_speed: float = st["peak"]
	var end_speed: float = (w.call("get_telemetry") as Dictionary)["speed_ms"]
	# Capsule radius 0.3: origin may reach wall_z + 0.3 (+ a hair of margin).
	_rec(name, min_z > wall_z + 0.3 - 0.06 and peak_speed > 4.5 and end_speed < 0.5,
		{"min_z": _r(min_z), "limit": _r(wall_z + 0.24), "peak_speed": _r(peak_speed), "end_speed": _r(end_speed)})
	await _drop(w)


func t_walker_thick_wall() -> void:
	await _wall_test("walker_thick_wall", -30.0, -9.5)


func t_walker_thin_wall() -> void:
	await _wall_test("walker_thin_wall", -20.0, -10.0)


func t_walker_ledge() -> void:
	var w := _spawn(WALKER, Vector3(-10.0, 3.05, -6.0))
	await _frames(20)
	var y_top := w.global_position.y
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	await _frames(240)
	var y := w.global_position.y
	_rec("walker_ledge_fall", y_top > 2.9 and y < 0.2 and y > -0.1, {"y_before": _r(y_top), "y_after": _r(y), "z": _r(w.global_position.z)})
	await _drop(w)


func t_walker_ramp() -> void:
	var w := _spawn(WALKER, Vector3(0.0, 0.05, 0.5))
	await _frames(20)
	w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	await _frames(300)
	var y := w.global_position.y
	_rec("walker_ramp_25deg", y > 2.0, {"y": _r(y), "z": _r(w.global_position.z)})
	await _drop(w)


func _make_path(points: Array[Vector3]) -> Path3D:
	var p := Path3D.new()
	p.curve = Curve3D.new()
	for v in points:
		p.curve.add_point(v)
	get_parent().add_child(p)
	return p


func t_walker_autopilot() -> void:
	var path := _make_path([Vector3(150.0, 2.0, 100.0), Vector3(150.0, 2.0, 60.0), Vector3(140.0, 2.0, 30.0)])
	var w := _spawn(WALKER, Vector3(0.0, 5.0, 200.0))
	w.call("place_on_path", path, 0.0)
	w.call("start_autopilot", path)
	await _frames(40)
	var d0 := path.curve.get_closest_offset(path.to_local(w.global_position))
	await _frames(500)
	var d1 := path.curve.get_closest_offset(path.to_local(w.global_position))
	var off := Vector2(w.global_position.x - path.curve.sample_baked(d1).x, w.global_position.z - path.curve.sample_baked(d1).z).length()
	_rec("walker_autopilot", d1 - d0 > 9.0 and off < 2.0 and w.global_position.y < 0.5, {"progress_m": _r(d1 - d0), "off_path_m": _r(off), "y": _r(w.global_position.y)})
	await _drop(w)
	path.queue_free()


# ---------------------------------------------------------------- car

func _car_ready(x: float, z: float) -> Node3D:
	var c := _spawn(CAR, Vector3(x, 0.75, z))
	await _frames(40)
	return c


func t_car_accel() -> void:
	var c := await _car_ready(100.0, 150.0)
	var t := 0.0
	var reached := -1.0
	var gear := 0
	var rpm := 0.0
	var peak := 0.0
	c.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	for i in 600:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var s: float = (c.call("get_telemetry") as Dictionary)["speed_ms"]
		peak = maxf(peak, s)
		if reached < 0.0 and s >= 13.89:
			reached = t
			var tel := c.call("get_telemetry") as Dictionary
			gear = tel["gear"]
			rpm = tel["rpm"]
		if t > 10.0:
			break
	var h := c.global_position.y
	_rec("car_accel_50kmh", reached > 0.0 and reached < 8.0 and h > 0.3 and h < 1.0,
		{"t_to_50kmh": _r(reached), "gear": gear, "rpm": roundf(rpm), "peak_ms": _r(peak), "ride_y": _r(h)})
	await _drop(c)


func t_car_turn() -> void:
	var c := await _car_ready(130.0, 150.0)
	var tilt_max := 0.0
	var spd_min := 99.0
	var yaw0 := 0.0
	var mover := func(steer: float) -> void:
		var s: float = (c.call("get_telemetry") as Dictionary)["speed_ms"]
		var thr := clampf((8.33 - s) * 0.6, -1.0, 1.0)
		c.call("set_virtual_input", {"move": Vector2(steer, -thr)})
	for i in 420:
		mover.call(0.0)
		await get_tree().physics_frame
		if (c.call("get_telemetry") as Dictionary)["speed_ms"] as float >= 8.2 and i > 120:
			break
	yaw0 = c.rotation.y
	var yaw_accum := 0.0
	var prev := c.rotation.y
	for i in 240:
		mover.call(1.0)
		await get_tree().physics_frame
		tilt_max = maxf(tilt_max, rad_to_deg(acos(clampf(c.global_basis.y.y, -1.0, 1.0))))
		yaw_accum += angle_difference(prev, c.rotation.y)
		prev = c.rotation.y
		spd_min = minf(spd_min, (c.call("get_telemetry") as Dictionary)["speed_ms"] as float)
	_rec("car_turn_30kmh", tilt_max < 20.0 and absf(rad_to_deg(yaw_accum)) > 60.0 and c.global_basis.y.y > 0.9,
		{"max_tilt_deg": _r(tilt_max), "yaw_turned_deg": _r(rad_to_deg(yaw_accum)), "min_speed": _r(spd_min), "yaw0": _r(yaw0)})
	await _drop(c)


func t_car_brake() -> void:
	var c := await _car_ready(160.0, 150.0)
	var z0 := c.global_position.z
	c.linear_velocity = -c.global_basis.z * 13.89
	await _frames(2)
	c.call("set_virtual_input", {"move": Vector2(0.0, 1.0)})
	var t := 0.0
	var stopped := -1.0
	for i in 400:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if (c.call("get_telemetry") as Dictionary)["speed_ms"] as float < 0.3:
			stopped = t
			break
	var dist := absf(c.global_position.z - z0)
	_rec("car_brake_50kmh", stopped > 0.0 and stopped < 4.5 and dist < 25.0, {"stop_time": _r(stopped), "dist_m": _r(dist)})
	await _drop(c)


func _car_wall(name: String, x: float, wall_face_z: float) -> void:
	var c := await _car_ready(x, 40.0)
	c.linear_velocity = -c.global_basis.z * 13.89
	c.call("set_virtual_input", {"move": Vector2(0.0, -0.4)})
	var st := {"min_z": 99.0, "imp": 0.0, "prev": 13.89}
	await _run(240, func() -> void:
		st["min_z"] = minf(st["min_z"] as float, c.global_position.z)
		var s: float = c.linear_velocity.length()
		if (st["prev"] as float) - s > 3.0:
			st["imp"] = maxf(st["imp"] as float, st["prev"] as float)
		st["prev"] = s)
	var min_z: float = st["min_z"]
	var impact_speed: float = st["imp"]
	var end_speed: float = c.linear_velocity.length()
	_rec(name, min_z > wall_face_z + 1.5 and impact_speed > 5.0 and c.global_basis.y.y > 0.5,
		{"min_z": _r(min_z), "wall_z": wall_face_z, "speed_before_hit": _r(impact_speed), "end_speed": _r(end_speed)})
	await _drop(c)


func t_car_thick_wall() -> void:
	await _car_wall("car_thick_wall_50kmh", 30.0, 0.5)


func t_car_thin_wall() -> void:
	await _car_wall("car_thin_wall_50kmh", 60.0, 0.0)


func t_car_autopilot() -> void:
	var path := _make_path([Vector3(-150.0, 1.5, 150.0), Vector3(-150.0, 1.5, 100.0), Vector3(-130.0, 1.5, 50.0), Vector3(-130.0, 1.5, 0.0)])
	var c := _spawn(CAR, Vector3(0.0, 5.0, 190.0))
	c.call("place_on_path", path, 0.0)
	c.call("start_autopilot", path)
	await _frames(60)
	var d0 := path.curve.get_closest_offset(path.to_local(c.global_position))
	await _frames(420)
	var d1 := path.curve.get_closest_offset(path.to_local(c.global_position))
	var q := path.curve.sample_baked(d1)
	var off := Vector2(c.global_position.x - q.x, c.global_position.z - q.z).length()
	_rec("car_autopilot", d1 - d0 > 40.0 and off < 3.5 and c.global_basis.y.y > 0.9, {"progress_m": _r(d1 - d0), "off_path_m": _r(off)})
	await _drop(c)
	path.queue_free()


# ---------------------------------------------------------------- drone

func t_drone_soft_hit() -> void:
	var d := _spawn(DRONE, Vector3(90.0, 3.0, 12.0))
	await _frames(10)
	d.set("velocity", Vector3(0.0, 0.0, -3.0))
	d.call("set_virtual_input", {"move": Vector2(0.0, -0.19)})
	var st := {"min_z": 99.0}
	await _run(300, func() -> void: st["min_z"] = minf(st["min_z"] as float, d.global_position.z))
	var min_z: float = st["min_z"]
	var tel := d.call("get_telemetry") as Dictionary
	_rec("drone_soft_hit_bounces", not (tel["crashed"] as bool) and min_z > 0.0, {"crashed": tel["crashed"], "min_z": _r(min_z), "impact": _r(d.get("last_impact") as float)})
	await _drop(d)


func t_drone_crash() -> void:
	var d := _spawn(DRONE, Vector3(90.0, 3.0, 30.0))
	await _frames(100)                       # > 1 s so a safe point exists
	d.set("velocity", Vector3(0.0, 0.0, -15.0))
	d.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	var st := {"min_z": 99.0, "imp": 0.0}
	await _run(150, func() -> void:
		st["min_z"] = minf(st["min_z"] as float, d.global_position.z)
		st["imp"] = maxf(st["imp"] as float, d.get("last_impact") as float))
	var min_z: float = st["min_z"]
	var impact_v: float = st["imp"]
	var tel := d.call("get_telemetry") as Dictionary
	var crashed: bool = tel["crashed"]
	var warn: String = tel["warning"]
	var y_end := d.global_position.y
	d.call("reset_rig")
	await _frames(5)
	var tel2 := d.call("get_telemetry") as Dictionary
	var back := d.global_position
	_rec("drone_crash_15ms", crashed and warn == "CRASH" and min_z > 0.0 and impact_v > 6.5 and y_end < 3.0 \
			and not (tel2["crashed"] as bool) and back.z > 1.0,
		{"crashed": crashed, "warning": warn, "min_z": _r(min_z), "impact": _r(impact_v), "fell_to_y": _r(y_end), "reset_pos": back})
	await _drop(d)


# ---------------------------------------------------------------- props

func t_props() -> void:
	await _frames(120)
	var base_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	print("[phys] baseline physics ms (no props): ", _r(base_ms))
	var sp := PropSpawner.new()
	get_parent().add_child(sp)
	sp.rng.seed = 7
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var kinds := PropSpawner.kinds()
	var all: Array[RigidBody3D] = []
	for i in int(_args.get("count", "200")):
		var pos := Vector3(130.0 + rng.randf_range(-5.0, 5.0), rng.randf_range(1.0, 4.0), -60.0 + rng.randf_range(-5.0, 5.0))
		var basis := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		var rb := sp.spawn(String(_args.get("kind", kinds[i % kinds.size()] as String)), Transform3D(basis, pos))
		all.append(rb)
		if _args.has("nointerp"):
			rb.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		if _args.has("freeze"):
			rb.freeze = true
	var ms: Array[float] = []
	var awake_at_5s := 0
	var slept_at := -1.0
	for i in 480:
		await get_tree().physics_frame
		ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		if false:
			print("[phys] dbg f", i, " ms ", _r(ms[ms.size() - 1]), " active ", Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), " pairs ", Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS))
		if slept_at < 0.0 and i % 15 == 0:
			var awake := 0
			for rb in all:
				if not rb.sleeping:
					awake += 1
			if awake == 0:
				slept_at = (i + 1) / 60.0
	for rb in all:
		if not rb.sleeping:
			awake_at_5s += 1
	var sorted := ms.duplicate()
	sorted.sort()
	var mean := 0.0
	for v in ms:
		mean += v
	mean /= ms.size()
	var p95: float = sorted[int(sorted.size() * 0.95)]
	var median: float = sorted[sorted.size() / 2]
	var below := 0
	for rb in all:
		if rb.global_position.y < -0.5:
			below += 1
	_rec("props_200_settle_sleep", slept_at > 0.0 and slept_at <= 5.5 and awake_at_5s == 0 and below == 0 and median <= 2.0,
		{"awake_after_5.5s": awake_at_5s, "all_asleep_at_s": _r(slept_at), "fell_through": below, "phys_ms_mean": _r(mean), "phys_ms_median": _r(median), "phys_ms_p95": _r(p95), "phys_ms_max": _r(sorted.back() as float)})
	sp.queue_free()
	await _frames(2)




# ---------------------------------------------------------------- breakables

func _lamps(points: Array[Vector3]) -> BreakableField:
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.07
	cm.height = 7.2
	var xfs: Array[Transform3D] = []
	for p in points:
		xfs.append(Transform3D(Basis(), p))
	return BreakableField.make(get_parent(), "lamp", cm, StandardMaterial3D.new(), xfs)


func t_lamp_slow_car() -> void:
	var f := _lamps([Vector3(150.0, 0.0, 0.0)])
	var c := await _car_ready(150.0, 14.0)
	c.linear_velocity = -c.global_basis.z * 2.78
	var st := {"min_z": 99.0}
	await _run(360, func() -> void:
		st["min_z"] = minf(st["min_z"] as float, c.global_position.z)
		var thr := clampf((2.78 - c.linear_velocity.length()) * 0.8, 0.0, 1.0)
		c.call("set_virtual_input", {"move": Vector2(0.0, -thr)}))
	var spd: float = c.linear_velocity.length()
	_rec("lamp_car_10kmh_solid", not f.is_broken(0) and spd < 1.0 and (st["min_z"] as float) > 1.5 and (st["min_z"] as float) < 4.0,
		{"broken": f.is_broken(0), "end_speed": _r(spd), "min_z": _r(st["min_z"] as float)})
	await _drop(c)
	f.queue_free()


func t_lamp_fast_car() -> void:
	var f := _lamps([Vector3(170.0, 0.0, 0.0)])
	var c := await _car_ready(170.0, 40.0)
	c.linear_velocity = -c.global_basis.z * 13.89
	c.call("set_virtual_input", {"move": Vector2(0.0, -0.4)})
	var st := {"broke_at": -1, "min_after": 99.0, "i": 0, "pre": 13.89}
	await _run(200, func() -> void:
		st["i"] = (st["i"] as int) + 1
		var s: float = c.linear_velocity.length()
		if (st["broke_at"] as int) < 0:
			if f.is_broken(0):
				st["broke_at"] = st["i"]
			else:
				st["pre"] = s
		elif (st["i"] as int) - (st["broke_at"] as int) < 30:
			st["min_after"] = minf(st["min_after"] as float, s))
	await _frames(120)
	var deb := f.last_debris
	var tilt := 1.0
	if deb:
		tilt = deb.global_basis.y.y
	var keep := (st["min_after"] as float) / maxf(st["pre"] as float, 0.1)
	_rec("lamp_car_50kmh_breaks", f.is_broken(0) and keep >= 0.6 and tilt < 0.5 and c.global_basis.y.y > 0.8,
		{"broken": f.is_broken(0), "speed_kept": _r(keep), "pre": _r(st["pre"] as float), "debris_up_y": _r(tilt), "car_up": _r(c.global_basis.y.y)})
	await _drop(c)
	f.queue_free()


func t_lamp_drone() -> void:
	var f := _lamps([Vector3(110.0, 0.0, 0.0)])
	var d := _spawn(DRONE, Vector3(110.0, 3.0, 25.0))
	await _frames(20)
	d.set("velocity", Vector3(0.0, 0.0, -15.0))
	d.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
	var st := {"min_z": 99.0}
	await _run(120, func() -> void: st["min_z"] = minf(st["min_z"] as float, d.global_position.z))
	var crashed: bool = (d.call("get_telemetry") as Dictionary)["crashed"]
	_rec("lamp_drone_15ms_crash", crashed and (st["min_z"] as float) > -0.05 and not f.is_broken(0),
		{"crashed": crashed, "min_z": _r(st["min_z"] as float), "lamp_broken": f.is_broken(0)})
	await _drop(d)
	f.queue_free()


func t_lamp_chain_70() -> void:
	var pts: Array[Vector3] = []
	for i in 70:
		pts.append(Vector3(-180.0 + (i % 10) * 4.0, 0.0, -100.0 - (i / 10) * 4.0))
	var f := _lamps(pts)
	await _frames(30)
	var ms: Array[float] = []
	var n := 0
	for fr in 14:
		for k in 5:
			if n < 70:
				f.break_instance(n, Vector3(0.0, 0.0, -14.0))
				n += 1
		await get_tree().physics_frame
	for fr in 150:
		await get_tree().physics_frame
		ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	ms.sort()
	var med: float = ms[ms.size() / 2]
	var live := BreakableField.live_debris()
	_rec("lamp_chain_70_breaks", f.broken_count == 70 and live <= BreakableField.MAX_DEBRIS and med <= 2.0,
		{"broken": f.broken_count, "live_debris": live, "phys_ms_median": _r(med), "phys_ms_max": _r(ms.back() as float)})
# ---------------------------------------------------------------- output

func _finish(timeout: bool) -> void:
	set_process(false)
	var all_ok := not timeout
	for r in results:
		if not (r["pass"] as bool):
			all_ok = false
	var out := {"all_pass": all_ok, "timeout": timeout, "real_seconds": _r((Time.get_ticks_msec() - _t0) / 1000.0),
		"time_scale": Engine.time_scale, "tests": results}
	var path := ProjectSettings.globalize_path("res://").path_join("../shots/physics_tests.json").simplify_path()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("[phys] %s: %d tests, written to %s" % ["ALL PASS" if all_ok else "FAILURES", results.size(), path])
	Engine.time_scale = 1.0
	get_tree().quit(0 if all_ok else 1)
