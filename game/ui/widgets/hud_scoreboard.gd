class_name HudScoreboard
extends CenterContainer
## Hold-Tab / gamepad-Back scoreboard: players, fighter, KOs, falls, ping. Sorted by KOs then falls.
## Rows are rebuilt only when set_rows() gets different data while visible (or on open).

const COLS: Array[String] = ["", "PLAYER", "FIGHTER", "KOs", "FALLS", "PING"]
const WIDTHS: Array[float] = [16.0, 300.0, 300.0, 90.0, 90.0, 90.0]

var _list: VBoxContainer
var _rows: Array[Dictionary] = []
var _dirty := true
var _title: Label
var _row_style: StyleBoxFlat
var _me_style: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color(0.03, 0.04, 0.12, 0.9)
	ps.border_color = UiKit.GOLD
	ps.set_border_width_all(3)
	ps.border_width_top = 6
	ps.set_corner_radius_all(16)
	ps.content_margin_left = 34; ps.content_margin_right = 34
	ps.content_margin_top = 22; ps.content_margin_bottom = 28
	ps.shadow_color = Color(0, 0, 0.05, 0.5)
	ps.shadow_size = 18
	ps.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", ps)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	_title = UiKit.title("SCOREBOARD", 52)
	v.add_child(_title)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	for i: int in COLS.size():
		var l := UiKit.label(COLS[i], 18, Color(1, 1, 1, 0.55))
		l.custom_minimum_size.x = WIDTHS[i]
		if i >= 3:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.add_child(l)
	var hm := MarginContainer.new()
	hm.add_theme_constant_override("margin_left", 14)
	hm.add_child(head)
	v.add_child(hm)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	v.add_child(_list)
	_row_style = StyleBoxFlat.new()
	_row_style.bg_color = Color(1, 1, 1, 0.06)
	_row_style.set_corner_radius_all(8)
	_row_style.content_margin_left = 14; _row_style.content_margin_right = 14
	_row_style.content_margin_top = 6; _row_style.content_margin_bottom = 6
	_me_style = _row_style.duplicate()
	_me_style.bg_color = Color(UiKit.GOLD, 0.2)
	_me_style.border_color = UiKit.GOLD
	_me_style.set_border_width_all(2)
	visible = false
	visibility_changed.connect(func() -> void:
		if visible and _dirty:
			_rebuild())


## rows: [{name, character_id, kos, falls, ping (ms, -1 = n/a), is_me}]
func set_rows(rows: Array[Dictionary]) -> void:
	if rows == _rows:
		return
	_rows = rows.duplicate(true)
	_dirty = true
	if visible:
		_rebuild()


func _rebuild() -> void:
	_dirty = false
	for c: Node in _list.get_children():
		c.queue_free()
	var sorted: Array[Dictionary] = _rows.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("kos", 0)) != int(b.get("kos", 0)):
			return int(a.get("kos", 0)) > int(b.get("kos", 0))
		return int(a.get("falls", 0)) < int(b.get("falls", 0)))
	for r: Dictionary in sorted:
		var info: Dictionary = UiKit.character(str(r.get("character_id", "")))
		var c1: Color = info.get("c1", UiKit.ICE)
		var rp := PanelContainer.new()
		rp.add_theme_stylebox_override("panel", _me_style if bool(r.get("is_me", false)) else _row_style)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		rp.add_child(row)
		var sw := ColorRect.new()
		sw.color = c1
		sw.custom_minimum_size = Vector2(WIDTHS[0], 30)
		row.add_child(sw)
		var ping := int(r.get("ping", -1))
		var cells: Array = [
			[str(r.get("name", "?")), Color.WHITE],
			[str(info.get("name", r.get("character_id", "?"))), HudKoFeed.readable(c1)],
			[str(r.get("kos", 0)), UiKit.GOLD],
			[str(r.get("falls", 0)), Color(1, 1, 1, 0.75)],
			["%d ms" % ping if ping >= 0 else "--", _ping_color(ping)],
		]
		for i: int in cells.size():
			var cell: Array = cells[i]
			var l := UiKit.label(str(cell[0]), 24, cell[1] as Color)
			l.custom_minimum_size.x = WIDTHS[i + 1]
			l.clip_text = true
			if i >= 2:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(l)
		_list.add_child(rp)


static func _ping_color(ms: int) -> Color:
	if ms < 0:
		return Color(1, 1, 1, 0.4)
	if ms < 60:
		return Color(0.4, 1.0, 0.55)
	if ms < 120:
		return Color(1.0, 0.85, 0.3)
	return Color(1.0, 0.35, 0.3)
