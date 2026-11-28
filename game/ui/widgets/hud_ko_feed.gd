class_name HudKoFeed
extends Control
## Top-right kill feed: "Santa [KO] Frosty" pills that slide in, stack downward, and fade after a few s.
## Anchor this Control's top-right corner where the feed should start; entries grow to the left.
## Nodes are only created on push (rare), never per frame.

const MAX_ENTRIES := 6
const HOLD := 5.0
const ROW_H := 44.0
const GAP := 6.0

var _entries: Array[Control] = []
var _panel_style: StyleBoxFlat
var _badge_style: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel_style = StyleBoxFlat.new()
	_panel_style.bg_color = Color(0.03, 0.04, 0.12, 0.82)
	_panel_style.border_color = Color(1, 1, 1, 0.14)
	_panel_style.set_border_width_all(1)
	_panel_style.border_width_right = 5
	_panel_style.set_corner_radius_all(8)
	_panel_style.skew = Vector2(-0.18, 0.0)
	_panel_style.content_margin_left = 18; _panel_style.content_margin_right = 18
	_panel_style.content_margin_top = 4; _panel_style.content_margin_bottom = 4
	_panel_style.anti_aliasing = true
	_badge_style = StyleBoxFlat.new()
	_badge_style.bg_color = Color(0.85, 0.08, 0.12)
	_badge_style.border_color = UiKit.GOLD
	_badge_style.set_border_width_all(2)
	_badge_style.set_corner_radius_all(5)
	_badge_style.skew = Vector2(-0.18, 0.0)
	_badge_style.content_margin_left = 9; _badge_style.content_margin_right = 9
	_badge_style.content_margin_top = 0; _badge_style.content_margin_bottom = 0
	_badge_style.anti_aliasing = true


## attacker_name empty = environment KO (fell / river / out of bounds): shows "<victim> FELL".
func push(attacker_name: String, victim_name: String, attacker_color: Color, victim_color: Color, verb := "KO") -> void:
	var p := PanelContainer.new()
	var st: StyleBoxFlat = _panel_style.duplicate()
	st.border_color = Color(attacker_color if not attacker_name.is_empty() else victim_color, 0.95)
	st.border_width_left = 1
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(row)
	if not attacker_name.is_empty():
		row.add_child(_name_label(attacker_name, attacker_color))
	var bp := PanelContainer.new()
	bp.add_theme_stylebox_override("panel", _badge_style)
	var badge := UiKit.label(verb if not attacker_name.is_empty() else "FELL", 18, Color.WHITE)
	badge.add_theme_constant_override("outline_size", 4)
	badge.add_theme_color_override("font_outline_color", Color(0.35, 0.0, 0.03))
	bp.add_child(badge)
	row.add_child(bp)
	row.add_child(_name_label(victim_name, victim_color))
	add_child(p)
	p.reset_size()
	var w: float = p.get_combined_minimum_size().x
	p.size = Vector2(w, ROW_H)
	p.position = Vector2(-w + 80.0, 0.0)
	p.modulate.a = 0.0
	_entries.push_front(p)
	while _entries.size() > MAX_ENTRIES:
		var old: Control = _entries.pop_back()
		old.queue_free()
	_layout()
	var tw := p.create_tween()
	tw.set_parallel(true)
	tw.tween_property(p, "position:x", -w, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.chain().tween_interval(HOLD)
	tw.chain().tween_property(p, "modulate:a", 0.0, 0.6)
	tw.chain().tween_callback(_expire.bind(p))


func _name_label(n: String, c: Color) -> Label:
	var l := UiKit.label(n, 22, readable(c))
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.01, 0.06, 0.95))
	return l


func _expire(p: Control) -> void:
	_entries.erase(p)
	p.queue_free()
	_layout()


func _layout() -> void:
	for i: int in _entries.size():
		var e: Control = _entries[i]
		var y := float(i) * (ROW_H + GAP)
		if is_zero_approx(e.position.y) and i == 0:
			continue
		e.create_tween().tween_property(e, "position:y", y, 0.15)


func clear() -> void:
	for e: Control in _entries:
		e.queue_free()
	_entries.clear()


## Character colours can be dark (Kim's black, Tung Tung's brown): lift them so they read on the ink pill.
static func readable(c: Color) -> Color:
	var out := c.lerp(Color.WHITE, 0.3)
	var lum := out.get_luminance()
	if lum < 0.62:
		out = out.lerp(Color.WHITE, clampf((0.62 - lum) * 1.4, 0.0, 0.8))
	return out
