extends Node
## Gameplay root (docs/ARCHITECTURE.md "Scene flow"): Feed camera layer + Ottawa + fighters.
## Offline: spawns the local player. Online: the host spawns one fighter per player when that peer
## reports the session loaded, and sends every existing fighter to late joiners. Each peer simulates its
## own fighter; remote copies follow the owner's ~30 Hz state (Fighter._net_state).
## Quick-test args: --character=<id>, --host, --join=<ip or code>, --no-upnp, --quality=, --look=

const FEED_SCENE := "res://signal/feed.tscn"
const LEVEL_SCENE := "res://world/city/city_level.tscn"
const FIGHTER_SCENE := preload("res://fighters/core/fighter.tscn")
const RESPAWN_DELAY := 3.0

var feed: Node
var world_root: Node3D
var level: Node3D
var fighters: Dictionary = {}          ## peer_id -> Fighter
var local_fighter: Fighter
var camera: ActionCamera
var controller: PlayerController
var bounds := Rect2()
var floor_y := -1.0e9
var _spawns: Array[Transform3D] = []


func _ready() -> void:
	var args := _user_args()
	feed = (load(FEED_SCENE) as PackedScene).instantiate()
	add_child(feed)
	Quality.apply(Quality.pick(str(args.get("quality", "auto"))), feed)
	feed.set_profile_name("brawl")
	world_root = feed.get_world_root()

	level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	world_root.add_child(level)
	var dbg := level.find_child("DebugCamera", true, false)
	if dbg:
		dbg.queue_free()
	if level.has_method("get_attribution"):
		_show_attribution(str(level.get_attribution()))
	var b := MapBounds.build(level, world_root)
	bounds = b.rect
	floor_y = b.floor_y
	_spawns = _find_spawns()

	camera = ActionCamera.new()
	camera.name = "ActionCamera"
	world_root.add_child(camera)
	controller = PlayerController.new()
	controller.name = "PlayerController"
	controller.camera = camera
	add_child(controller)

	if args.has("character"):
		Net.local_character = str(args["character"])
	if args.has("host"):
		Net.host()
	elif args.has("join"):
		Net.join(str(args["join"]))
		await Net.connected
	Net.peer_loaded.connect(_on_peer_loaded)
	Net.player_left.connect(_on_player_left)
	Net.report_loaded()


func _user_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


# ---------------------------------------------------------------- spawning (host decides)

func _on_peer_loaded(pid: int) -> void:
	if Net.is_online() and not multiplayer.is_server():
		return
	if Net.is_online() and pid != 1:
		for existing in fighters:
			var f: Fighter = fighters[existing]
			_rpc_spawn.rpc_id(pid, existing, String(f.def.id), f.global_transform)
	_rpc_spawn.rpc(pid, Net.character_of(pid), _spawns[fighters.size() % _spawns.size()])


@rpc("authority", "call_local", "reliable")
func _rpc_spawn(pid: int, char_id: String, xf: Transform3D) -> void:
	if fighters.has(pid):
		return
	var f: Fighter = FIGHTER_SCENE.instantiate()
	f.name = "F_%d" % pid
	f.setup(CharacterDef.load_by_id(StringName(char_id)), pid)
	world_root.add_child(f)
	f.global_transform = xf
	f.net_pos = xf.origin
	f.reset_physics_interpolation()
	fighters[pid] = f
	f.knocked_out.connect(_on_knocked_out.bind(f))
	print("[session] spawned %s (%s) local=%s at %s" % [f.name, char_id, pid == multiplayer.get_unique_id(), xf.origin.snapped(Vector3.ONE * 0.1)])
	if pid == multiplayer.get_unique_id():
		local_fighter = f
		f.add_to_group("rig")  # lets tools/cli.gd place and screenshot it
		controller.fighter = f
		camera.target = f
		camera.yaw = xf.basis.get_euler().y
		feed.set_tracking(f, null)


func _on_player_left(pid: int) -> void:
	if fighters.has(pid):
		(fighters[pid] as Fighter).queue_free()
		fighters.erase(pid)


# ---------------------------------------------------------------- KO / out of bounds (host)

var _demo_t := 0.0
var _report_t := 0.0


func _physics_process(dt: float) -> void:
	_debug_tools(dt)
	if Net.is_online() and not multiplayer.is_server():
		return
	for pid in fighters:
		var f: Fighter = fighters[pid]
		if f.ko:
			continue
		var p := f.global_position
		if p.y < floor_y or p.y > 600.0:
			_respawn_now(f)


## --demo-move: the local fighter walks in circles and jumps (netcode tests without a human).
## --net-report: every 2 s print where this peer sees every fighter.
func _debug_tools(dt: float) -> void:
	if local_fighter and "--demo-move" in OS.get_cmdline_user_args():
		_demo_t += dt
		controller.enabled = false
		local_fighter.set_virtual_input({"move": Vector2(0.0, -1.0), "look_yaw": _demo_t * 0.8,
			"jump": fmod(_demo_t, 2.0) < 0.1})
	if "--net-report" in OS.get_cmdline_user_args():
		_report_t += dt
		if _report_t >= 2.0:
			_report_t = 0.0
			var parts: PackedStringArray = []
			for pid in fighters:
				parts.append("%s@%s" % [(fighters[pid] as Fighter).name, (fighters[pid] as Fighter).global_position.snapped(Vector3.ONE * 0.1)])
			print("[net-report] peer %d sees %s" % [multiplayer.get_unique_id(), ", ".join(parts)])


func _on_knocked_out(_by_peer: int, f: Fighter) -> void:
	if Net.is_online() and not multiplayer.is_server():
		return
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	if is_instance_valid(f):
		_respawn_now(f)


func _respawn_now(f: Fighter) -> void:
	f.respawn_at(_spawns[randi() % _spawns.size()])


## Spawn points: the level's SpawnPoint plus a ring around it, all dropped onto the ground.
func _find_spawns() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var sp := level.find_child("SpawnPoint", true, false) as Node3D
	var base := sp.global_transform if sp else Transform3D.IDENTITY
	var world := world_root.get_world_3d()
	for i in 8:
		var offset := Vector3(cos(i * TAU / 8.0), 0.0, sin(i * TAU / 8.0)) * (0.0 if i == 0 else 6.0)
		var p := base.origin + offset
		var g: Variant = MapBounds.ground_below(world, p)
		if g != null:
			p = (g as Vector3) + Vector3.UP * 0.1
		out.append(Transform3D(Basis(Vector3.UP, base.basis.get_euler().y), p))
	return out


# ---------------------------------------------------------------- input + UI

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if camera:
		camera.handle_input(event)


## OpenStreetMap (ODbL) requires visible credit.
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
