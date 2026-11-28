extends Control
## Lobby: join code (host), connected players with their fighter + ready state, go to character select.

var _net: Node
var _list: VBoxContainer
var _code_label: Label
var _pick_btn: Button


func _ready() -> void:
	UiKit.setup_screen(self)
	_net = UiKit.net()
	UiKit.add_backdrop(self, Color(0.8, 0.85, 1.0))
	var v := UiKit.column(self, 760)
	v.add_child(UiKit.title("LOBBY", 80))

	var code_panel := PanelContainer.new()
	var code_row := HBoxContainer.new()
	code_panel.add_child(code_row)
	var is_host: bool = _net.is_host()
	code_row.add_child(UiKit.label("Join code" if is_host else "Connected to", 22, UiKit.ICE))
	_code_label = UiKit.label(str(_net.get_join_code()), 30, UiKit.GOLD)
	_code_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_row.add_child(_code_label)
	if is_host:
		var copy := UiKit.button("Copy", _copy_code, 140)
		code_row.add_child(copy)
	v.add_child(code_panel)

	var players_panel := PanelContainer.new()
	players_panel.custom_minimum_size.y = 300
	_list = VBoxContainer.new()
	players_panel.add_child(_list)
	v.add_child(players_panel)

	var row := HBoxContainer.new()
	_pick_btn = UiKit.button("Choose fighter", func() -> void: UiKit.go(UiKit.CHARACTER_SELECT), 300)
	var leave := UiKit.button("Leave", _leave, 300)
	for b: Button in [_pick_btn, leave]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	v.add_child(row)

	UiKit.hint_bar(self, "Enter / A  select     Esc / B  leave")
	_net.connect("players_changed", _refresh)
	_net.connect("session_started", _on_session_started)
	_refresh()
	UiKit.fade_in(self)
	_pick_btn.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _refresh() -> void:
	for c: Node in _list.get_children():
		c.queue_free()
	var players: Dictionary = _net.players
	var me: int = _net.my_peer_id()
	var ids: Array = players.keys()
	ids.sort()
	for id: int in ids:
		var p: Dictionary = players[id]
		var row := HBoxContainer.new()
		var cid := str(p.get("character_id", ""))
		var info: Dictionary = UiKit.character(cid) if not cid.is_empty() else {}
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(14, 40)
		swatch.color = info.get("c1", Color(1, 1, 1, 0.15))
		row.add_child(swatch)
		var who := "%s%s%s" % [p.get("name", "?"), "  (you)" if id == me else "", "  ★ host" if id == 1 else ""]
		var name_l := UiKit.label(who, 24)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)
		row.add_child(UiKit.label(str(info.get("name", "choosing...")), 22, UiKit.ICE))
		var ready: bool = p.get("ready", false)
		row.add_child(UiKit.label("READY" if ready else "—", 22, UiKit.GREEN if ready else Color(1, 1, 1, 0.4)))
		_list.add_child(row)
	if players.is_empty():
		_list.add_child(UiKit.label("Not connected", 22, Color(1, 0.55, 0.5)))


func _copy_code() -> void:
	DisplayServer.clipboard_set(_code_label.text)
	var tw := _code_label.create_tween()
	tw.tween_property(_code_label, "modulate", Color(0.5, 1, 0.6), 0.1)
	tw.tween_property(_code_label, "modulate", Color.WHITE, 0.4)


func _leave() -> void:
	_net.leave()
	UiKit.go(UiKit.MAIN_MENU)


func _on_session_started() -> void:
	UiKit.launch_session(self)
