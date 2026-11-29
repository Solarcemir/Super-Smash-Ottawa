class_name HudMinimap
extends Control
## Minimap for the brawl session: a circular, camera-rotated window onto a map of Ottawa that is
## rendered ONCE from the city data (buildings by height, roads, parks, river), plus a blip per fighter
## (players: large dot in their aura colour + edge arrow when out of range; NPCs: small dots; Carney:
## maple diamond; you: white arrow in the centre). M / gamepad Back+Y toggles a big north-up city map.
## Cost: one 1024² texture + one tiny shader; blips are redrawn at 20 Hz.

const SIZE := 260.0          ## diameter at 1080p
const RANGE_M := 85.0        ## world metres from centre to rim
const TEX := 1024
const REDRAW_HZ := 20.0

var _session: Node
var _data: Object            ## CityData
var _map_tex: Texture2D
var _origin := Vector2.ZERO  ## world xz at texture (0,0)
var _span := 1.0             ## world metres across the texture
var _disc: TextureRect
var _mat: ShaderMaterial
var _overlay: Control
var _big := false
var _acc := 0.0
var _landmarks: Array = []   ## [name, Vector2 world]


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_disc = TextureRect.new()
	_disc.set_anchors_preset(Control.PRESET_FULL_RECT)
	_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://ui/widgets/hud_minimap.gdshader")
	_disc.material = _mat
	add_child(_disc)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_blips)
	add_child(_overlay)
	visible = false
	_find_session.call_deferred()


func _find_session() -> void:
	var n: Node = get_parent()
	while n != null and not ("fighters" in n and "level" in n):
		n = n.get_parent()
	_session = n
	if _session == null:
		return
	var level: Variant = _session.get("level")
	if level is Node and "d" in (level as Node):
		_data = (level as Node).get("d")
	if _data == null:
		return
	_build_map()
	visible = true


func _unhandled_input(event: InputEvent) -> void:
	var toggle := event is InputEventKey and (event as InputEventKey).pressed and not event.is_echo() \
		and (event as InputEventKey).physical_keycode == KEY_M
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed \
			and (event as InputEventJoypadButton).button_index == JOY_BUTTON_Y and Input.is_joy_button_pressed(0, JOY_BUTTON_BACK):
		toggle = true
	if toggle and visible:
		_big = not _big
		_relayout()


func _relayout() -> void:
	var s := SIZE * (3.2 if _big else 1.0)
	custom_minimum_size = Vector2(s, s)
	size = custom_minimum_size
	_mat.set_shader_parameter("big", _big)
	_overlay.queue_redraw()


func _process(dt: float) -> void:
	if not visible or _session == null:
		return
	var me := _me()
	if me == null:
		return
	var p := Vector2(me.global_position.x, me.global_position.z)
	var f := _forward()
	_mat.set_shader_parameter("center_uv", (p - _origin) / _span)
	_mat.set_shader_parameter("fwd", f)
	_mat.set_shader_parameter("radius_uv", RANGE_M / _span)
	_acc += dt
	if _acc >= 1.0 / REDRAW_HZ:
		_acc = 0.0
		_overlay.queue_redraw()


# ------------------------------------------------------------------ blips

func _draw_blips() -> void:
	var me := _me()
	if me == null:
		return
	var c := size * 0.5
	var rad := size.x * 0.5
	var p0 := Vector2(me.global_position.x, me.global_position.z)
	var f := _forward()
	var r := Vector2(-f.y, f.x)
	var font := get_theme_default_font()
	# landmarks
	for lm: Array in _landmarks:
		var s := _to_screen(lm[1], p0, f, r, rad)
		if s.length() < rad - 10.0:
			_diamond(c + s, 6.0, UiKit.GOLD)
			if _big:
				_overlay.draw_string_outline(font, c + s + Vector2(9, 5), str(lm[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.8))
				_overlay.draw_string(font, c + s + Vector2(9, 5), str(lm[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiKit.GOLD)
	var players: Array = (_session.get("fighters") as Dictionary).values()
	for n: Node in get_tree().get_nodes_in_group("fighter"):
		var fi := n as Node3D
		if fi == null or fi == me or not fi.visible or not fi.is_inside_tree():
			continue
		var is_player := fi in players
		var col := _color_of(fi)
		var s := _to_screen(Vector2(fi.global_position.x, fi.global_position.z), p0, f, r, rad)
		var inside := s.length() < rad - 8.0
		if not inside:
			if not is_player:
				continue
			s = s.normalized() * (rad - 11.0)  # clamp to the rim with an arrow
			var dir := s.normalized()
			var tip := c + dir * (rad - 3.0)
			var side := Vector2(-dir.y, dir.x) * 7.0
			_overlay.draw_colored_polygon(PackedVector2Array([tip, tip - dir * 13.0 + side, tip - dir * 13.0 - side]), col)
			continue
		if _char_id(fi) == "carney":
			_diamond(c + s, 8.0, Color(0.9, 0.1, 0.15))
			_diamond(c + s, 4.0, Color.WHITE)
		elif is_player:
			_overlay.draw_circle(c + s, 8.0, Color(0, 0, 0, 0.7))
			_overlay.draw_circle(c + s, 6.0, col)
			_overlay.draw_circle(c + s, 2.2, Color.WHITE)
		else:
			_overlay.draw_circle(c + s, 5.0, Color(0, 0, 0, 0.6))
			_overlay.draw_circle(c + s, 3.6, col.darkened(0.1))
	# you: arrow pointing up (map rotates with the camera), or along your heading on the big map
	var dir_up := Vector2(0, -1) if not _big else f
	var side_v := Vector2(-dir_up.y, dir_up.x)
	var me_c := c + (Vector2.ZERO if not _big else _to_screen(p0, p0, f, r, rad))
	var tri := PackedVector2Array([me_c + dir_up * 12.0, me_c - dir_up * 7.0 + side_v * 8.0, me_c - dir_up * 3.0, me_c - dir_up * 7.0 - side_v * 8.0])
	_overlay.draw_colored_polygon(tri, Color.WHITE)
	_overlay.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[3], tri[0]]), _color_of(me), 2.0, true)
	# north marker on the rim
	var north := _to_screen(p0 + Vector2(0, -1000.0), p0, f, r, rad).normalized() * (rad - 14.0)
	_overlay.draw_string_outline(font, c + north + Vector2(-6, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.9))
	_overlay.draw_string(font, c + north + Vector2(-6, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiKit.ICE)


## world xz -> pixel offset from the minimap centre.
func _to_screen(w: Vector2, p0: Vector2, f: Vector2, r: Vector2, rad: float) -> Vector2:
	if _big:  # north-up, whole city
		var uv := (w - _origin) / _span
		return (uv - Vector2(0.5, 0.5)) * size.x * 0.96
	var m := (w - p0) / RANGE_M * rad
	return Vector2(m.dot(r), -m.dot(f))


func _diamond(p: Vector2, s: float, col: Color) -> void:
	_overlay.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), col)


func _me() -> Node3D:
	var f: Variant = _session.get("local_fighter") if _session != null else null
	return f as Node3D


## Camera forward projected on the map (x, z), normalised. Falls back to the fighter's facing.
func _forward() -> Vector2:
	var cam: Variant = _session.get("camera")
	var b := Basis()
	if cam is Node3D and (cam as Node3D).is_inside_tree():
		var c3 := cam as Node3D
		if c3 is Camera3D:
			b = c3.global_basis
		else:
			var real := c3.find_children("*", "Camera3D", true, false)
			b = (real[0] as Camera3D).global_basis if not real.is_empty() else c3.global_basis
	else:
		var me := _me()
		if me != null:
			b = me.global_basis
	var v := Vector2(-b.z.x, -b.z.z)
	return v.normalized() if v.length() > 0.01 else Vector2(0, -1)


func _char_id(fi: Node) -> String:
	var def: Variant = fi.get("def")
	if def is Resource:
		return str((def as Resource).get("id"))
	return ""


func _color_of(fi: Node) -> Color:
	var def: Variant = fi.get("def")
	if def is Resource:
		var c: Variant = (def as Resource).get("aura_color")
		if c is Color:
			var col := c as Color
			return col.lightened(0.25) if col.get_luminance() < 0.35 else col
	return Color.WHITE


# ------------------------------------------------------------------ map texture (built once)

func _build_map() -> void:
	var half: float = float(_data.get("half"))
	_origin = Vector2(-half, -half)
	_span = half * 2.0
	var vp := SubViewport.new()
	vp.size = Vector2i(TEX, TEX)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.msaa_2d = Viewport.MSAA_4X
	var painter := _MapPainter.new()
	painter.data = _data
	painter.scale_px = float(TEX) / _span
	painter.origin = _origin
	vp.add_child(painter)
	add_child(vp)
	_map_tex = vp.get_texture()
	_mat.set_shader_parameter("map", _map_tex)
	_disc.texture = _map_tex
	_collect_landmarks()


func _collect_landmarks() -> void:
	var want := {"Parliament": "Parliament", "Rideau Centre": "Rideau Centre", "Château Laurier": "Château Laurier",
		"Fairmont Château Laurier": "Château Laurier", "University of Ottawa": "uOttawa", "National Arts Centre": "NAC",
		"ByWard Market": "ByWard Market", "National Gallery": "National Gallery"}
	var seen := {}
	for lm: Dictionary in (_data.get("landmarks") as Array):
		var nm := str(lm.get("name", ""))
		for key: String in want:
			if nm.begins_with(key) and not seen.has(want[key]):
				var p: Array = lm.get("p", [0.0, 0.0])
				seen[want[key]] = true
				_landmarks.append([want[key], Vector2(float(p[0]), float(p[1]))])
	if _session != null and _session.has_method("_parliament_lawn") and not seen.has("Parliament"):
		var v: Vector3 = _session.call("_parliament_lawn")
		_landmarks.append(["Parliament", Vector2(v.x, v.z)])


class _MapPainter extends Node2D:
	var data: Object
	var scale_px := 1.0
	var origin := Vector2.ZERO

	func _px(a: Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		out.resize(a.size())
		for i in a.size():
			var q: Array = a[i]
			out[i] = (Vector2(float(q[0]), float(q[1])) - origin) * scale_px
		return out

	func _poly(a: Array, col: Color) -> void:
		var pts := _px(a)
		if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
			draw_colored_polygon(pts, col)

	func _draw() -> void:
		var tex_size := float(1024)
		draw_rect(Rect2(0, 0, tex_size, tex_size), Color(0.04, 0.05, 0.11))  # night ground
		for p: Dictionary in (data.get("parks") as Array):
			_poly(p.get("r", []), Color(0.05, 0.16, 0.14))
		for w: Dictionary in (data.get("water") as Array):
			_poly(w.get("r", []), Color(0.02, 0.07, 0.2))
		var widths := {"motorway": 16.0, "trunk": 14.0, "primary": 12.0, "secondary": 10.0, "tertiary": 8.0}
		for rd: Dictionary in (data.get("roads") as Array):
			var t := str(rd.get("t", ""))
			if t in ["footway", "path", "steps", "cycleway", "track", "service"]:
				continue
			var w := float(widths.get(t, 6.0)) * scale_px
			var pts := _px(rd.get("p", []))
			if pts.size() >= 2:
				draw_polyline(pts, Color(0.1, 0.55, 0.75), maxf(w, 1.2), true)
		for b: Dictionary in (data.get("buildings") as Array):
			var h := float(b.get("h", 8.0))
			var k := clampf(h / 80.0, 0.0, 1.0)
			var col := Color(0.22, 0.16, 0.38).lerp(Color(0.75, 0.35, 0.95), k)
			_poly(b.get("r", []), col)
