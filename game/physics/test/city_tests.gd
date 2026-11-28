extends Node
## Physics compatibility check against the real city level (same scene main.gd loads).
## Run: tools/godot.sh run res://physics/test/city_tests.tscn --resolution 960x540 -- --city=ottawa
## Writes shots/physics_city_tests.json. Args: --city=<name> --only=a,b
## Candidates come from city.json (roads: t, w, p). Sidewalk surface = terrain + 0.25, road = terrain + ~0.07.

const WALKER := "res://physics/walker/walker_rig.tscn"
const CAR := "res://physics/vehicle/car_rig.tscn"
const DRONE := "res://core/drone_rig.tscn"
const SIDEWALK := {"trunk": 3.0, "primary": 3.0, "secondary": 3.0, "tertiary": 2.6, "residential": 2.2, "unclassified": 2.2, "living_street": 2.2}

var results: Array[Dictionary] = []
var level: Node3D
var d: CityData
var stats := {}
var _args := {}
var _only: Array = []
var _t0 := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	if _args.has("only"):
		_only = String(_args["only"]).split(",")
	var cli := get_node_or_null("/root/Cli")
	if cli:
		cli.set_process(false)
	_rng.seed = 5
	_t0 = Time.get_ticks_msec()
	var scene := load("res://world/city/city_level.tscn") as PackedScene
	level = scene.instantiate() as Node3D
	add_child(level)
	await get_tree().physics_frame
	await get_tree().physics_frame
	stats["load_ms"] = Time.get_ticks_msec() - _t0
	d = level.get("d") as CityData
	await _frames(60)
	var base: Array[float] = []
	for i in 60:
		await get_tree().physics_frame
		base.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	base.sort()
	stats["idle_phys_ms_median"] = _r(base[base.size() / 2])
	for t in [t_walker_sidewalk, t_walker_curb, t_car_roads, t_drone_facades, t_car_lamps]:
		var nm: String = String(t.get_method()).trim_prefix("t_")
		if _only.is_empty() or _only.has(nm):
			await t.call()
	_finish()


func _process(_dt: float) -> void:
	if (Time.get_ticks_msec() - _t0) / 1000.0 > float(_args.get("timeout", "400")):
		push_error("[city-phys] watchdog")
		_finish()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _rec(name: String, ok: bool, info: Dictionary) -> void:
	results.append({"name": name, "pass": ok, "info": info})
	print("[city-phys] %s %s %s" % ["PASS" if ok else "FAIL", name, JSON.stringify(info)])


func _r(v: float) -> float:
	return snappedf(v, 0.001)


func _spawn(path: String, pos: Vector3, yaw: float) -> Node3D:
	var r := (load(path) as PackedScene).instantiate() as Node3D
	add_child(r)
	r.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	r.reset_physics_interpolation()
	return r


func _drop(r: Node3D) -> void:
	r.queue_free()
	await _frames(2)


## Highest world_static surface under (x, z) looking down from `from_y`.
func _surface(x: float, z: float, from_y: float = 400.0) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -50.0, z), PhysicsLayers.WORLD_STATIC)
	var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
	return (hit.position as Vector3) if not hit.is_empty() else null


## Straight road segments: {a, b, dir, nrm, w, t, len}. City coords: x = east, y(2D) = z.
func _road_candidates(types: Array, min_len: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for rd in d.roads:
		var t: String = rd["t"]
		if not types.has(t) or rd.has("b"):
			continue
		var pts: Array = rd["p"]
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1])
			var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var l := a.distance_to(b)
			if l < min_len:
				continue
			var dir := (b - a) / l
			out.append({"a": a, "b": b, "dir": dir, "nrm": Vector2(-dir.y, dir.x), "w": float(rd["w"]), "t": t, "len": l})
	out.shuffle()
	return out


func _terrain_y(p: Vector2) -> float:
	return d.height(p.x, p.y)


func _yaw(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)


func t_walker_sidewalk() -> void:
	var cands := _road_candidates(SIDEWALK.keys(), 24.0)
	var ok_n := 0
	var tried := 0
	var fails: Array = []
	for c in cands:
		if ok_n >= 10 or tried >= 40:
			break
		tried += 1
		var mid: Vector2 = (c["a"] as Vector2).lerp(c["b"] as Vector2, 0.5)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var off: float = (c["w"] as float) * 0.5 + (SIDEWALK[c["t"]] as float) * 0.5
		var p: Vector2 = mid + (c["nrm"] as Vector2) * off * side
		var expect := _terrain_y(p) + 0.25
		var top: Variant = _surface(p.x, p.y)
		if top == null or absf((top as Vector3).y - expect) > 0.12:
			continue                              # a gap/driveway/other geometry, not a sidewalk here
		var y0 := (top as Vector3).y
		var w := _spawn(WALKER, Vector3(p.x, y0 + 0.6, p.y), 0.0)
		await _frames(120)
		var y := w.global_position.y
		var ok := absf(y - y0) < 0.08
		if ok:
			ok_n += 1
		else:
			fails.append({"p": [_r(p.x), _r(p.y)], "surface_y": _r(y0), "walker_y": _r(y)})
		await _drop(w)
	_rec("city_walker_sidewalk_rest", ok_n >= 10 and fails.is_empty(), {"ok": ok_n, "tried": tried, "fails": fails})


func t_walker_curb() -> void:
	var cands := _road_candidates(SIDEWALK.keys(), 24.0)
	var ok_n := 0
	var tried := 0
	var fails: Array = []
	var rises: Array = []
	for c in cands:
		if ok_n >= 5 or tried >= 40:
			break
		tried += 1
		var mid: Vector2 = (c["a"] as Vector2).lerp(c["b"] as Vector2, 0.5)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var nrm: Vector2 = (c["nrm"] as Vector2) * side
		var half: float = (c["w"] as float) * 0.5
		var sw: float = SIDEWALK[c["t"]]
		var start := mid + nrm * (half - 1.2)
		var sw_mid := mid + nrm * (half + sw * 0.5)
		var road_top: Variant = _surface(start.x, start.y)
		var walk_top: Variant = _surface(sw_mid.x, sw_mid.y)
		if road_top == null or walk_top == null:
			continue
		var rise := (walk_top as Vector3).y - (road_top as Vector3).y
		if rise < 0.08 or rise > 0.3:
			continue                              # not a clean road->sidewalk pair
		var w := _spawn(WALKER, Vector3(start.x, (road_top as Vector3).y + 0.3, start.y), _yaw(nrm))
		await _frames(30)
		w.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
		await _frames(int((1.2 + sw * 0.5) / 1.6 * 60.0) + 40)
		var y := w.global_position.y
		var moved := Vector2(w.global_position.x - start.x, w.global_position.z - start.y).length()
		var ok := absf(y - (walk_top as Vector3).y) < 0.08 and moved > 1.5
		rises.append(_r(rise))
		if ok:
			ok_n += 1
		else:
			fails.append({"start": [_r(start.x), _r(start.y)], "rise": _r(rise), "walker_y": _r(y), "walk_y": _r((walk_top as Vector3).y), "moved": _r(moved)})
		await _drop(w)
	_rec("city_walker_curb_climb", ok_n >= 5 and fails.is_empty(), {"ok": ok_n, "tried": tried, "rises": rises, "fails": fails})


func t_car_roads() -> void:
	var cands := _road_candidates(["residential", "unclassified", "tertiary", "secondary", "primary", "trunk"], 60.0)
	var ok_n := 0
	var tried := 0
	var fails: Array = []
	var ms: Array[float] = []
	for c in cands:
		if ok_n >= 10 or tried >= 40:
			break
		tried += 1
		var a: Vector2 = (c["a"] as Vector2) + (c["dir"] as Vector2) * 6.0
		var top: Variant = _surface(a.x, a.y)
		if top == null or absf((top as Vector3).y - _terrain_y(a)) > 0.6:
			continue
		var car := _spawn(CAR, Vector3(a.x, (top as Vector3).y + 0.8, a.y), _yaw(c["dir"] as Vector2))
		await _frames(45)
		var p0 := car.global_position
		car.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
		var worst_up := 1.0
		var below := false
		for i in 240:
			await get_tree().physics_frame
			worst_up = minf(worst_up, car.global_basis.y.y)
			if car.global_position.y < _terrain_y(Vector2(car.global_position.x, car.global_position.z)) - 0.3:
				below = true
			if i % 10 == 0:
				ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		var dist := Vector2(car.global_position.x - p0.x, car.global_position.z - p0.z).length()
		var spd: float = (car.call("get_telemetry") as Dictionary)["speed_ms"]
		var ok := worst_up > 0.8 and not below and dist > 15.0 and spd > 3.0
		if ok:
			ok_n += 1
		else:
			fails.append({"start": [_r(a.x), _r(a.y)], "type": c["t"], "w": c["w"], "min_up": _r(worst_up), "below_terrain": below, "dist": _r(dist), "speed": _r(spd)})
		await _drop(car)
	ms.sort()
	stats["car_drive_phys_ms_median"] = _r(ms[ms.size() / 2]) if not ms.is_empty() else -1.0
	_rec("city_car_roads_4s", ok_n >= 10 and fails.is_empty(), {"ok": ok_n, "tried": tried, "fails": fails})


func t_drone_facades() -> void:
	var ok_n := 0
	var tried := 0
	var fails: Array = []
	var order: Array = range(d.buildings.size())
	order.shuffle()
	for bi in order:
		if ok_n >= 5 or tried >= 60:
			break
		var b: Dictionary = d.buildings[bi]
		if float(b["h"]) < 10.0:
			continue
		var ring := PackedVector2Array()
		for q in b["r"]:
			ring.append(Vector2(q[0], q[1]))
		if ring.size() < 3:
			continue
		var i := _rng.randi() % ring.size()
		var e0 := ring[i]
		var e1 := ring[(i + 1) % ring.size()]
		if e0.distance_to(e1) < 10.0:
			continue
		var mid := (e0 + e1) * 0.5
		var dir := (e1 - e0).normalized()
		var out := Vector2(-dir.y, dir.x)
		if Geometry2D.is_point_in_polygon(mid + out * 0.5, ring):
			out = -out
		var gy := _terrain_y(mid)
		var y := gy + 6.0
		var start := mid + out * 20.0
		# the approach must be clear and end on this facade
		var q := PhysicsRayQueryParameters3D.create(Vector3(start.x, y, start.y), Vector3(mid.x - out.x, y, mid.y - out.y), PhysicsLayers.WORLD_STATIC)
		var hit := get_viewport().world_3d.direct_space_state.intersect_ray(q)
		if hit.is_empty() or Vector2((hit.position as Vector3).x, (hit.position as Vector3).z).distance_to(mid) > 1.0:
			continue
		tried += 1
		var dr := _spawn(DRONE, Vector3(start.x, y, start.y), _yaw(-out))
		await _frames(30)
		dr.set("velocity", Vector3(-out.x, 0.0, -out.y) * 15.0)
		dr.call("set_virtual_input", {"move": Vector2(0.0, -1.0)})
		var inside := false
		var peak := 0.0
		for f in 150:
			await get_tree().physics_frame
			var pos := Vector2(dr.global_position.x, dr.global_position.z)
			if Geometry2D.is_point_in_polygon(pos, ring) and dr.global_position.y < gy + float(b["h"]):
				inside = true
			peak = maxf(peak, dr.get("last_impact") as float)
		var crashed: bool = (dr.call("get_telemetry") as Dictionary)["crashed"]
		if crashed and not inside:
			ok_n += 1
		else:
			fails.append({"building": b["id"], "facade_mid": [_r(mid.x), _r(mid.y)], "crashed": crashed, "tunneled": inside, "impact": _r(peak)})
		await _drop(dr)
	_rec("city_drone_facade_15ms", ok_n >= 5 and fails.is_empty(), {"ok": ok_n, "tried": tried, "fails": fails})



func t_car_lamps() -> void:
	var lamps: Array = []
	for b in get_tree().get_nodes_in_group("breakable"):
		var f := b.get_meta("bf") as BreakableField
		if f and f.kind == "lamp":
			lamps.append(b)
	lamps.shuffle()
	var ok_n := 0
	var tried := 0
	var fails: Array = []
	var kept: Array = []
	for b in lamps:
		if ok_n >= 3 or tried >= 25:
			break
		var f := b.get_meta("bf") as BreakableField
		var idx: int = b.get_meta("bi")
		var p: Vector3 = (b as Node3D).global_position
		# find an approach direction with 20 m of clear, flat run-up
		var dir := Vector2.ZERO
		for k in 8:
			var a := TAU * k / 8.0
			var cand := Vector2(cos(a), sin(a))
			var s := p + Vector3(-cand.x, 0.0, -cand.y) * 20.0
			var top: Variant = _surface(s.x, s.z)
			if top == null or absf((top as Vector3).y - p.y) > 0.6:
				continue
			var q := PhysicsRayQueryParameters3D.create(s + Vector3.UP * 0.9, p + Vector3.UP * 0.9 - Vector3(cand.x, 0.0, cand.y) * 0.5, PhysicsLayers.WORLD_STATIC)
			if get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty():
				dir = cand
				break
		if dir == Vector2.ZERO:
			continue
		tried += 1
		var s0 := p + Vector3(-dir.x, 0.0, -dir.y) * 18.0
		var top0 := _surface(s0.x, s0.z) as Vector3
		var car := _spawn(CAR, Vector3(s0.x, top0.y + 0.8, s0.z), _yaw(dir))
		await _frames(45)
		car.linear_velocity = -car.global_basis.z * 13.89
		car.call("set_virtual_input", {"move": Vector2(0.0, -0.4)})
		var st := {"min_after": 99.0, "i": 0, "at": -1}
		for fr in 150:
			await get_tree().physics_frame
			st["i"] = (st["i"] as int) + 1
			if (st["at"] as int) < 0 and f.is_broken(idx):
				st["at"] = st["i"]
			elif (st["at"] as int) >= 0 and (st["i"] as int) - (st["at"] as int) < 20:
				st["min_after"] = minf(st["min_after"] as float, car.linear_velocity.length())
		var ok := f.is_broken(idx) and car.global_basis.y.y > 0.8
		if ok:
			ok_n += 1
			kept.append(_r((st["min_after"] as float) / 13.89))
		else:
			fails.append({"lamp": [_r(p.x), _r(p.z)], "dir": [_r(dir.x), _r(dir.y)], "broken": f.is_broken(idx), "car_up": _r(car.global_basis.y.y)})
		await _drop(car)
	_rec("city_car_lamps_50kmh_break", ok_n >= 3, {"ok": ok_n, "tried": tried, "lamps_in_city": lamps.size(), "speed_kept": kept, "fails": fails})

func _finish() -> void:
	set_process(false)
	var all_ok := not results.is_empty()
	for r in results:
		if not (r["pass"] as bool):
			all_ok = false
	var out := {"city": _args.get("city", "ottawa"), "all_pass": all_ok, "stats": stats, "tests": results,
		"real_seconds": _r((Time.get_ticks_msec() - _t0) / 1000.0)}
	var path := ProjectSettings.globalize_path("res://").path_join("../shots/physics_city_tests.json").simplify_path()
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	print("[city-phys] %s %s stats %s" % ["ALL PASS" if all_ok else "FAILURES", path, JSON.stringify(stats)])
	get_tree().quit(0 if all_ok else 1)
