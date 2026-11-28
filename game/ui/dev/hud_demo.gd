extends Control
## HUD test bench: a fake fighter (implements the telemetry contract + signals from ui/hud.gd) takes
## random hits, casts abilities, cooldowns tick; KO feed entries appear; scoreboard toggles.
## Background: bright snowy-day city gradient to check contrast.
##   bash tools/godot.sh run res://ui/dev/hud_demo.tscn --resolution 1920x1080 -- --hud-shot=../shots/hud.png
## User args: --hud-shot=PATH (wait ~2 s, save PNG, quit), --board=0|1 (scoreboard in the shot, default 0),
##   --pad=1 (show gamepad hints), --char=<id> (fighter, default santa).

const BG_SHADER := """
shader_type canvas_item;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 uv = vec2(UV.x * aspect, UV.y);
	float y = 1.0 - UV.y;
	vec3 col = mix(vec3(0.93, 0.95, 0.98), vec3(0.55, 0.72, 0.92), smoothstep(0.35, 1.0, y));
	// buildings: stone/brick blocks with snowy roofs
	float cx = floor(uv.x * 9.0);
	float h = 0.38 + hash(vec2(cx, 1.0)) * 0.35;
	if (y < h && y > 0.22) {
		vec3 b = mix(vec3(0.62, 0.58, 0.55), vec3(0.75, 0.5, 0.4), hash(vec2(cx, 2.0)));
		vec2 w = vec2(uv.x * 60.0, y * 40.0);
		b *= 0.85 + 0.15 * step(0.4, fract(w.x)) * step(0.4, fract(w.y));
		b = mix(b, vec3(0.97), smoothstep(0.012, 0.0, h - y));
		col = b;
	}
	// snowy street, very bright
	if (y < 0.22) {
		col = mix(vec3(0.98, 0.99, 1.0), vec3(0.8, 0.84, 0.9), smoothstep(0.0, 0.22, y));
		col *= 0.96 + 0.04 * hash(floor(uv * 300.0));
	}
	// sun glare
	col += vec3(1.0, 0.95, 0.85) * 0.25 * smoothstep(0.6, 0.0, length(uv - vec2(aspect * 0.8, 0.12)));
	COLOR = vec4(min(col, vec3(1.0)), 1.0);
}
"""

var _hud: Hud
var _fighter: FakeFighter
var _shot := ""
var _t := 0.0
var _next_hit := 0.6
var _next_ko := 1.4
var _next_board := 4.0
var _board := false
var _shot_done := false


class FakeFighter:
	extends Node
	signal damaged(amount: float, info: Object)
	signal knocked_out(by_peer: int)
	signal ability_cast(slot: int)

	var peer_id := 1
	var character_id := "santa"
	var hp := 1000.0
	var max_hp := 1000.0
	var percent := 0.0
	var cooldowns: Array[float] = [0.0, 0.0, 0.0]
	var cooldown_max: Array[float] = [0.6, 8.0, 60.0]
	var kos := 0
	var falls := 0
	var alive := true
	var respawn_in := 0.0
	var _telemetry: Dictionary = {}

	func _process(delta: float) -> void:
		for i: int in 3:
			cooldowns[i] = maxf(0.0, cooldowns[i] - delta)
		if not alive:
			respawn_in -= delta
			if respawn_in <= 0.0:
				alive = true
				hp = max_hp
				percent = 0.0

	func cast(slot: int) -> void:
		if cooldowns[slot] > 0.0 or not alive:
			return
		cooldowns[slot] = cooldown_max[slot]
		ability_cast.emit(slot)

	func take_hit(amount: float) -> void:
		if not alive:
			return
		hp = maxf(0.0, hp - amount)
		percent += amount * 0.18
		damaged.emit(amount, null)
		if hp <= 0.0:
			alive = false
			respawn_in = 3.0
			falls += 1
			knocked_out.emit(7)

	## Reuses one Dictionary so the demo itself allocates nothing per frame.
	func get_telemetry() -> Dictionary:
		_telemetry["hp"] = hp
		_telemetry["max_hp"] = max_hp
		_telemetry["percent"] = percent
		_telemetry["cooldowns"] = cooldowns
		_telemetry["cooldown_max"] = cooldown_max
		_telemetry["character_id"] = character_id
		_telemetry["peer_id"] = peer_id
		_telemetry["alive"] = alive
		_telemetry["respawn_in"] = respawn_in
		_telemetry["kos"] = kos
		_telemetry["falls"] = falls
		_telemetry["speed"] = 0.0
		return _telemetry


func _ready() -> void:
	var args: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_shot = str(args.get("hud-shot", ""))
	seed(1234)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := Shader.new()
	sh.code = BG_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	bg.material = m
	add_child(bg)
	await get_tree().process_frame

	var net := UiKit.net()
	if net.has_method("set_player_name"):
		net.call("set_player_name", "Arkesh")
	if net.has_method("host"):
		net.call("host", 7777)

	_fighter = FakeFighter.new()
	_fighter.character_id = str(args.get("char", "santa"))
	_fighter.percent = 87.0
	_fighter.hp = 640.0
	_fighter.cooldowns = [0.3, 5.4, 0.0]
	_fighter.kos = 3
	_fighter.falls = 1
	add_child(_fighter)

	_hud = (load("res://ui/hud.tscn") as PackedScene).instantiate() as Hud
	add_child(_hud)
	_hud.set_players({
		1: {"name": "Arkesh", "character_id": _fighter.character_id},
		2: {"name": "Luis", "character_id": "tungtung"},
		101: {"name": "NPC Snowbert", "character_id": "frosty"},
		102: {"name": "NPC Blinky", "character_id": "rudolph"},
		103: {"name": "NPC Jensen", "character_id": "jensen"},
	})
	_hud.set_score(2, 4, 2)
	_hud.set_score(101, 1, 3)
	_hud.set_score(102, 2, 2)
	_hud.set_score(103, 0, 4)
	_hud.set_ping(1, 0)
	_hud.set_ping(2, 38)
	_hud.set_match_time(272.0)
	_hud.bind_fighter(_fighter)
	if args.get("pad", "0") == "1":
		_hud.key_hints_keyboard = _hud.key_hints_gamepad
		_hud.call("_apply_hints")
	_board = args.get("board", "0") == "1"
	_hud.show_scoreboard(_board)
	_ko("santa", "frosty")
	_ko("tungtung", "rudolph")
	_ko("", "jensen")
	if _shot.is_empty():
		return
	# safety: never hang a tool run
	get_tree().create_timer(60.0).timeout.connect(func() -> void: get_tree().quit(1))


func _ko(a: String, v: String) -> void:
	var ai: Dictionary = UiKit.character(a)
	var vi: Dictionary = UiKit.character(v)
	_hud.push_ko(str(ai.get("name", "")) if not a.is_empty() else "", str(vi.get("name", v)),
		ai.get("c1", Color.WHITE) as Color, vi.get("c1", Color.WHITE) as Color)


func _process(delta: float) -> void:
	_t += delta
	if _t > _next_hit:
		_next_hit = _t + randf_range(0.5, 1.6)
		_fighter.take_hit(randf_range(20.0, 90.0))
		_fighter.cast(randi() % 2)
	if _t > _next_ko:
		_next_ko = _t + randf_range(1.5, 3.5)
		var ids: Array[String] = ["santa", "tungtung", "frosty", "rudolph", "jensen", "trump", "kim", "cena", "grinch"]
		_ko(ids[randi() % ids.size()], ids[randi() % ids.size()])
	if _shot.is_empty() and _t > _next_board:
		_next_board = _t + 4.0
		_board = not _board
		_hud.show_scoreboard(_board)
	if _t > 5.0 and _fighter.cooldowns[2] <= 0.0 and randf() < 0.002:
		_fighter.cast(2)
	if not _shot.is_empty() and not _shot_done and _t > 2.2:
		_shot_done = true
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join(_shot.get_base_dir()))
		var err := img.save_png(_shot)
		print("[hud_demo] saved %s (%s) err=%d" % [_shot, img.get_size(), err])
		get_tree().quit()
