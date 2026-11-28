extends Node
## Wires the game together: Feed (analog camera layer) hosts the Level and the active rig.
## Every part is optional so the game still runs while pieces are being built.
## User args (after "--"):  --level=forest|city|res://path.tscn   --rig=drone|walker|car
## The city level reads its own --city=<name> argument.
## Tab cycles rigs (drone -> walker -> car) at the current position.

const FEED_SCENE := "res://signal/feed.tscn"
const LEVELS := {
	"forest": "res://world/forest_level.tscn",
	"city": "res://world/city/city_level.tscn",
}
const RIGS := {
	"drone": "res://core/drone_rig.tscn",
	"walker": "res://physics/walker/walker_rig.tscn",
	"car": "res://physics/vehicle/car_rig.tscn",
}
const RIG_ORDER: Array[String] = ["drone", "walker", "car"]
## Each rig is seen through the camera it would really carry (overridable with --profile=<name>).
const RIG_PROFILES := {"drone": "vtx_analog", "walker": "bodycam", "car": "dashcam"}
const WORLD_STATIC_MASK := 1  # physics layer 1 = world_static
const BOUNDARY_BIT := 1 << 8   # physics layer 9 = boundary (invisible map walls; walker + car only)
const WALL_MARGIN := 4.0       # metres inside the terrain edge
const PILOT_EYE := 1.7         # the drone's video receiver is on the pilot's head

var feed: Node
var level: Node3D
var rig: Node3D
var rig_kind := "drone"
var _host: Node
var _bounds := Rect2()        # playable XZ area (position = min x/z); empty when unknown
var _floor_y := -1.0e9        # below this the rig fell out of the world
var _spawn_xform := Transform3D.IDENTITY
var _last_good := Transform3D.IDENTITY
var _good_clock := 0.0
var _pilot: Node3D            # where the drone pilot stands = signal origin
var _cinematic := false       # V toggles a clean filmic camera instead of the rig's own device


## The rig's real device (VTX, bodycam, dashcam) or, with V, a clean cinematic camera.
func _apply_camera_profile() -> void:
	if feed and feed.has_method("set_profile_name"):
		feed.set_profile_name("cinematic" if _cinematic else RIG_PROFILES.get(rig_kind, "vtx_analog"))


func _ready() -> void:
	var args := _user_args()
	_host = self
	if ResourceLoader.exists(FEED_SCENE):
		feed = (load(FEED_SCENE) as PackedScene).instantiate()
		add_child(feed)
		_host = feed.get_world_root()
	var quality := Quality.pick(args.get("quality", "auto"))
	Quality.apply(quality, feed)
	# Auto mode: if a level is too heavy for ultra even at the lowest render scale, use high there.
	if feed and quality == "ultra" and not args.has("quality"):
		feed.set("overbudget_callback", func() -> void: Quality.apply("high", feed))

	var level_path: String = args.get("level", "forest")
	level_path = LEVELS.get(level_path, level_path)
	if ResourceLoader.exists(level_path):
		level = (load(level_path) as PackedScene).instantiate()
		_host.add_child(level)
		# Levels ship a DebugCamera for standalone runs; the rig's camera replaces it here.
		var dbg := level.find_child("DebugCamera", true, false)
		if dbg:
			dbg.queue_free()
	else:
		push_warning("[main] level not found: %s" % level_path)

	if level and level.has_method("get_attribution"):
		_show_attribution(level.get_attribution())
	_set_geo_origin()

	_setup_bounds()
	# Run after the rigs each physics tick so the geofence sees their final position.
	process_physics_priority = 100

	var spawn := level.find_child("SpawnPoint", true, false) as Node3D if level else null
	var start := spawn.global_transform if spawn else Transform3D.IDENTITY
	_spawn_xform = start
	_last_good = start
	_pilot = Node3D.new()
	_pilot.name = "PilotAntenna"
	_host.add_child(_pilot)
	_spawn_rig(args.get("rig", "drone"), start)


## Playable area = the terrain's HeightMapShape3D (both forest and city levels have one).
## Builds invisible walls just inside its edge and a floor below which the rig is rescued.
func _setup_bounds() -> void:
	if level == null:
		return
	var hs_node: CollisionShape3D = null
	for n in level.find_children("*", "CollisionShape3D", true, false):
		if (n as CollisionShape3D).shape is HeightMapShape3D:
			hs_node = n
			break
	if hs_node == null:
		push_warning("[main] no terrain heightmap: map walls disabled")
		return
	var hs := hs_node.shape as HeightMapShape3D
	var t := hs_node.global_transform
	var half := Vector2((hs.map_width - 1) * t.basis.x.length(), (hs.map_depth - 1) * t.basis.z.length()) * 0.5
	half -= Vector2(WALL_MARGIN, WALL_MARGIN)
	_bounds = Rect2(t.origin.x - half.x, t.origin.z - half.y, half.x * 2.0, half.y * 2.0)
	var lo := INF
	for h in hs.map_data:
		lo = minf(lo, h)
	_floor_y = t.origin.y + lo * t.basis.y.length() - 30.0

	var body := StaticBody3D.new()
	body.name = "MapWalls"
	body.collision_layer = BOUNDARY_BIT
	body.collision_mask = 0
	var th := 4.0
	var tall := 6000.0
	var c := _bounds.get_center()
	var walls := [
		[Vector3(_bounds.position.x - th * 0.5, 0.0, c.y), Vector3(th, tall, _bounds.size.y + th * 2.0)],
		[Vector3(_bounds.end.x + th * 0.5, 0.0, c.y), Vector3(th, tall, _bounds.size.y + th * 2.0)],
		[Vector3(c.x, 0.0, _bounds.position.y - th * 0.5), Vector3(_bounds.size.x + th * 2.0, tall, th)],
		[Vector3(c.x, 0.0, _bounds.end.y + th * 0.5), Vector3(_bounds.size.x + th * 2.0, tall, th)],
	]
	for w in walls:
		var box := BoxShape3D.new()
		box.size = w[1]
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.position = w[0]
		body.add_child(cs)
	_host.add_child(body)
	print("[main] map walls: x %.0f..%.0f  z %.0f..%.0f  floor %.0f" % [_bounds.position.x, _bounds.end.x, _bounds.position.y, _bounds.end.y, _floor_y])


func _physics_process(delta: float) -> void:
	if rig == null or not is_instance_valid(rig) or _bounds.size == Vector2.ZERO:
		return
	var p := rig.global_position
	# Safety net: whatever happened (glitch, gap, spawn bug), never fall forever.
	if p.y < _floor_y:
		push_warning("[main] rig rescued (fell out of the world at %s)" % p)
		_teleport_rig(_last_good if _last_good.origin.y > _floor_y else _spawn_xform)
		return
	# Drone geofence: slide along the edge instead of crashing into an invisible wall.
	if rig_kind == "drone":
		var cx := clampf(p.x, _bounds.position.x, _bounds.end.x)
		var cz := clampf(p.z, _bounds.position.y, _bounds.end.y)
		if cx != p.x or cz != p.z:
			rig.global_position = Vector3(cx, p.y, cz)
			if rig is CharacterBody3D:
				var v := (rig as CharacterBody3D).velocity
				(rig as CharacterBody3D).velocity = Vector3(0.0 if cx != p.x else v.x, v.y, 0.0 if cz != p.z else v.z)
	# Remember a recent good spot (inside the map, well above the floor) for rescues.
	_good_clock += delta
	if _good_clock > 0.5 and _bounds.has_point(Vector2(p.x, p.z)) and p.y > _floor_y + 25.0:
		_good_clock = 0.0
		_last_good = Transform3D(Basis(Vector3.UP, rig.global_rotation.y), p + Vector3.UP * 0.5)


## Rig-agnostic teleport: works for CharacterBody3D (drone, walker) and RigidBody3D (car).
func _teleport_rig(xform: Transform3D) -> void:
	var at := xform
	if rig_kind != "drone":
		var ground: Variant = _ground_below(at.origin)
		if ground != null:
			at.origin = (ground as Vector3) + Vector3.UP * 0.6
	rig.global_transform = Transform3D(Basis(Vector3.UP, at.basis.get_euler().y), at.origin)
	if rig is CharacterBody3D:
		(rig as CharacterBody3D).velocity = Vector3.ZERO
	elif rig is RigidBody3D:
		(rig as RigidBody3D).linear_velocity = Vector3.ZERO
		(rig as RigidBody3D).angular_velocity = Vector3.ZERO
	rig.reset_physics_interpolation()


## Real cities expose get_city_meta() with center_lat/center_lon: the feed turns positions into GPS readouts.
func _set_geo_origin() -> void:
	if feed == null or level == null or not level.has_method("get_city_meta"):
		return
	var meta: Variant = level.get_city_meta()
	if not (meta is Dictionary):
		return
	var lat := float(meta.get("center_lat", 0.0))
	var lon := float(meta.get("center_lon", 0.0))
	if lat != 0.0 or lon != 0.0:
		feed.set("geo_origin", Vector2(lat, lon))
		feed.set("geo_valid", true)


## Open-data licences (OpenStreetMap ODbL) require visible credit. Drawn crisp, outside the analog feed.
func _show_attribution(text: String) -> void:
	if text.is_empty():
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
	label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(label)
	add_child(layer)


func _user_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


func _spawn_rig(kind: String, at: Transform3D) -> void:
	var path: String = RIGS.get(kind, "")
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("[main] rig not available: %s" % kind)
		if rig:
			return
		kind = "drone"
		path = RIGS["drone"]
	if rig:
		rig.queue_free()
		rig = null
	rig_kind = kind
	rig = (load(path) as PackedScene).instantiate()
	_host.add_child(rig)
	# Ground rigs start on the ground under the requested point, facing the same way.
	if kind != "drone":
		var ground: Variant = _ground_below(at.origin)
		if ground != null:
			at.origin = ground + Vector3.UP * 0.6
	rig.global_transform = Transform3D(Basis(Vector3.UP, at.basis.get_euler().y), at.origin)
	rig.reset_physics_interpolation()
	# Ground rigs collide with the invisible map walls; the drone gets a soft geofence instead
	# (an invisible wall would register as a crash).
	if kind != "drone" and "collision_mask" in rig:
		rig.set("collision_mask", int(rig.get("collision_mask")) | BOUNDARY_BIT)
	# A real FPV pilot launches from where they stand: the video receiver (signal origin) is there,
	# so the picture starts clean and degrades with distance and buildings, not from the first frame.
	if kind == "drone" and _pilot:
		var ground: Variant = _ground_below(at.origin)
		_pilot.global_position = (ground as Vector3 if ground != null else at.origin) + Vector3.UP * PILOT_EYE
	if feed and feed.has_method("set_tracking"):
		feed.set_tracking(rig, _pilot)
	_apply_camera_profile()


func _ground_below(p: Vector3) -> Variant:
	# The feed's SubViewport has its own World3D, so query through the host node, not the root viewport.
	var world: World3D = (_host as Node3D).get_world_3d() if _host is Node3D else get_viewport().world_3d
	var space := world.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 50.0, p + Vector3.DOWN * 500.0, WORLD_STATIC_MASK)
	var hit := space.intersect_ray(q)
	return hit.position if hit else null


func _cycle_rig() -> void:
	var i := RIG_ORDER.find(rig_kind)
	for step in range(1, RIG_ORDER.size() + 1):
		var next := RIG_ORDER[(i + step) % RIG_ORDER.size()]
		if ResourceLoader.exists(RIGS[next]):
			var at := rig.global_transform if rig else Transform3D.IDENTITY
			if next == "drone":
				at.origin += Vector3.UP * 2.0
			_spawn_rig(next, at)
			return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		# First Esc frees the mouse, second Esc quits.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			get_tree().quit()
		return
	if event.is_action_pressed("switch_rig"):
		_cycle_rig()
		return
	if event.is_action_pressed("cycle_camera"):
		_cinematic = not _cinematic
		_apply_camera_profile()
		return
	# Rigs sit inside the feed's SubViewport, which gets no input events: forward them.
	if rig and rig.has_method("handle_input"):
		rig.handle_input(event)
