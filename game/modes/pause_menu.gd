class_name PauseMenu
extends CanvasLayer
## Esc in a session: Resume / Restart match / Main menu / Quit. The game keeps running (multiplayer), but
## the local fighter stops reading input while the menu is open. Restart: offline reloads the session;
## online only the host can restart (everyone reloads); clients see Leave instead.

var session: Node
var _panel: Control
var _restart: Button


func _ready() -> void:
	layer = 80
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.08, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	box.theme = UiKit.theme()
	add_child(box)
	_panel = box
	box.add_child(UiKit.title("PAUSED", 72))
	box.add_child(UiKit.button("Resume", close, 420))
	_restart = UiKit.button("Restart match", _on_restart, 420)
	box.add_child(_restart)
	box.add_child(UiKit.button("Main menu", _on_menu, 420))
	box.add_child(UiKit.button("Quit game", func() -> void: get_tree().quit(), 420))


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	visible = true
	_restart.visible = not Net.is_online() or Net.is_host()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if session and session.get("controller"):
		session.controller.enabled = false
	(_panel.get_child(1) as Button).grab_focus()


func close() -> void:
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if session and session.get("controller"):
		session.controller.enabled = true


func _on_restart() -> void:
	visible = false
	if Net.is_online():
		Net.start_session()  # host: everyone reloads the session scene
	else:
		get_tree().reload_current_scene()


func _on_menu() -> void:
	Net.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var menu := UiKit.MAIN_MENU if ResourceLoader.exists(UiKit.MAIN_MENU) else "res://modes/launcher.tscn"
	get_tree().change_scene_to_file(menu)
