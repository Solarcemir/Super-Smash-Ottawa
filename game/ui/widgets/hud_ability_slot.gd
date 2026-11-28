class_name HudAbilitySlot
extends Control
## One ability slot of the HUD: rounded box (hud_slot.gdshader), icon (AbilityDef.icon or a drawn
## fallback glyph), clockwise cooldown sweep + seconds text, key/button hint, ultimate READY pulse.
## Call set_cooldown(remaining, max) every frame; it only touches nodes when something visible changes.

const SLOT_SHADER := preload("res://ui/widgets/hud_slot.gdshader")
const TIER_NAMES: Array[String] = ["BASIC", "POWER", "ULTIMATE"]

var slot := 0
var box_size := 112.0
var margin := 30.0

var _bg: ColorRect
var _sweep: ColorRect
var _bg_mat: ShaderMaterial
var _sweep_mat: ShaderMaterial
var _icon_tex: TextureRect
var _glyph: HudGlyph
var _secs: Label
var _key: Label
var _key_panel: PanelContainer
var _name: Label
var _ready_lbl: Label

var _last_secs := -1
var _last_progress := -1.0
var _cooling := true
var _flash := 0.0
var _ready_t := 0.0
var _c1 := Color.RED
var _c2 := UiKit.GOLD


func _init(p_slot: int, p_box: float) -> void:
	slot = p_slot
	box_size = p_box
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(box_size, box_size + 54.0)
	size = custom_minimum_size
	_build()


func _build() -> void:
	var full := box_size + margin * 2.0
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = SLOT_SHADER
	_bg = _rect(_bg_mat, full)
	_bg_mat.set_shader_parameter("layer", 0)

	_icon_tex = TextureRect.new()
	_icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_tex.position = Vector2(box_size * 0.14, box_size * 0.14)
	_icon_tex.size = Vector2(box_size * 0.72, box_size * 0.72)
	_icon_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_tex.visible = false
	add_child(_icon_tex)

	_glyph = HudGlyph.new()
	_glyph.kind = slot
	_glyph.position = Vector2.ZERO
	_glyph.size = Vector2(box_size, box_size)
	add_child(_glyph)

	_sweep_mat = ShaderMaterial.new()
	_sweep_mat.shader = SLOT_SHADER
	_sweep = _rect(_sweep_mat, full)
	_sweep_mat.set_shader_parameter("layer", 1)

	_secs = _label("", int(box_size * 0.36), Color.WHITE)
	_secs.add_theme_constant_override("outline_size", 10)
	_secs.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.08, 0.95))
	_secs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_secs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_secs.position = Vector2.ZERO
	_secs.size = Vector2(box_size, box_size)
	add_child(_secs)

	# Key / button hint: small keycap pill overlapping the bottom edge of the box.
	_key_panel = PanelContainer.new()
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(0.98, 0.98, 1.0)
	ks.border_color = UiKit.INK
	ks.set_border_width_all(2)
	ks.border_width_bottom = 4
	ks.set_corner_radius_all(7)
	ks.content_margin_left = 8; ks.content_margin_right = 8
	ks.content_margin_top = 0; ks.content_margin_bottom = 1
	ks.anti_aliasing = true
	_key_panel.add_theme_stylebox_override("panel", ks)
	_key_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_key = _label("", 17, UiKit.INK)
	_key.add_theme_constant_override("outline_size", 0)
	_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_key_panel.add_child(_key)
	add_child(_key_panel)

	_name = _label(TIER_NAMES[slot], 16, Color(1, 1, 1, 0.95))
	_name.add_theme_constant_override("outline_size", 6)
	_name.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.1, 0.9))
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.position = Vector2(-14.0, box_size + 22.0)
	_name.size = Vector2(box_size + 28.0, 40.0)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.max_lines_visible = 2
	_name.add_theme_constant_override("line_spacing", -1)
	add_child(_name)

	_ready_lbl = _label("READY!", 22, UiKit.GOLD)
	_ready_lbl.add_theme_constant_override("outline_size", 8)
	_ready_lbl.add_theme_color_override("font_outline_color", Color(0.45, 0.02, 0.06))
	_ready_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ready_lbl.position = Vector2(-20.0, -34.0)
	_ready_lbl.size = Vector2(box_size + 40.0, 28.0)
	_ready_lbl.pivot_offset = _ready_lbl.size * 0.5
	_ready_lbl.visible = false
	add_child(_ready_lbl)
	set_key_text("")


func _rect(mat: ShaderMaterial, full: float) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.position = Vector2(-margin, -margin)
	r.size = Vector2(full, full)
	r.material = mat
	mat.set_shader_parameter("rect_size", Vector2(full, full))
	mat.set_shader_parameter("margin", margin)
	mat.set_shader_parameter("corner", box_size * 0.2)
	add_child(r)
	return r


func _label(text: String, fsize: int, color: Color) -> Label:
	var l := UiKit.label(text, fsize, color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func set_colors(c1: Color, c2: Color) -> void:
	_c1 = c1
	_c2 = UiKit.GOLD if slot == 2 else c2
	for m: ShaderMaterial in [_bg_mat, _sweep_mat]:
		m.set_shader_parameter("color_a", _c1)
		m.set_shader_parameter("color_b", _c2)
	_glyph.c1 = c1
	_glyph.c2 = c2
	_glyph.queue_redraw()


func set_ability(display_name: String, icon: Texture2D) -> void:
	_name.text = display_name.to_upper() if not display_name.is_empty() else TIER_NAMES[slot]
	_icon_tex.texture = icon
	_icon_tex.visible = icon != null
	_glyph.visible = icon == null


func set_key_text(t: String) -> void:
	if _key.text == t and t != "":
		return
	_key.text = t
	_key_panel.visible = not t.is_empty()
	_key_panel.reset_size()
	var ksz: Vector2 = _key_panel.get_combined_minimum_size()
	_key_panel.size = ksz
	_key_panel.position = Vector2((box_size - ksz.x) * 0.5, box_size - ksz.y * 0.5 + 2.0)


## remaining/max in seconds. Cheap when nothing changed.
func set_cooldown(remaining: float, max_cd: float) -> void:
	var prog := 0.0
	if remaining > 0.0 and max_cd > 0.0:
		prog = clampf(remaining / max_cd, 0.0, 1.0)
	# quantise so the uniform is only re-sent when the sweep visibly moves (~0.25 deg)
	prog = roundf(prog * 1440.0) / 1440.0
	var was_cooling_visibly := _last_progress > 0.0
	if prog != _last_progress:
		_last_progress = prog
		_sweep_mat.set_shader_parameter("progress", prog)
	var cooling := remaining > 0.05
	if cooling != _cooling:
		_cooling = cooling
		_glyph.modulate = Color(0.6, 0.62, 0.7, 0.85) if cooling else Color.WHITE
		_icon_tex.modulate = _glyph.modulate
		if not cooling and was_cooling_visibly:
			_flash = 1.0  # came off cooldown
			_ready_t = 0.0
		_ready_lbl.visible = slot == 2 and not cooling
		_bg_mat.set_shader_parameter("ready_glow", 0.0 if cooling or slot != 2 else 1.0)
	# label code: whole seconds (> 0), tenths below 1 s (< 0), 0 = ready
	var code := 0
	if cooling:
		code = ceili(remaining) if remaining >= 1.0 else -ceili(remaining * 10.0)
	if code != _last_secs:
		_last_secs = code
		if code > 0:
			_secs.text = str(code)
		elif code < 0:
			_secs.text = "%.1f" % (float(-code) / 10.0)
		else:
			_secs.text = ""


## Called when this ability is cast (fighter signal ability_cast).
func pulse() -> void:
	_flash = 0.8
	pivot_offset = Vector2(box_size, box_size) * 0.5
	scale = Vector2(1.14, 1.14)


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 3.5)
		_bg_mat.set_shader_parameter("flash", _flash)
	if scale.x > 1.0:
		var s := maxf(1.0, scale.x - delta * 1.2)
		scale = Vector2(s, s)
	if _ready_lbl.visible:
		_ready_t += delta
		var k := 1.0 + 0.08 * sin(_ready_t * 6.0)
		_ready_lbl.scale = Vector2(k, k)


## Fallback icon drawn with primitives (no font glyph dependency): slashes / burst / star.
class HudGlyph:
	extends Control
	var kind := 0
	var c1 := Color.RED
	var c2 := Color.GOLD
	var _pts := PackedVector2Array()
	var _inner := PackedVector2Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(_rebuild)

	func _rebuild() -> void:
		_compute()
		queue_redraw()

	func _compute() -> void:
		var c := size * 0.5
		var r := size.x * 0.33
		_pts = PackedVector2Array()
		_inner = PackedVector2Array()
		if kind == 1:
			_star(c, r, r * 0.55, 8, _pts)
			_star(c, r * 0.62, r * 0.34, 8, _inner)
		elif kind == 2:
			_star(c + Vector2(0, r * 0.06), r * 1.08, r * 0.45, 5, _pts)
			_star(c + Vector2(0, r * 0.06), r * 0.68, r * 0.28, 5, _inner)

	func _star(c: Vector2, ro: float, ri: float, n: int, out: PackedVector2Array) -> void:
		for i: int in n * 2:
			var a := -PI * 0.5 + PI * float(i) / float(n)
			var rr := ro if i % 2 == 0 else ri
			out.append(c + Vector2(cos(a), sin(a)) * rr)

	func _draw() -> void:
		if kind != 0 and _pts.is_empty() and size.x > 0.0:
			_compute()
		var c := size * 0.5
		var r := size.x * 0.33
		var outline := Color(0.03, 0.03, 0.1, 0.9)
		var light := c2.lerp(Color.WHITE, 0.35)
		if kind == 0:
			# three claw/candy-cane slashes
			for i: int in 3:
				var o := Vector2(-r * 0.55 + r * 0.55 * float(i), 0.0)
				var a := c + o + Vector2(r * 0.42, -r * 0.85)
				var b := c + o + Vector2(-r * 0.42, r * 0.85)
				draw_line(a, b, outline, r * 0.36, true)
				draw_line(a, b, light, r * 0.2, true)
		elif _pts.size() > 0:
			var shadow := PackedVector2Array(_pts)
			for i: int in shadow.size():
				shadow[i] += Vector2(0, 3)
			draw_colored_polygon(shadow, outline)
			draw_colored_polygon(_pts, light)
			draw_colored_polygon(_inner, Color.WHITE if kind == 2 else c1.lerp(Color.WHITE, 0.25))
			var closed := PackedVector2Array(_pts)
			closed.append(_pts[0])
			draw_polyline(closed, outline, 3.0, true)
