class_name CharacterCard
extends Button
## One portrait tile on the character-select grid. Draws the real portrait when the character has one,
## otherwise a placeholder: diagonal split of the fighter's two signature colours + initials.

var char_id := ""
var info: Dictionary = {}
var taken_by := ""   # names of other players who picked this fighter
var picked := false  # this player's actual pick: a fixed frame, so hover (glow) never looks like the selection
var npc := false     # host chose this fighter as an NPC brawler
var _glow := 0.0


func setup(id: String) -> void:
	show_character(id)
	custom_minimum_size = Vector2(196, 220)
	focus_mode = Control.FOCUS_ALL
	text = ""
	add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	focus_entered.connect(_set_glow.bind(1.0))
	focus_exited.connect(_set_glow.bind(0.0))
	mouse_entered.connect(grab_focus)


## Change which fighter this card shows (also used by the big preview, which is not focusable).
func show_character(id: String) -> void:
	char_id = id
	info = UiKit.character(id) if id != "random" else {
		"id": "random", "name": "Random", "role": "Surprise me", "c1": Color(0.3, 0.3, 0.4), "c2": UiKit.GOLD,
		"abilities": ["?", "?", "?"]}
	queue_redraw()


func _set_glow(v: float) -> void:
	pivot_offset = size * 0.5
	var tw := create_tween().set_parallel()
	tw.tween_method(func(g: float) -> void: _glow = g; queue_redraw(), _glow, v, 0.12)
	tw.tween_property(self, "scale", Vector2.ONE * (1.07 if v > 0.5 else 1.0), 0.12)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var c1: Color = info.get("c1", Color.GRAY)
	var c2: Color = info.get("c2", Color.WHITE)
	if _glow > 0.0:
		draw_rect(r.grow(6.0 * _glow), Color(c1.lightened(0.3), 0.55 * _glow), true)
	var portrait: Variant = info.get("portrait")
	if portrait is Texture2D:
		draw_texture_rect(portrait as Texture2D, r, false)
	else:
		draw_rect(r, c1.darkened(0.35))
		var tri := PackedVector2Array([Vector2(r.size.x, 0), r.size, Vector2(0, r.size.y)])
		draw_colored_polygon(tri, c2.darkened(0.25))
		# soft spotlight
		draw_circle(r.size * Vector2(0.5, 0.42), r.size.x * 0.36, Color(1, 1, 1, 0.08))
		var initials := _initials(str(info.get("name", "?")))
		var font := get_theme_default_font()
		var fs := int(r.size.x * 0.4)
		var tw := font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(font, Vector2((r.size.x - tw) * 0.5, r.size.y * 0.55), initials,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, Color(0, 0, 0, 0.55))
		draw_string(font, Vector2((r.size.x - tw) * 0.5, r.size.y * 0.55), initials,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	# name strip
	var sh := 44.0 * maxf(1.0, floorf(r.size.x / 180.0))
	var strip := Rect2(0, r.size.y - sh, r.size.x, sh)
	draw_rect(strip, Color(0, 0, 0, 0.6))
	var font2 := get_theme_default_font()
	var label := str(info.get("name", "?"))
	var fs2 := (18 if label.length() < 16 else 14) * maxi(1, int(r.size.x / 180.0))
	var w := font2.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
	draw_string(font2, Vector2((r.size.x - w) * 0.5, r.size.y - sh * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, Color.WHITE)
	if not taken_by.is_empty():
		draw_rect(Rect2(0, 0, r.size.x, 30), Color(0, 0, 0, 0.6))
		draw_string(font2, Vector2(8, 21), taken_by, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16, 15, UiKit.GOLD)
	if npc:
		var tag := "NPC"
		var tw2 := font2.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_rect(Rect2(r.size.x - tw2 - 14, r.size.y - sh - 24, tw2 + 10, 22), Color(0.75, 0.1, 0.12, 0.9))
		draw_string(font2, Vector2(r.size.x - tw2 - 9, r.size.y - sh - 8), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.WHITE)
	# frame: hover = thin glow; the real pick = thick gold frame + PICKED tag
	if picked:
		draw_rect(r.grow(2.0), UiKit.GOLD, false, 6.0)
		var pt := "PICKED"
		var pw := font2.get_string_size(pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_rect(Rect2((r.size.x - pw) * 0.5 - 8, r.size.y - sh - 28, pw + 16, 24), UiKit.GOLD)
		draw_string(font2, Vector2((r.size.x - pw) * 0.5, r.size.y - sh - 10), pt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiKit.INK)
	elif _glow > 0.0:
		draw_rect(r, Color(1, 1, 1, 0.35 + 0.4 * _glow), false, 2.0 + 1.5 * _glow)
	else:
		draw_rect(r, Color(1, 1, 1, 0.15), false, 2.0)


static func _initials(n: String) -> String:
	var parts := n.split(" ", false)
	if parts.size() == 1:
		return parts[0].substr(0, 2).to_upper()
	return (parts[0].substr(0, 1) + parts[parts.size() - 1].substr(0, 1)).to_upper()
