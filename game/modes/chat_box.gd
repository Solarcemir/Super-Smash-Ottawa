class_name ChatBox
extends CanvasLayer
## In-session chat (bottom left). Enter (or the Chat button) opens the input; Enter / Send sends; Esc cancels.
## Messages go through the host (session.gd _req_chat -> _rpc_chat), which also checks for cheat codes
## ("Merry Xmas!" = unlimited nukes, 1 s apart — GTA style). Shows the last lines, which fade after a while.

const MAX_LINES := 7
const LINE_LIFE := 14.0

var session: Node
var _log: VBoxContainer
var _input: LineEdit
var _row: HBoxContainer
var _open_btn: Button
var _lines: Array[Dictionary] = []   ## {label, t}


func _ready() -> void:
	layer = 45
	var root := VBoxContainer.new()
	root.anchor_top = 1.0
	root.anchor_bottom = 1.0
	root.offset_left = 24
	root.offset_top = -470
	root.offset_bottom = -200
	root.offset_right = 560
	root.alignment = BoxContainer.ALIGNMENT_END
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_log = VBoxContainer.new()
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_log)
	_row = HBoxContainer.new()
	_row.visible = false
	root.add_child(_row)
	_input = LineEdit.new()
	_input.placeholder_text = "Say something... (try: Merry Xmas!)"
	_input.max_length = 120
	_input.custom_minimum_size = Vector2(380, 38)
	_input.text_submitted.connect(func(_t: String) -> void: _send())
	_row.add_child(_input)
	var send := Button.new()
	send.text = "Send"
	send.pressed.connect(_send)
	_row.add_child(send)
	_open_btn = Button.new()
	_open_btn.text = "Chat (Enter)"
	_open_btn.focus_mode = Control.FOCUS_NONE
	_open_btn.pressed.connect(open)
	root.add_child(_open_btn)
	_open_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


func is_open() -> bool:
	return _row.visible


func open() -> void:
	_row.visible = true
	_open_btn.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if session and session.get("controller"):
		session.controller.enabled = false
	_input.grab_focus.call_deferred()


func close() -> void:
	_row.visible = false
	_open_btn.visible = true
	_input.text = ""
	_input.release_focus()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if session and session.get("controller"):
		session.controller.enabled = true


func _send() -> void:
	var t := _input.text.strip_edges()
	close()
	if not t.is_empty() and session and session.has_method("send_chat"):
		session.call("send_chat", t)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if is_open() and k.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif not is_open() and (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER):
		open()
		get_viewport().set_input_as_handled()


func add_line(who: String, text: String, col: Color) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", 20)
	l.add_theme_font_size_override("bold_font_size", 20)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	var safe := text.replace("[", "(").replace("]", ")")  # no bbcode injection from players
	l.text = "[b][color=#%s]%s[/color][/b]  %s" % [col.to_html(false), who.replace("[", "(").replace("]", ")"), safe] if who != "" else "[b][color=#%s]%s[/color][/b]" % [col.to_html(false), safe]
	_log.add_child(l)
	_lines.append({"label": l, "t": LINE_LIFE})
	while _lines.size() > MAX_LINES:
		(_lines.pop_front()["label"] as Node).queue_free()


func _process(dt: float) -> void:
	for e in _lines:
		e["t"] = float(e["t"]) - dt
		(e["label"] as CanvasItem).modulate.a = clampf(float(e["t"]) / 3.0, 0.0, 1.0) if not is_open() else 1.0
