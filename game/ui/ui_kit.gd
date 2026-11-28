class_name UiKit
extends RefCounted
## Shared UI helpers: theme, roster fallback data, scene navigation, Net lookup.
## Every screen in ui/ uses this so the look stays consistent and controller-friendly.

const BOOT := "res://ui/boot.tscn"
const MAIN_MENU := "res://ui/main_menu.tscn"
const LOBBY := "res://ui/lobby.tscn"
const CHARACTER_SELECT := "res://ui/character_select.tscn"
const RESULTS := "res://ui/results.tscn"
const SESSION := "res://modes/session.tscn"

const GOLD := Color(1.0, 0.78, 0.25)
const RED := Color(0.9, 0.12, 0.18)
const GREEN := Color(0.15, 0.75, 0.38)
const ICE := Color(0.75, 0.9, 1.0)
const INK := Color(0.04, 0.05, 0.12)

## Fallback roster shown until fighters/roster/<id>/character.tres exists (then that wins).
## Names of characters owned by others use the parody names from docs/ROSTER.md (team decision #3).
const ROSTER: Array[Dictionary] = [
	{"id": "santa", "name": "Santa Claus", "role": "All-rounder", "c1": Color(0.85, 0.08, 0.12), "c2": Color(1.0, 0.8, 0.3),
		"abilities": ["Ho-Ho-Hook", "Present Grenade", "Naughty-List Eye Lasers"]},
	{"id": "grinch", "name": "The Grumch", "role": "Thief / trickster", "c1": Color(0.45, 0.75, 0.1), "c2": Color(0.45, 0.15, 0.6),
		"abilities": ["Grabby Claws", "Stole Your Christmas", "Heart Grew Three Sizes"]},
	{"id": "tungtung", "name": "Tung Tung Tung Sahur", "role": "Heavy bruiser", "c1": Color(0.45, 0.27, 0.12), "c2": Color(1.0, 0.45, 0.05),
		"abilities": ["Tung", "Home Run", "Wake-Up Call"]},
	{"id": "rudolph", "name": "Blinky the Reindeer", "role": "Ranged / blinder", "c1": Color(1.0, 0.1, 0.1), "c2": Color(0.08, 0.12, 0.4),
		"abilities": ["Antler Jab", "Nose Beam", "Lead the Sleigh"]},
	{"id": "frosty", "name": "Snowbert", "role": "Zoner / control", "c1": Color(0.6, 0.85, 1.0), "c2": Color(0.95, 0.97, 1.0),
		"abilities": ["Snowball Volley", "Carrot Missile", "Hard Freeze"]},
	{"id": "spiderman", "name": "Spider-Elf", "role": "Mobility / grabs", "c1": Color(0.85, 0.1, 0.15), "c2": Color(0.1, 0.25, 0.8),
		"abilities": ["Web Jab", "Web Yank", "Christmas Lights Web"]},
	{"id": "cena", "name": "John Cena", "role": "Grappler", "c1": Color(0.3, 0.6, 0.2), "c2": Color(1.0, 0.55, 0.1),
		"abilities": ["Five Knuckle Shuffle", "You Can't See Me", "Attitude Adjustment"]},
	{"id": "trump", "name": "Donald Trump", "role": "Builder / area denial", "c1": Color(1.0, 0.75, 0.2), "c2": Color(0.8, 0.1, 0.12),
		"abilities": ["Tremendous Slap", "Build the Wall", "Tariff Storm"]},
	{"id": "kim", "name": "Kim Jong-un", "role": "Explosives", "c1": Color(0.08, 0.08, 0.1), "c2": Color(1.0, 0.2, 0.15),
		"abilities": ["Supreme Clap", "Rocket Man", "Grand Toy Parade"]},
	{"id": "carney", "name": "Mark Carney", "role": "Defender / reflector", "c1": Color(0.85, 0.1, 0.12), "c2": Color(1.0, 1.0, 1.0),
		"abilities": ["Elbows Up", "Rate Cut", "Counter-Tariffs"]},
	{"id": "jensen", "name": "Jensen Huang", "role": "Summoner / buffs", "c1": Color(0.46, 0.73, 0.0), "c2": Color(0.08, 0.08, 0.08),
		"abilities": ["Leather Jacket Whip", "The More You Buy", "RTX ON"]},
]

## Passed from the session to ui/results.tscn: {"scores": [{peer_id, name, character_id, kos, falls}]}.
static var last_results: Dictionary = {}

static var _theme: Theme
static var _stub: Node


## The real Net autoload (T0.3) if present, otherwise a local stand-in with the same API.
## Safe to call from any _ready: the stub is cached and added to root deferred (root is busy
## setting up children during scene changes, so a direct add_child would fail).
static func net() -> Node:
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	var n: Node = root.get_node_or_null("Net")
	if n != null:
		return n
	if _stub == null or not is_instance_valid(_stub):
		_stub = root.get_node_or_null("NetStub")
	if _stub == null:
		_stub = (load("res://ui/dev/net_stub.gd") as GDScript).new()
		_stub.name = "NetStub"
		root.add_child.call_deferred(_stub)
	return _stub


## Load the gameplay session; until modes/session.tscn exists (T0.1) show a notice instead.
static func launch_session(from: Control) -> void:
	if ResourceLoader.exists(SESSION):
		go(SESSION)
		return
	toast(from, "Match would start here: modes/session.tscn arrives with T0.1")


## Short notice in the middle of the screen that fades out.
static func toast(parent: Control, text: String) -> void:
	var l := label(text, 24, Color.WHITE)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.5, 0.05, 0.1, 0.92), GOLD, 3, 14, 20))
	p.add_child(l)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.z_index = 10
	parent.add_child(p)
	var tw := p.create_tween()
	tw.tween_interval(2.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)


static func go(path: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.change_scene_to_file.call_deferred(path)


## Roster entry by id: character.tres values when the fighter exists, fallback table otherwise.
static func character(id: String) -> Dictionary:
	var out: Dictionary = {}
	for e: Dictionary in ROSTER:
		if e["id"] == id:
			out = e.duplicate()
	var path := "res://fighters/roster/%s/character.tres" % id
	if ResourceLoader.exists(path):
		var def: Resource = load(path)
		if def != null:
			out["name"] = def.get("display_name")
			out["c1"] = def.get("aura_color")
			var portrait: Variant = def.get("portrait")
			if portrait is Texture2D:
				out["portrait"] = portrait
			var abil: Variant = def.get("abilities")
			if abil is Array and (abil as Array).size() == 3:
				var names: Array[String] = []
				for a: Resource in abil:
					names.append(str(a.get("display_name")))
				out["abilities"] = names
	return out


## Godot's built-in ui_accept / ui_cancel have no gamepad buttons; add A / B (and Start) at runtime
## so every screen is controller-navigable. Part A may also add them to project.godot in T0.1;
## this is then a no-op.
static func ensure_pad_actions() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_accept", JOY_BUTTON_START], ["ui_cancel", JOY_BUTTON_B]]:
		var action: StringName = pair[0]
		var btn: JoyButton = pair[1]
		var have := false
		for ev: InputEvent in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
				have = true
		if not have:
			var e := InputEventJoypadButton.new()
			e.button_index = btn
			e.device = -1
			InputMap.action_add_event(action, e)


## Call first in every screen's _ready: theme, gamepad actions, and resolution-independent layout
## (screens are authored for 1920x1080 and scaled to the window; the previous window scaling is
## restored when the screen leaves, so the session/HUD keep whatever project.godot says).
static func setup_screen(c: Control) -> void:
	c.theme = theme()
	var w: Window = c.get_window()
	var prev_mode: Window.ContentScaleMode = w.content_scale_mode
	var prev_aspect: Window.ContentScaleAspect = w.content_scale_aspect
	var prev_size: Vector2i = w.content_scale_size
	w.content_scale_size = Vector2i(1920, 1080)
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	c.tree_exiting.connect(func() -> void:
		w.content_scale_mode = prev_mode
		w.content_scale_aspect = prev_aspect
		w.content_scale_size = prev_size)


static func theme() -> Theme:
	ensure_pad_actions()
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 22
	var bold := SystemFont.new()
	bold.font_names = PackedStringArray(["Montserrat", "Arial Black", "Segoe UI Black", "DejaVu Sans", "Sans-Serif"])
	bold.font_weight = 800
	t.default_font = bold

	var normal := _box(Color(0.07, 0.09, 0.2, 0.85), Color(1, 1, 1, 0.12), 2)
	var hover := _box(Color(0.12, 0.15, 0.32, 0.95), GOLD * Color(1, 1, 1, 0.6), 2)
	var focus := _box(Color(0.78, 0.08, 0.14, 0.6), GOLD, 4)
	focus.shadow_color = Color(1.0, 0.75, 0.2, 0.35)
	focus.shadow_size = 14
	focus.expand_margin_left = 4; focus.expand_margin_right = 4
	focus.expand_margin_top = 4; focus.expand_margin_bottom = 4
	var pressed := _box(Color(0.55, 0.07, 0.12, 0.95), GOLD, 2)
	var disabled := _box(Color(0.05, 0.06, 0.1, 0.5), Color(1, 1, 1, 0.05), 2)
	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("focus", type, focus)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_color("font_color", type, Color(0.92, 0.94, 1.0))
		t.set_color("font_hover_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, Color.WHITE)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.38))
		t.set_font_size("font_size", type, 26)

	var field := _box(Color(0.02, 0.03, 0.08, 0.9), Color(1, 1, 1, 0.2), 2)
	t.set_stylebox("normal", "LineEdit", field)
	var field_focus := _box(Color(0, 0, 0, 0), GOLD, 4)
	field_focus.expand_margin_left = 4; field_focus.expand_margin_right = 4
	field_focus.expand_margin_top = 4; field_focus.expand_margin_bottom = 4
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_font_size("font_size", "LineEdit", 24)

	t.set_stylebox("panel", "PanelContainer", _box(Color(0.03, 0.04, 0.12, 0.86), Color(1, 1, 1, 0.14), 2, 18, 28))
	t.set_color("font_color", "Label", Color(0.92, 0.94, 1.0))
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "Label", 4)
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 14)
	_theme = t
	return t


static func _box(bg: Color, border: Color, bw: int, radius := 12, pad := 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad + 8; s.content_margin_right = pad + 8
	s.content_margin_top = pad * 0.6; s.content_margin_bottom = pad * 0.6
	s.anti_aliasing = true
	return s


## Full-screen animated backdrop: night sky gradient, Ottawa skyline, bokeh Christmas lights, snow.
static func add_backdrop(parent: Control, tint := Color(1, 1, 1)) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://ui/backdrop.gdshader")
	m.set_shader_parameter("tint", tint)
	r.material = m
	parent.add_child(r)
	parent.move_child(r, 0)
	return r


static func title(text: String, size := 96) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", GOLD)
	l.add_theme_color_override("font_outline_color", Color(0.45, 0.02, 0.06))
	l.add_theme_constant_override("outline_size", maxi(6, size / 8))
	l.add_theme_color_override("font_shadow_color", Color(1.0, 0.3, 0.2, 0.45))
	l.add_theme_constant_override("shadow_offset_y", 6)
	return l


static func label(text: String, size := 22, color := Color(0.92, 0.94, 1.0)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, on_press: Callable, min_width := 380) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 64)
	b.pressed.connect(on_press)
	b.focus_entered.connect(func() -> void: _pop(b))
	b.mouse_entered.connect(func() -> void:
		if not b.disabled:
			b.grab_focus())
	return b


static func _pop(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(1.06, 1.06), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.12)


## Fade a freshly opened screen in (call from _ready).
static func fade_in(c: CanvasItem) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.25)


## A centred column for a screen's content.
static func column(parent: Control, width := 640.0) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = width
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	return v


## Small "A  Select   B  Back" style hint bar along the bottom, on a dark pill for contrast.
static func hint_bar(parent: Control, text: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.0, 0.0, 0.05, 0.7), Color(1, 1, 1, 0.1), 1, 20, 10))
	p.add_child(label(text, 18, Color(1, 1, 1, 0.85)))
	p.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_bottom = -14
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p
