class_name HudPlayerCard
extends Control
## Local player's card (bottom-left): slanted anime banner, round portrait (CharacterDef.portrait or
## initials on the character colours), player + fighter name, big Smash-style percent that shifts
## white -> yellow -> orange -> red and shakes/pops on hits, hp bar with a trailing damage ghost.
## Redraws only when hp/percent/colours change or while a hit animation is running.

const W := 640.0
const H := 176.0
const PORTRAIT := 156.0

var _c1 := Color(0.85, 0.08, 0.12)
var _c2 := UiKit.GOLD
var _hp := -1.0  # < 0 until the first set_hp
var _max_hp := 1.0
var _ghost := 0.0          # hp fraction drawn behind the fill, drains after a hit
var _ghost_hold := 0.0
var _percent := -1.0
var _shake := 0.0
var _ko_flash := 0.0

var _portrait: TextureRect
var _initials: Label
var _player_name: Label
var _fighter_name: Label
var _pct: Label
var _pct_sign: Label
var _hp_text: Label
var _pct_home := Vector2.ZERO
var _banner := PackedVector2Array()
var _banner_edge := PackedVector2Array()
var _stripe := PackedVector2Array()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(W, H)
	size = custom_minimum_size
	var sk := 26.0  # slant
	_banner = PackedVector2Array([Vector2(70, 28), Vector2(W, 28), Vector2(W - sk * 1.6, H - 8), Vector2(70, H - 8)])
	_banner_edge = PackedVector2Array([Vector2(70, 22), Vector2(W + 6, 22), Vector2(W - 2, 32), Vector2(70, 32)])
	_stripe = PackedVector2Array([Vector2(W - 150, 28), Vector2(W - 118, 28), Vector2(W - 118 - sk * 1.6, H - 8), Vector2(W - 150 - sk * 1.6, H - 8)])

	_portrait = TextureRect.new()
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.position = Vector2(10, (H - PORTRAIT) * 0.5 + 6)
	_portrait.size = Vector2(PORTRAIT, PORTRAIT) - Vector2(20, 20)
	_portrait.position += Vector2(10, 10)
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.visible = false
	add_child(_portrait)

	_initials = _lbl("", 60, Color.WHITE, 12)
	_initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_initials.position = Vector2(10, (H - PORTRAIT) * 0.5 + 6)
	_initials.size = Vector2(PORTRAIT, PORTRAIT)
	add_child(_initials)

	_player_name = _lbl("PLAYER", 30, Color.WHITE, 8)
	_player_name.position = Vector2(184, 34)
	_player_name.size = Vector2(196, 40)
	_player_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_player_name)

	_fighter_name = _lbl("", 18, UiKit.GOLD, 6)
	_fighter_name.position = Vector2(186, 72)
	_fighter_name.size = Vector2(196, 26)
	_fighter_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_fighter_name)

	_pct = _lbl("0", 104, Color.WHITE, 18)
	_pct.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.08, 0.55))
	_pct.add_theme_constant_override("shadow_offset_x", 4)
	_pct.add_theme_constant_override("shadow_offset_y", 6)
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_pct.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_pct.size = Vector2(210, 130)
	_pct_home = Vector2(W - 262, -38)
	_pct.position = _pct_home
	_pct.pivot_offset = Vector2(150, 100)
	add_child(_pct)
	_pct_sign = _lbl("%", 46, Color.WHITE, 12)
	_pct_sign.position = Vector2(W - 54, 26)
	_pct_sign.size = Vector2(50, 60)
	add_child(_pct_sign)

	_hp_text = _lbl("", 16, Color(1, 1, 1, 0.9), 5)
	_hp_text.position = Vector2(186, 136)
	_hp_text.size = Vector2(300, 22)
	add_child(_hp_text)


func _lbl(text: String, fsize: int, color: Color, outline: int) -> Label:
	var l := UiKit.label(text, fsize, color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.09, 0.95))
	return l


func set_identity(player_name: String, fighter_name: String, c1: Color, c2: Color, portrait: Texture2D) -> void:
	_c1 = c1
	_c2 = c2
	_player_name.text = player_name.to_upper()
	_fighter_name.text = fighter_name
	_fighter_name.add_theme_color_override("font_color", c2.lerp(Color.WHITE, 0.2))
	_portrait.texture = portrait
	_portrait.visible = portrait != null
	_initials.visible = portrait == null
	_initials.text = _make_initials(fighter_name)
	queue_redraw()


static func _make_initials(n: String) -> String:
	var parts := n.strip_edges().split(" ", false)
	if parts.is_empty():
		return "?"
	if parts.size() == 1:
		return parts[0].substr(0, 2).to_upper()
	return (parts[0].substr(0, 1) + parts[parts.size() - 1].substr(0, 1)).to_upper()


func set_hp(hp: float, max_hp: float) -> void:
	var m := maxf(max_hp, 1.0)
	if is_equal_approx(hp, _hp) and is_equal_approx(m, _max_hp):
		return
	var old := _hp / _max_hp if _hp >= 0.0 else 0.0
	_hp = hp
	_max_hp = m
	var f := clampf(hp / m, 0.0, 1.0)
	if f < old:
		_ghost = maxf(_ghost, old)
		_ghost_hold = 0.45
	else:
		_ghost = f
	_hp_text.text = "%d / %d HP" % [roundi(maxf(hp, 0.0)), roundi(m)]
	queue_redraw()


func set_percent(p: float) -> void:
	var shown := roundf(maxf(p, 0.0))
	if shown == _percent:
		return
	var rose := shown > _percent and _percent >= 0.0
	_percent = shown
	_pct.text = str(int(shown))
	var col := percent_color(shown)
	_pct.add_theme_color_override("font_color", col)
	_pct_sign.add_theme_color_override("font_color", col)
	if rose:
		hit(shown)


## Smash-style colour ramp: white 0, yellow ~50, orange ~100, red 150, dark red 200+.
static func percent_color(p: float) -> Color:
	if p < 50.0:
		return Color.WHITE.lerp(Color(1.0, 0.93, 0.3), p / 50.0)
	if p < 100.0:
		return Color(1.0, 0.93, 0.3).lerp(Color(1.0, 0.55, 0.12), (p - 50.0) / 50.0)
	if p < 150.0:
		return Color(1.0, 0.55, 0.12).lerp(Color(1.0, 0.16, 0.12), (p - 100.0) / 50.0)
	return Color(1.0, 0.16, 0.12).lerp(Color(0.75, 0.04, 0.08), clampf((p - 150.0) / 100.0, 0.0, 1.0))


## Pop + shake; stronger at high percent.
func hit(_amount := 0.0) -> void:
	_shake = clampf(0.28 + _percent / 400.0, 0.28, 0.6)
	var k := 1.28 + clampf(_percent / 600.0, 0.0, 0.25)
	_pct.scale = Vector2(k, k)


func knocked_out() -> void:
	_ko_flash = 1.0
	_shake = 0.6
	queue_redraw()


func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		var amp := _shake * 26.0
		_pct.position = _pct_home + Vector2(randf_range(-amp, amp), randf_range(-amp, amp) * 0.6)
		if _shake == 0.0:
			_pct.position = _pct_home
	if _pct.scale.x > 1.0:
		var s := maxf(1.0, _pct.scale.x - delta * 2.2)
		_pct.scale = Vector2(s, s)
	if _ghost_hold > 0.0:
		_ghost_hold -= delta
	else:
		var f := clampf(maxf(_hp, 0.0) / _max_hp, 0.0, 1.0)
		if _ghost > f:
			_ghost = maxf(f, _ghost - delta * 0.6)
			queue_redraw()
	if _ko_flash > 0.0:
		_ko_flash = maxf(0.0, _ko_flash - delta * 1.5)
		queue_redraw()


func _draw() -> void:
	var ink := Color(0.03, 0.04, 0.12, 0.86)
	# drop shadow + banner
	var sh := PackedVector2Array(_banner)
	for i: int in sh.size():
		sh[i] += Vector2(6, 7)
	draw_colored_polygon(sh, Color(0, 0, 0.05, 0.35))
	draw_colored_polygon(_banner, ink.lerp(Color(0.6, 0.02, 0.05, 0.9), _ko_flash))
	draw_colored_polygon(_stripe, Color(_c1, 0.55))
	draw_colored_polygon(_banner_edge, _c2)
	# thin candy-cane line under the top edge
	draw_line(Vector2(78, 38), Vector2(W - 20, 38), Color(1, 1, 1, 0.18), 2.0)

	# hp bar (slanted ends drawn as a polygon per layer)
	var x0 := 186.0
	var x1 := W - 82.0
	var y0 := 116.0
	var h := 18.0
	_bar(x0, x1, y0, h, 1.0, Color(0.0, 0.0, 0.04, 0.9))
	var f := clampf(maxf(_hp, 0.0) / _max_hp, 0.0, 1.0)
	_bar(x0 + 2, x1 - 2, y0 + 2, h - 4, _ghost, Color(1.0, 0.95, 0.85))
	var hcol := Color(0.2, 0.95, 0.45)
	if f < 0.5:
		hcol = Color(1.0, 0.25, 0.2).lerp(Color(1.0, 0.82, 0.2), f * 2.0)
	else:
		hcol = Color(1.0, 0.82, 0.2).lerp(Color(0.2, 0.95, 0.45), (f - 0.5) * 2.0)
	_bar(x0 + 2, x1 - 2, y0 + 2, h - 4, f, hcol)
	_bar(x0 + 2, x1 - 2, y0 + 2, (h - 4) * 0.4, f, Color(1, 1, 1, 0.3))
	# ticks every 10 %
	for i: int in range(1, 10):
		var tx := x0 + (x1 - x0) * float(i) / 10.0
		draw_line(Vector2(tx, y0 + 3), Vector2(tx - 4, y0 + h - 3), Color(0, 0, 0.05, 0.45), 2.0)

	# portrait ring
	var pc := Vector2(10 + PORTRAIT * 0.5, (H - PORTRAIT) * 0.5 + 6 + PORTRAIT * 0.5)
	var r := PORTRAIT * 0.5
	draw_circle(pc + Vector2(4, 6), r + 4, Color(0, 0, 0.05, 0.4))
	draw_circle(pc, r + 4, UiKit.INK)
	draw_circle(pc, r, _c2)
	draw_circle(pc, r - 6, _c1.lerp(Color.WHITE, 0.08))
	if not _portrait.visible:
		# two-tone anime split
		draw_circle(pc + Vector2(r * 0.25, r * 0.3), r * 0.62, Color(_c1.darkened(0.3), 0.8))
		draw_circle(pc - Vector2(r * 0.28, r * 0.35), r * 0.3, Color(1, 1, 1, 0.18))
	draw_arc(pc, r - 3, 0, TAU, 64, Color(1, 1, 1, 0.5), 2.0, true)


func _bar(x0: float, x1: float, y: float, h: float, frac: float, col: Color) -> void:
	if frac <= 0.0:
		return
	var xe := lerpf(x0, x1, clampf(frac, 0.0, 1.0))
	var sk := h * 0.45
	draw_colored_polygon(PackedVector2Array([Vector2(x0 + sk, y), Vector2(xe + sk, y), Vector2(xe, y + h), Vector2(x0, y + h)]), col)
