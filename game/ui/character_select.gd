extends Control
## Character select: 4x3 grid (11 fighters + Random), big preview of the focused fighter,
## other players' picks, Lock in / Start match (host, when everyone is ready) / Back.

const COLS := 4

var _net: Node
var _cards: Array[CharacterCard] = []
var _preview_name: Label
var _preview_role: Label
var _preview_abilities: Label
var _preview_swatch: ColorRect
var _preview_card: CharacterCard
var _players_box: VBoxContainer
var _lock_btn: Button
var _start_btn: Button
var _status: Label
var _picked := ""
var _locked := false


func _ready() -> void:
	UiKit.setup_screen(self)
	_net = UiKit.net()
	UiKit.add_backdrop(self, Color(0.75, 0.75, 0.9))

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	var t := UiKit.title("CHOOSE YOUR FIGHTER", 64)
	root.add_child(t)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 40)
	root.add_child(body)

	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_child(grid)
	var ids: Array[String] = []
	for e: Dictionary in UiKit.ROSTER:
		ids.append(str(e["id"]))
	ids.append("random")
	for id: String in ids:
		var card := CharacterCard.new()
		card.setup(id)
		card.pressed.connect(_on_pick.bind(id))
		card.focus_entered.connect(_show_preview.bind(id))
		grid.add_child(card)
		_cards.append(card)

	# preview column
	var side := PanelContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(side)
	var pv := VBoxContainer.new()
	side.add_child(pv)
	_preview_swatch = ColorRect.new()
	_preview_swatch.custom_minimum_size.y = 8
	pv.add_child(_preview_swatch)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 28)
	pv.add_child(top)
	_preview_card = CharacterCard.new()
	_preview_card.focus_mode = Control.FOCUS_NONE
	_preview_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_card.custom_minimum_size = Vector2(250, 280)
	top.add_child(_preview_card)
	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(info_col)
	_preview_name = UiKit.title("", 50)
	_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_preview_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_name.custom_minimum_size.x = 200
	info_col.add_child(_preview_name)
	_preview_role = UiKit.label("", 26, UiKit.ICE)
	info_col.add_child(_preview_role)
	_preview_abilities = UiKit.label("", 22)
	_preview_abilities.add_theme_constant_override("line_spacing", 8)
	info_col.add_child(_preview_abilities)
	pv.add_child(UiKit.label("PLAYERS", 18, Color(1, 1, 1, 0.55)))
	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 6)
	pv.add_child(_players_box)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(spacer)
	_status = UiKit.label("", 22, UiKit.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(_status)
	_lock_btn = UiKit.button("Lock in", _on_lock, 300)
	_start_btn = UiKit.button("Start match", _on_start, 300)
	var back := UiKit.button("Back", _back, 300)
	for b: Button in [_lock_btn, _start_btn, back]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pv.add_child(b)

	UiKit.hint_bar(self, "D-pad / Arrows  browse     A / Enter  pick     B / Esc  back")
	_net.connect("players_changed", _refresh)
	_net.connect("session_started", _on_session_started)

	var me: Dictionary = _net.players.get(_net.my_peer_id(), {})
	_picked = str(me.get("character_id", ""))
	_locked = me.get("ready", false)
	var first := 0
	for i in _cards.size():
		if _cards[i].char_id == _picked:
			first = i
	_refresh()
	UiKit.fade_in(self)
	_cards[first].grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _locked:
			_locked = false
			_net.set_ready(false)
			_refresh()
		else:
			_back()


func _show_preview(id: String) -> void:
	var info: Dictionary = _cards[_index_of(id)].info
	_preview_name.text = str(info.get("name", ""))
	_preview_role.text = str(info.get("role", ""))
	_preview_swatch.color = (info.get("c1", Color.WHITE) as Color).lightened(0.15)
	_preview_card.show_character(id)
	var ab: Array = info.get("abilities", [])
	var slots := ["BASIC", "POWER", "ULTIMATE"]
	var lines := PackedStringArray()
	for i in mini(3, ab.size()):
		lines.append("%s  ·  %s" % [slots[i], ab[i]])
	_preview_abilities.text = "\n".join(lines)


func _on_pick(id: String) -> void:
	if _locked:
		return
	if id == "random":
		var choices: Array[CharacterCard] = _cards.filter(func(c: CharacterCard) -> bool: return c.char_id != "random")
		id = choices.pick_random().char_id
	_picked = id
	_net.set_character(id)
	_cards[_index_of(id)].grab_focus()
	_lock_btn.grab_focus()


func _on_lock() -> void:
	if _picked.is_empty():
		_status.text = "Pick a fighter first."
		return
	_locked = true
	_net.set_ready(true)
	_refresh()
	if _start_btn.visible and not _start_btn.disabled:
		_start_btn.grab_focus()


func _on_start() -> void:
	_net.start_session()


func _back() -> void:
	_net.set_ready(false)
	UiKit.go(UiKit.LOBBY)


func _refresh() -> void:
	var players: Dictionary = _net.players
	var me: int = _net.my_peer_id()
	var taken: Dictionary = {}
	for id: int in players:
		if id == me:
			continue
		var p: Dictionary = players[id]
		var cid := str(p.get("character_id", ""))
		if not cid.is_empty():
			taken[cid] = (str(taken.get(cid, "")) + " " + str(p.get("name", ""))).strip_edges()
	for c: CharacterCard in _cards:
		c.taken_by = str(taken.get(c.char_id, ""))
		if c.char_id == _picked:
			c.taken_by = ("YOU " + c.taken_by).strip_edges()
		c.queue_redraw()

	for c: Node in _players_box.get_children():
		c.queue_free()
	var pids: Array = players.keys()
	pids.sort()
	for id: int in pids:
		var p: Dictionary = players[id]
		var cid := str(p.get("character_id", ""))
		var pinfo: Dictionary = UiKit.character(cid) if not cid.is_empty() else {}
		var row := HBoxContainer.new()
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 30)
		sw.color = pinfo.get("c1", Color(1, 1, 1, 0.15))
		row.add_child(sw)
		var nl := UiKit.label(str(p.get("name", "?")) + ("  (you)" if id == me else ""), 22)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nl)
		row.add_child(UiKit.label(str(pinfo.get("name", "choosing...")), 22, UiKit.ICE))
		var rdy: bool = p.get("ready", false)
		row.add_child(UiKit.label("READY" if rdy else "...", 22, UiKit.GREEN.lightened(0.2) if rdy else Color(1, 1, 1, 0.4)))
		_players_box.add_child(row)

	var is_host: bool = _net.is_host()
	var everyone: bool = _net.all_ready()
	_lock_btn.text = "Locked in ✓" if _locked else "Lock in"
	_lock_btn.disabled = _locked
	_start_btn.visible = is_host
	_start_btn.disabled = not everyone
	var waiting := PackedStringArray()
	for id: int in players:
		var p: Dictionary = players[id]
		if not p.get("ready", false):
			waiting.append(str(p.get("name", "?")))
	if _picked.is_empty():
		_status.text = "Pick a fighter."
	elif not _locked:
		_status.text = "Picked %s. Lock in when ready." % UiKit.character(_picked).get("name", _picked)
	elif everyone:
		_status.text = "Everyone is ready!" + (" Start the match." if is_host else " Waiting for the host...")
	else:
		_status.text = "Waiting for: " + ", ".join(waiting)


func _on_session_started() -> void:
	UiKit.launch_session(self)


func _index_of(id: String) -> int:
	for i in _cards.size():
		if _cards[i].char_id == id:
			return i
	return 0
