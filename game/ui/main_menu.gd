extends Control
## Main menu: name, Host / Join / Settings / Quit. Join opens an inline code/IP field.

var _net: Node
var _menu: VBoxContainer
var _join_box: VBoxContainer
var _name_edit: LineEdit
var _addr_edit: LineEdit
var _status: Label
var _host_btn: Button
var _join_btn: Button


func _ready() -> void:
	UiKit.setup_screen(self)
	_net = UiKit.net()
	_net.leave()
	_net.connect("connection_failed", _on_failed)
	UiKit.add_backdrop(self)

	var v := UiKit.column(self, 560)
	var t := UiKit.title("SUPER SMASH\nOTTAWA", 104)
	v.add_child(t)
	var sub := UiKit.label("A Christmas brawl in Ottawa", 26, UiKit.ICE)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	v.add_child(_spacer(18))

	var name_row := HBoxContainer.new()
	name_row.add_child(UiKit.label("Name", 22))
	_name_edit = LineEdit.new()
	_name_edit.text = "Player"
	_name_edit.max_length = 16
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)
	v.add_child(name_row)

	_menu = VBoxContainer.new()
	v.add_child(_menu)
	_host_btn = UiKit.button("Host game", _on_host)
	_join_btn = UiKit.button("Join game", _on_join_open)
	var settings := UiKit.button("Settings", func() -> void: pass)
	settings.disabled = true
	settings.tooltip_text = "Coming in T3.2"
	var quit := UiKit.button("Quit", func() -> void: get_tree().quit())
	for b: Button in [_host_btn, _join_btn, settings, quit]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_menu.add_child(b)

	_join_box = VBoxContainer.new()
	_join_box.visible = false
	v.add_child(_join_box)
	_join_box.add_child(UiKit.label("Join code or IP address", 22))
	_addr_edit = LineEdit.new()
	_addr_edit.text = "127.0.0.1"
	_addr_edit.placeholder_text = "e.g. 192.168.1.20 or a join code"
	_addr_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	_join_box.add_child(_addr_edit)
	var row := HBoxContainer.new()
	var go := UiKit.button("Join", _on_join, 200)
	var back := UiKit.button("Back", _on_join_close, 200)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	row.add_child(back)
	_join_box.add_child(row)

	_status = UiKit.label("", 20, Color(1, 0.55, 0.5))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)

	UiKit.hint_bar(self, "Arrows / D-pad  move     Enter / A  select     Esc / B  back")
	UiKit.fade_in(self)
	_host_btn.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _join_box.visible:
		_on_join_close()
		get_viewport().set_input_as_handled()


func _on_host() -> void:
	_net.set_player_name(_name_edit.text)
	var err: Error = _net.host()
	if err != OK:
		_on_failed("Could not host (error %d)" % err)
		return
	UiKit.go(UiKit.LOBBY)


func _on_join_open() -> void:
	_menu.visible = false
	_join_box.visible = true
	_addr_edit.grab_focus()
	_addr_edit.select_all()


func _on_join_close() -> void:
	_join_box.visible = false
	_menu.visible = true
	_join_btn.grab_focus()


func _on_join() -> void:
	_net.set_player_name(_name_edit.text)
	_status.text = "Connecting..."
	var err: Error = _net.join(_addr_edit.text.strip_edges())
	if err == OK:
		UiKit.go(UiKit.LOBBY)


func _on_failed(reason: String) -> void:
	_status.text = reason


func _spacer(h: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = h
	return s
