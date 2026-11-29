class_name Hud
extends CanvasLayer
## In-match HUD (T1.3). The session (modes/session.tscn) instances res://ui/hud.tscn and calls:
##   hud.bind_fighter(fighter)          local player's Fighter (or anything with get_telemetry())
##   hud.push_ko(attacker_name, victim_name, attacker_color, victim_color)   KO feed entry
##   hud.set_match_time(seconds, counting_down := true)   host-owned match clock (else counts up)
##   hud.set_score(peer_id, kos, falls) / hud.set_ping(peer_id, ms)          scoreboard data
##   hud.set_players(players)           optional override of Net.players ({peer_id: {name, character_id}})
##   hud.set_join_code(code)            optional override (default: Net.get_join_code() when hosting)
##   hud.show_scoreboard(on)            force the scoreboard (normally hold Tab / gamepad Back)
## Layout is authored at 1920x1080 and scaled uniformly with the window height.
##
## ---- Telemetry contract proposal for Fighter.get_telemetry() (T0.1 / T1.1, Part A) ----
## All keys optional; the HUD reads them defensively with these defaults:
##   "hp": float = 1000.0            current hp
##   "max_hp": float = 1000.0        CharacterDef.max_hp
##   "percent": float = 0.0          Smash-style damage percent
##   "cooldowns": Array[float] = [0,0,0]      seconds remaining for BASIC, POWER, ULTIMATE
##   "cooldown_max": Array[float] = [...]     full cooldown per slot (AbilityDef.cooldown);
##                                            if missing: CharacterDef abilities, else the largest seen
##   "character_id": String          CharacterDef.id (fallback: fighter.def.id)
##   "peer_id": int                  owning peer (fallback: fighter.peer_id)
##   "player_name": String           display name (fallback: Net.players[peer_id].name)
##   "alive": bool = true            false while KO'd / waiting to respawn
##   "respawn_in": float = 0.0       seconds until respawn while not alive
##   "kos": int, "falls": int        this fighter's score (fallback: set_score())
##   "speed": float                  not shown yet
## Signals used when present (has_signal): damaged(amount, info), knocked_out(by_peer), ability_cast(slot).
## Fallbacks without get_telemetry(): properties hp / percent and method cooldown_left(slot).

const KEYS_KEYBOARD: Array[String] = ["LMB", "Q", "R"]
const KEYS_GAMEPAD: Array[String] = ["X", "Y", "RB"]
const REF_HEIGHT := 1080.0
const SLOT_SIZES: Array[float] = [104.0, 104.0, 128.0]

var key_hints_keyboard: Array[String] = KEYS_KEYBOARD.duplicate()
var key_hints_gamepad: Array[String] = KEYS_GAMEPAD.duplicate()

var _root: Control
var _card: HudPlayerCard
var _slots: Array[HudAbilitySlot] = []
var _feed: HudKoFeed
var _board: HudScoreboard
var _clock: Label
var _clock_panel: PanelContainer
var _code_panel: PanelContainer
var _code_lbl: Label
var _respawn: Label

var _net: Node
var _fighter: Node
var _has_telemetry := false
var _cd_max: Array[float] = [0.0, 0.0, 0.0]
var _cd_max_from_data := false
var _my_peer := 0
var _char_id := ""
var _player_name := ""
var _players_override: Dictionary = {}
var _use_override := false
var _scores: Dictionary = {}   # peer_id -> {kos, falls, ping}
var _join_code_override := ""
var _gamepad := false
var _board_forced := false
var _board_held := false

var _time := 0.0
var _clock_external := false
var _counting_down := true
var _last_clock := -1
var _alive := true
var _last_respawn := -1


var _minimap: HudMinimap


func _ready() -> void:
	layer = 10
	_build()
	get_viewport().size_changed.connect(_fit)
	_fit()
	_apply_hints()
	# UiKit.net() may have to add a stub to /root, which fails while the scene is still being set up.
	_connect_net.call_deferred()


func _connect_net() -> void:
	_net = UiKit.net()
	for s: String in ["players_changed", "player_joined", "player_left"]:
		if _net.has_signal(s):
			_net.connect(s, _on_players_changed.unbind(1) if s != "players_changed" else _on_players_changed)
	_refresh_join_code()
	_refresh_scoreboard()
	if _fighter != null:
		_apply_identity()


# ---------------------------------------------------------------- public API

func bind_fighter(f: Node) -> void:
	if _fighter != null and is_instance_valid(_fighter):
		for pair: Array in _signal_map():
			if _fighter.has_signal(pair[0]) and _fighter.is_connected(pair[0], pair[1]):
				_fighter.disconnect(pair[0], pair[1])
	_fighter = f
	_cd_max = [0.0, 0.0, 0.0]
	_cd_max_from_data = false
	if f == null:
		return
	_has_telemetry = f.has_method("get_telemetry")
	for pair: Array in _signal_map():
		if f.has_signal(pair[0]):
			f.connect(pair[0], pair[1])
	var t := _telemetry()
	var pid: Variant = t.get("peer_id", f.get("peer_id"))
	_my_peer = int(pid) if pid != null else 0
	var cid: Variant = t.get("character_id", null)
	if cid == null:
		var d: Variant = f.get("def")
		if d is Resource:
			cid = (d as Resource).get("id")
	_char_id = str(cid) if cid != null else ""
	var pn: Variant = t.get("player_name", null)
	_player_name = str(pn) if pn != null else ""
	_apply_identity()
	_refresh_scoreboard()


func push_ko(attacker_name: String, victim_name: String, attacker_color := Color.WHITE, victim_color := Color.WHITE) -> void:
	_feed.push(attacker_name, victim_name, attacker_color, victim_color)


func set_match_time(seconds: float, counting_down := true) -> void:
	_clock_external = true
	_counting_down = counting_down
	_time = seconds


func set_score(peer_id: int, kos: int, falls: int) -> void:
	var e: Dictionary = _scores.get(peer_id, {})
	if int(e.get("kos", -1)) == kos and int(e.get("falls", -1)) == falls:
		return
	e["kos"] = kos
	e["falls"] = falls
	_scores[peer_id] = e
	_refresh_scoreboard()


func set_ping(peer_id: int, ms: int) -> void:
	var e: Dictionary = _scores.get(peer_id, {})
	e["ping"] = ms
	_scores[peer_id] = e
	_refresh_scoreboard()


func set_players(players: Dictionary) -> void:
	_players_override = players.duplicate(true)
	_use_override = true
	_apply_identity()
	_refresh_scoreboard()


func set_join_code(code: String) -> void:
	_join_code_override = code
	_refresh_join_code()


func show_scoreboard(on: bool) -> void:
	_board_forced = on
	_update_board_visibility()


func is_gamepad() -> bool:
	return _gamepad


# ---------------------------------------------------------------- build

func _build() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.theme = UiKit.theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_card = HudPlayerCard.new()
	_card.name = "PlayerCard"
	_place(_card, Control.PRESET_BOTTOM_LEFT, Vector2(40, -40 - HudPlayerCard.H))
	_root.add_child(_card)

	var slots := Control.new()
	slots.name = "Abilities"
	slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(slots)
	var x := 0.0
	var gap := 34.0
	var total := SLOT_SIZES[0] + SLOT_SIZES[1] + SLOT_SIZES[2] + gap * 2.0
	_place(slots, Control.PRESET_BOTTOM_RIGHT, Vector2(-60 - total, -84 - SLOT_SIZES[2]))
	for i: int in 3:
		var s := HudAbilitySlot.new(i, SLOT_SIZES[i])
		s.position = Vector2(x, SLOT_SIZES[2] - SLOT_SIZES[i])
		slots.add_child(s)
		_slots.append(s)
		x += SLOT_SIZES[i] + gap

	_feed = HudKoFeed.new()
	_feed.name = "KoFeed"
	_place(_feed, Control.PRESET_TOP_RIGHT, Vector2(-40, 36))
	_root.add_child(_feed)

	_clock_panel = _pill(Color(0.03, 0.04, 0.12, 0.82), UiKit.GOLD, 3)
	_clock = UiKit.label("0:00", 40, Color.WHITE)
	_clock.add_theme_constant_override("outline_size", 8)
	_clock.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.08, 0.9))
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.custom_minimum_size.x = 130
	_clock_panel.add_child(_clock)
	_place(_clock_panel, Control.PRESET_CENTER_TOP, Vector2(-90, 26))
	_clock_panel.custom_minimum_size = Vector2(180, 0)
	_root.add_child(_clock_panel)
	_clock_panel.pivot_offset = Vector2(90, 30)

	_code_panel = _pill(Color(0.03, 0.04, 0.12, 0.78), Color(UiKit.ICE, 0.5), 2)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 10)
	var cap := UiKit.label("JOIN CODE", 15, Color(UiKit.ICE, 0.75))
	cap.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ch.add_child(cap)
	_code_lbl = UiKit.label("", 22, UiKit.GOLD)
	ch.add_child(_code_lbl)
	_code_panel.add_child(ch)
	_place(_code_panel, Control.PRESET_TOP_LEFT, Vector2(36, 30 + HudMinimap.SIZE + 18))
	_code_panel.visible = false
	_root.add_child(_code_panel)

	_minimap = HudMinimap.new()
	_minimap.name = "Minimap"
	_place(_minimap, Control.PRESET_TOP_LEFT, Vector2(36, 30))
	_root.add_child(_minimap)

	_respawn = UiKit.title("", 64)
	_respawn.set_anchors_preset(Control.PRESET_CENTER)
	_respawn.size = Vector2(900, 100)
	_respawn.position = Vector2(-450, -150)
	_respawn.visible = false
	_root.add_child(_respawn)

	_board = HudScoreboard.new()
	_board.name = "Scoreboard"
	_root.add_child(_board)
	_set_mouse_ignore(_root)


func _place(c: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.position = Vector2.ZERO
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + c.size.x
	c.offset_bottom = offset.y + c.size.y


func _pill(bg: Color, border: Color, bw: int) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.border_width_bottom = bw + 2
	s.set_corner_radius_all(14)
	s.content_margin_left = 20; s.content_margin_right = 20
	s.content_margin_top = 4; s.content_margin_bottom = 6
	s.shadow_color = Color(0, 0, 0.05, 0.35)
	s.shadow_size = 6
	s.anti_aliasing = true
	p.add_theme_stylebox_override("panel", s)
	return p


func _set_mouse_ignore(n: Node) -> void:
	if n is Control:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Node in n.get_children():
		_set_mouse_ignore(c)


func _fit() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var s := maxf(vp.y / REF_HEIGHT, 0.4)
	# very wide or narrow windows: also keep the 1920-wide layout from overlapping
	s = minf(s, vp.x / 1500.0)
	_root.scale = Vector2(s, s)
	_root.size = vp / s


# ---------------------------------------------------------------- data

func _signal_map() -> Array:
	return [["damaged", _on_damaged], ["knocked_out", _on_knocked_out], ["ability_cast", _on_ability_cast]]


func _telemetry() -> Dictionary:
	if _fighter == null or not is_instance_valid(_fighter):
		return {}
	if _has_telemetry:
		var t: Variant = _fighter.call("get_telemetry")
		if t is Dictionary:
			return t
	return {}


func _apply_identity() -> void:
	var info: Dictionary = UiKit.character(_char_id)
	var players := _players()
	var pname := _player_name
	if pname.is_empty() and players.has(_my_peer):
		pname = str((players[_my_peer] as Dictionary).get("name", ""))
	if pname.is_empty():
		pname = "Player"
	var c1: Color = info.get("c1", UiKit.RED)
	var c2: Color = info.get("c2", UiKit.GOLD)
	var portrait: Variant = info.get("portrait", null)
	_card.set_identity(pname, str(info.get("name", _char_id.capitalize())), c1, c2, portrait as Texture2D)
	var names: Array = info.get("abilities", [])
	var icons := _ability_icons()
	for i: int in 3:
		_slots[i].set_colors(c1, c2)
		_slots[i].set_ability(str(names[i]) if i < names.size() else "", icons[i] as Texture2D)


func _ability_icons() -> Array:
	var out: Array = [null, null, null]
	if _fighter == null:
		return out
	var d: Variant = _fighter.get("def")
	if not d is Resource:
		return out
	var ab: Variant = (d as Resource).get("abilities")
	if ab is Array:
		var arr: Array = ab
		for i: int in mini(3, arr.size()):
			var a: Variant = arr[i]
			if a is Resource:
				var ic: Variant = (a as Resource).get("icon")
				if ic is Texture2D:
					out[i] = ic
				var cd: Variant = (a as Resource).get("cooldown")
				if cd != null and not _cd_max_from_data:
					_cd_max[i] = float(cd)
	return out


func _players() -> Dictionary:
	if _use_override:
		return _players_override
	if _net == null:
		return {}
	var p: Variant = _net.get("players")
	return p if p is Dictionary else {}


func _on_players_changed() -> void:
	_refresh_join_code()
	if _player_name.is_empty():
		_apply_identity()
	_refresh_scoreboard()


func _refresh_join_code() -> void:
	var code := _join_code_override
	if code.is_empty() and _net != null and _net.has_method("get_join_code"):
		var host := true
		if _net.has_method("is_host"):
			host = bool(_net.call("is_host"))
		if host:
			code = str(_net.call("get_join_code"))
	_code_lbl.text = code
	_code_panel.visible = not code.is_empty()


func _refresh_scoreboard() -> void:
	var rows: Array[Dictionary] = []
	var players := _players()
	for pid: Variant in players:
		var p: Dictionary = players[pid]
		var sc: Dictionary = _scores.get(int(pid), {})
		rows.append({
			"name": str(p.get("name", "?")),
			"character_id": str(p.get("character_id", "")),
			"kos": int(sc.get("kos", p.get("kos", 0))),
			"falls": int(sc.get("falls", p.get("falls", 0))),
			"ping": int(sc.get("ping", p.get("ping", -1))),
			"is_me": int(pid) == _my_peer,
		})
	_board.set_rows(rows)


# ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	_tick_clock(delta)
	if _fighter == null:
		return
	if not is_instance_valid(_fighter):
		_fighter = null
		return
	var t := _telemetry()
	var hp := 0.0
	var max_hp := 1000.0
	var pct := 0.0
	if _has_telemetry:
		hp = float(t.get("hp", 1000.0))
		max_hp = float(t.get("max_hp", 1000.0))
		pct = float(t.get("percent", 0.0))
	else:
		var h: Variant = _fighter.get("hp")
		hp = float(h) if h != null else 1000.0
		var p: Variant = _fighter.get("percent")
		pct = float(p) if p != null else 0.0
	_card.set_hp(hp, max_hp)
	_card.set_percent(pct)

	var cds: Variant = t.get("cooldowns", null)
	var mx: Variant = t.get("cooldown_max", null)
	for i: int in 3:
		var rem := 0.0
		if cds is Array and i < (cds as Array).size():
			rem = float((cds as Array)[i])
		elif _fighter.has_method("cooldown_left"):
			rem = float(_fighter.call("cooldown_left", i))
		if mx is Array and i < (mx as Array).size():
			_cd_max[i] = float((mx as Array)[i])
			_cd_max_from_data = true
		elif rem > _cd_max[i]:
			_cd_max[i] = rem
		_slots[i].set_cooldown(rem, _cd_max[i])

	if t.has("kos") or t.has("falls"):
		set_score(_my_peer, int(t.get("kos", 0)), int(t.get("falls", 0)))
	var alive := bool(t.get("alive", true))
	var rs := ceili(float(t.get("respawn_in", 0.0))) if not alive else -1
	if alive != _alive or rs != _last_respawn:
		_alive = alive
		_last_respawn = rs
		_respawn.visible = not alive
		_respawn.text = "RESPAWN IN %d" % rs if rs > 0 else "K.O.!"


func _tick_clock(delta: float) -> void:
	# the host pushes the time; between pushes we still advance smoothly
	if _counting_down and _clock_external:
		_time = maxf(0.0, _time - delta)
	else:
		_time += delta
	var secs := ceili(_time) if _counting_down and _clock_external else floori(_time)
	if secs == _last_clock:
		return
	_last_clock = secs
	_clock.text = "%d:%02d" % [floori(secs / 60.0), secs % 60]
	var urgent := _counting_down and _clock_external and secs <= 10
	_clock.add_theme_color_override("font_color", Color(1.0, 0.3, 0.25) if urgent else Color.WHITE)
	if urgent and secs > 0:
		_clock_panel.scale = Vector2(1.15, 1.15)
		_clock_panel.create_tween().tween_property(_clock_panel, "scale", Vector2.ONE, 0.3)


# ---------------------------------------------------------------- fighter signals

func _on_damaged(_amount: Variant = 0.0, _info: Variant = null) -> void:
	_card.hit()


func _on_knocked_out(_by_peer: Variant = 0) -> void:
	_card.knocked_out()


func _on_ability_cast(slot: Variant = 0) -> void:
	var i := int(slot)
	if i >= 0 and i < _slots.size():
		_slots[i].pulse()


# ---------------------------------------------------------------- input (never consumed)

func _input(event: InputEvent) -> void:
	var pad := _gamepad
	if event is InputEventJoypadButton:
		pad = true
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).relative.length_squared() > 16.0:
			pad = false
	if pad != _gamepad:
		_gamepad = pad
		_apply_hints()

	var board := _board_held
	if InputMap.has_action("scoreboard") and event.is_action("scoreboard"):
		board = event.is_pressed()
	elif event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_TAB and not event.is_echo():
		board = event.is_pressed()
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
		board = event.is_pressed()
	if board != _board_held:
		_board_held = board
		_update_board_visibility()


func _apply_hints() -> void:
	var keys := key_hints_gamepad if _gamepad else key_hints_keyboard
	for i: int in _slots.size():
		_slots[i].set_key_text(keys[i] if i < keys.size() else "")


func _update_board_visibility() -> void:
	var on := _board_forced or _board_held
	if on and not _board.visible:
		_refresh_scoreboard()
	_board.visible = on
