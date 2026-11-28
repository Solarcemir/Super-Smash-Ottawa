extends Node
## Command-line tools for agents (autoload "Cli"): screenshots, camera placement, benchmarks.
## Arguments go after "--" (see tools/godot.sh). Paths are relative to game/.
##   --shot=../shots/a.png     save the final composited frame (what the player sees)
##   --shot-raw=../shots/b.png save the clean 3D frame from the feed SubViewport (group "feed_viewport")
##   --wait=150                frames to wait before the shot (lets exposure, TAA, GI settle)
##   --cam=bench:0.35          put the rig/camera on the Path3D in group "bench_path" at 35% of its length
##   --cam=spawn               put the rig/camera at the Marker3D named SpawnPoint
##   --cam=at:x,y,z,yaw        put the rig/camera at level coordinates, yaw in degrees (0 = north)
##   --signal=0.4              force feed signal quality (node in group "feed", property forced_signal)
##   --bench=20 --out=../shots/bench.json   fly the bench path for 20 s with vsync off, write timings
##   --timeout=90              hard quit after N seconds (default 90)
## With no arguments this node does nothing.

var args := {}
var _tool_mode := false
var _frames := 0
var _elapsed := 0.0
var _done_shot := false
var _bench_len := 0.0
var _bench_t := 0.0
var _bench_path: Path3D
var _bench_cam: Node3D
var _ms: PackedFloat32Array = []
var _gpu: Dictionary = {}  # viewport name -> PackedFloat32Array
var _draws: PackedFloat32Array = []
var _prims: PackedFloat32Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	# Tool mode only for tool actions. Game arguments (--level, --rig, --city, --profile) must never
	# arm the safety timeout: that bug closed real play sessions after 90 s.
	for k in ["shot", "shot-raw", "bench", "edge-test", "timeout"]:
		if args.has(k):
			_tool_mode = true
	if not _tool_mode:
		set_process(false)
		if not (args.has("signal") or args.has("cam")):
			return
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("[cli] adapter: %s | %s | args %s" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_api_version(), args])
	if args.has("bench") or args.has("novsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0  # benchmarks measure the real limit (the game caps at 90 to keep laptops cool)
	_bench_len = float(args.get("bench", "0"))
	# Let the scene finish loading before we touch it (the launcher switches scenes on its first frame).
	await get_tree().process_frame
	var guard := 0
	while guard < 600 and (get_tree().current_scene == null or get_tree().current_scene.name == "Launcher"):
		guard += 1
		await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	if args.has("signal"):
		for f in get_tree().get_nodes_in_group("feed"):
			f.set("forced_signal", float(args["signal"]))
	if args.has("cam"):
		_place_camera(args["cam"])
	if _bench_len > 0.0:
		_start_bench()
	if args.has("edge-test"):
		_edge_test(float(args["edge-test"]))


## --edge-test=<seconds>: put the rig 8 m from the east map edge facing out, push forward at full
## input, and report whether it stayed inside the map walls and above the floor (main.gd bounds).
func _edge_test(seconds: float) -> void:
	var main := get_tree().current_scene
	var rg := _find_rig()
	var r: Rect2 = main.get("_bounds") if main else Rect2()
	if rg == null or r.size == Vector2.ZERO:
		print("[cli] edge-test: no rig or no map bounds")
		get_tree().quit(2)
		return
	main.call("_teleport_rig", Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(r.end.x - 8.0, rg.global_position.y + 30.0, r.get_center().y)))
	await get_tree().create_timer(0.5).timeout
	if rg.has_method("set_virtual_input"):
		rg.set_virtual_input({"move": Vector2(0.0, -1.0), "sprint": true, "up": 0.0})
	await get_tree().create_timer(seconds).timeout
	var p := rg.global_position
	var floor_y: float = main.get("_floor_y")
	var ok := p.x <= r.end.x + 1.0 and p.y > floor_y
	print("[cli] edge-test %s: x=%.1f limit=%.1f y=%.1f floor=%.1f -> %s" % [main.get("rig_kind"), p.x, r.end.x, p.y, floor_y, "PASS" if ok else "FAIL"])
	get_tree().quit(0 if ok else 1)


func _process(delta: float) -> void:
	_frames += 1
	_elapsed += delta
	if _tool_mode and _elapsed > float(args.get("timeout", "90")):
		push_warning("[cli] timeout, quitting")
		get_tree().quit(3)
		return
	if _bench_len > 0.0:
		_bench_step(delta)
		return
	if not _done_shot and _frames >= int(args.get("wait", "150")) and (args.has("shot") or args.has("shot-raw")):
		_done_shot = true
		await RenderingServer.frame_post_draw
		_take_shots()
		get_tree().quit()


# ---------------------------------------------------------------- camera

func _find_rig() -> Node3D:
	var rigs := get_tree().get_nodes_in_group("rig")
	return rigs[0] if rigs.size() > 0 else null


func _find_current_camera() -> Camera3D:
	for c in get_tree().root.find_children("*", "Camera3D", true, false):
		if (c as Camera3D).is_current():
			return c
	return null


func _find_bench_path() -> Path3D:
	var paths := get_tree().get_nodes_in_group("bench_path")
	return paths[0] if paths.size() > 0 else null


func _place_camera(spec: String) -> void:
	var rig := _find_rig()
	if spec.begins_with("bench"):
		var t := float(spec.split(":")[1]) if ":" in spec else 0.0
		var path := _find_bench_path()
		if path == null:
			push_warning("[cli] no Path3D in group bench_path")
			return
		if rig and rig.has_method("place_on_path"):
			rig.place_on_path(path, t)
		else:
			var cam := _find_current_camera()
			if cam:
				_put_on_path(cam, path, t)
	elif spec.begins_with("at:"):
		# --cam=at:x,y,z,yaw_deg  (level coordinates; yaw 0 = looking north/-Z, 90 = west)
		var v := spec.substr(3).split(",")
		if v.size() >= 3:
			var pos := Vector3(float(v[0]), float(v[1]), float(v[2]))
			var yaw := deg_to_rad(float(v[3])) if v.size() >= 4 else 0.0
			var target: Node3D = rig if rig else _find_current_camera()
			if target:
				target.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
				target.reset_physics_interpolation()
				if target is CharacterBody3D:
					(target as CharacterBody3D).velocity = Vector3.ZERO
	elif spec == "spawn":
		var spawn := get_tree().root.find_child("SpawnPoint", true, false) as Node3D
		var target: Node3D = rig if rig else _find_current_camera()
		if spawn and target:
			target.global_transform = spawn.global_transform


static func path_frame(path: Path3D, t: float) -> Transform3D:
	var curve := path.curve
	var length := curve.get_baked_length()
	var d := clampf(t, 0.0, 1.0) * length
	var p := path.to_global(curve.sample_baked(d, true))
	var ahead := path.to_global(curve.sample_baked(minf(d + 4.0, length), true))
	if ahead.distance_to(p) < 0.01:
		ahead = p + Vector3.FORWARD
	return Transform3D(Basis.looking_at(ahead - p, Vector3.UP), p)


func _put_on_path(node: Node3D, path: Path3D, t: float) -> void:
	node.global_transform = path_frame(path, t)


# ---------------------------------------------------------------- shots

func _resolve(p: String) -> String:
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://").path_join(p).simplify_path()


func _take_shots() -> void:
	if args.has("shot"):
		var img := get_viewport().get_texture().get_image()
		var out := _resolve(args["shot"])
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		img.save_png(out)
		print("[cli] shot saved: ", out, " ", img.get_size())
	if args.has("shot-raw"):
		var vps := get_tree().get_nodes_in_group("feed_viewport")
		if vps.is_empty():
			push_warning("[cli] no SubViewport in group feed_viewport; raw shot skipped")
		else:
			var img2 := (vps[0] as SubViewport).get_texture().get_image()
			var out2 := _resolve(args["shot-raw"])
			DirAccess.make_dir_recursive_absolute(out2.get_base_dir())
			img2.save_png(out2)
			print("[cli] raw shot saved: ", out2, " ", img2.get_size())


# ---------------------------------------------------------------- bench

func _all_viewports() -> Array:
	var list: Array = [get_tree().root]
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		list.append(v)
	return list


func _start_bench() -> void:
	_bench_path = _find_bench_path()
	var rig := _find_rig()
	if rig and rig.has_method("start_autopilot") and _bench_path:
		rig.start_autopilot(_bench_path)
	elif _bench_path:
		_bench_cam = _find_current_camera()
	for v in _all_viewports():
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
		_gpu[str(v.name)] = PackedFloat32Array()
	print("[cli] bench start, %s s, path: %s" % [_bench_len, _bench_path != null])


func _bench_step(delta: float) -> void:
	_bench_t += delta
	if _bench_cam and _bench_path:
		var length := _bench_path.curve.get_baked_length()
		var t := fmod(_bench_t * 7.0, length) / length
		_put_on_path(_bench_cam, _bench_path, t)
	if _bench_t < 2.0:
		return  # warm-up: shader compiles, exposure settling
	_ms.append(delta * 1000.0)
	for v in _all_viewports():
		var key := str(v.name)
		if _gpu.has(key):
			_gpu[key].append(RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid()))
	_draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if _bench_t >= _bench_len + 2.0:
		_finish_bench()


var _proc := PackedFloat32Array()
var _phys := PackedFloat32Array()


func _feed_scale() -> float:
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		if (v as SubViewport).scaling_3d_mode != Viewport.SCALING_3D_MODE_BILINEAR or (v as SubViewport).scaling_3d_scale < 1.0:
			return snappedf((v as SubViewport).scaling_3d_scale, 0.01)
	return 1.0


static func _avg(a: PackedFloat32Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += x
	return s / a.size()


static func _pct(a: PackedFloat32Array, q: float) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return b[clampi(int(q * (b.size() - 1)), 0, b.size() - 1)]


func _finish_bench() -> void:
	_bench_len = 0.0
	var gpu := {}
	for k in _gpu:
		gpu[k] = snappedf(_avg(_gpu[k]), 0.01)
	var internal := []
	for v in get_tree().root.find_children("*", "SubViewport", true, false):
		internal.append({"name": str(v.name), "size": [v.size.x, v.size.y]})
	var report := {
		"adapter": RenderingServer.get_video_adapter_name(),
		"window": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"subviewports": internal,
		"frames": _ms.size(),
		"avg_fps": snappedf(1000.0 / maxf(_avg(_ms), 0.001), 0.1),
		"avg_ms": snappedf(_avg(_ms), 0.01),
		"p95_ms": snappedf(_pct(_ms, 0.95), 0.01),
		"p99_ms": snappedf(_pct(_ms, 0.99), 0.01),
		"max_ms": snappedf(_pct(_ms, 1.0), 0.01),
		"gpu_ms_avg": gpu,
		"draw_calls_avg": int(_avg(_draws)),
		"primitives_avg": int(_avg(_prims)),
		"cpu_process_ms_avg": snappedf(_avg(_proc), 0.01),   # scripts + scene _process (main thread)
		"cpu_physics_ms_avg": snappedf(_avg(_phys), 0.01),   # _physics_process + physics step
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"render_scale": _feed_scale(),
		"vram_mb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"texture_mb": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0),
		"static_mem_mb": int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
	}
	var text := JSON.stringify(report, "  ")
	print("[cli] bench result:\n", text)
	if args.has("out"):
		var out := _resolve(args["out"])
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(text)
		f.close()
	if args.has("shot") or args.has("shot-raw"):
		await RenderingServer.frame_post_draw
		_take_shots()
	get_tree().quit()
