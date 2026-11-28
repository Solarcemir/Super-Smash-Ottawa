extends Control
## Boot: photosensitivity + cartoon-violence warning (jam requirement), then main menu.
## Any key / mouse click / gamepad button continues (after a short delay so it is actually seen).

const MIN_SHOW := 1.0
var _shown_at := 0.0


func _ready() -> void:
	UiKit.setup_screen(self)
	UiKit.add_backdrop(self, Color(0.45, 0.45, 0.55))
	var outer := UiKit.column(self, 1100)
	var panel := PanelContainer.new()
	outer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 22)
	panel.add_child(v)
	var head := UiKit.title("WARNING", 72)
	head.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	v.add_child(head)
	var body := UiKit.label(
		"This game contains flashing lights, rapidly flickering colours and bright particle effects " +
		"that may trigger seizures in people with photosensitive epilepsy.\n\n" +
		"It also contains cartoon violence. Characters based on real public figures are satirical " +
		"caricatures and do not represent the views of those people.", 26)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.custom_minimum_size.x = 1000
	v.add_child(body)
	var press := UiKit.label("Press any button to continue", 26, UiKit.GOLD)
	press.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(press)
	var tw := press.create_tween().set_loops()
	tw.tween_property(press, "modulate:a", 0.55, 0.7)
	tw.tween_property(press, "modulate:a", 1.0, 0.7)
	_shown_at = Time.get_ticks_msec() / 1000.0
	UiKit.fade_in(self)


func _input(event: InputEvent) -> void:
	if Time.get_ticks_msec() / 1000.0 - _shown_at < MIN_SHOW:
		return
	var pressed := (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton) \
		and event.is_pressed() and not event.is_echo()
	if pressed:
		get_viewport().set_input_as_handled()
		set_process_input(false)
		UiKit.go(UiKit.MAIN_MENU)
