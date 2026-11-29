class_name CombatOverlay
extends Control
## Screen guides for the local player (drawn in its own CanvasLayer by the session):
## - Enemy arrows: a ring of arrows around the crosshair pointing at the nearest enemies, coloured with each
##   fighter's aura; players are bigger with a white outline, NPCs smaller; closer = more opaque, with metres.
## - Hit direction: a red wedge on an outer ring towards whoever just hit you, plus a short red vignette.

const MAX_ARROWS := 8
const RING := 150.0
const HIT_RING := 190.0
const HIT_TIME := 0.9

var session: Node
var _hits: Array[Dictionary] = []   ## {angle, t, strength}
var _vignette := 0.0
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()


## Session: the local fighter was hit by `attacker` (may be null for falls).
func on_local_hit(attacker: Node3D, damage: float) -> void:
	var cam := _camera()
	if cam == null:
		return
	var ang := _screen_angle(cam, attacker.global_position) if attacker else PI
	_hits.append({"angle": ang, "t": HIT_TIME, "strength": clampf(damage / 60.0, 0.35, 1.0)})
	_vignette = clampf(_vignette + damage / 90.0, 0.0, 0.7)


func _camera() -> Camera3D:
	if session == null or session.get("camera") == null:
		return null
	return (session.get("camera") as ActionCamera).camera


## 0 = straight ahead (top of the ring), clockwise positive.
func _screen_angle(cam: Camera3D, world_pos: Vector3) -> float:
	var local := cam.global_basis.inverse() * (world_pos - cam.global_position)
	return atan2(local.x, -local.z)


func _process(dt: float) -> void:
	for h in _hits:
		h["t"] = float(h["t"]) - dt
	_hits = _hits.filter(func(h: Dictionary) -> bool: return float(h["t"]) > 0.0)
	_vignette = maxf(_vignette - dt * 1.2, 0.0)
	queue_redraw()


func _draw() -> void:
	var me: Fighter = session.get("local_fighter") if session else null
	var cam := _camera()
	if me == null or cam == null:
		return
	var vs := get_viewport_rect().size  # this Control lives in a CanvasLayer: use the screen, not its own rect
	var c := vs * 0.5
	var scale_k := maxf(vs.y / 1080.0, 0.5)
	# Enemy arrows.
	var enemies: Array = []
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f and f != me and not f.ko and not f.has_status("invisible") and not me.is_ally(f):
			enemies.append([f.global_position.distance_to(me.global_position), f])
	enemies.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	for i in mini(enemies.size(), MAX_ARROWS):
		var d: float = enemies[i][0]
		var f: Fighter = enemies[i][1]
		var ang := _screen_angle(cam, f.global_position + Vector3.UP)
		var dir := Vector2(sin(ang), -cos(ang))
		var alpha := clampf(1.15 - d / 150.0, 0.35, 1.0)
		var col := Color(f.def.aura_color, alpha)
		var big := not f.is_npc
		var r := (RING + (0.0 if big else 14.0)) * scale_k
		var tip := c + dir * (r + (46.0 if big else 34.0) * scale_k)
		var base := c + dir * r
		var side := Vector2(-dir.y, dir.x) * (22.0 if big else 16.0) * scale_k
		var tri := PackedVector2Array([tip, base + side, base - side])
		if big:
			draw_polyline(PackedVector2Array([tip, base + side, base - side, tip]), Color(1, 1, 1, alpha), 3.5 * scale_k, true)
		draw_colored_polygon(tri, col)
		if i < 3:  # distance on the closest ones
			var txt := "%dm" % int(d)
			var p := c + dir * (r + 70.0 * scale_k) - Vector2(18, -8) * scale_k
			draw_string_outline(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * scale_k), 4, Color(0, 0, 0, alpha))
			draw_string(_font, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * scale_k), Color(1, 1, 1, alpha))
	# Nameplates + HP bars over heads (MMO style), for fighters on screen within 70 m.
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f == null or f == me or f.ko or f.has_status("invisible"):
			continue
		var head := f.global_position + Vector3.UP * (6.5 if f.vehicle == "bronto" else (4.2 if f.vehicle != "" else 2.7 * Fighter.SIZE))
		var dist := head.distance_to(cam.global_position)
		if dist > 70.0 or cam.is_position_behind(head):
			continue
		var sp := cam.unproject_position(head)
		var k := clampf(1.3 - dist / 70.0, 0.55, 1.0) * scale_k
		var w := 110.0 * k
		var h := 10.0 * k
		var frac := clampf(f.hp / maxf(f.def.max_hp, 1.0), 0.0, 1.0)
		var bar := Rect2(sp - Vector2(w * 0.5, 0), Vector2(w, h))
		draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(w * frac, h)), Color(1.0 - frac, 0.25 + 0.65 * frac, 0.2).lerp(f.def.aura_color, 0.25))
		var label := f.def.display_name + (" (NPC)" if f.is_npc else "") + (" (ally)" if me.is_ally(f) else "")
		var fs := int(18 * k)
		var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(_font, sp + Vector2(-tw * 0.5, -6 * k), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.85))
		var name_col := f.def.aura_color.lightened(0.35)
		if f.team >= 0:
			name_col = Color(1.0, 0.35, 0.3) if f.team == 0 else Color(0.4, 0.6, 1.0)
		draw_string(_font, sp + Vector2(-tw * 0.5, -6 * k), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, name_col)
	# Crosshair (the aim point is what's under the screen centre): red over an enemy.
	var on_enemy := false
	for e: Array in enemies:
		var ef: Fighter = e[1]
		if float(e[0]) < 90.0:
			var ep := ef.global_position + Vector3.UP * 1.2
			if not cam.is_position_behind(ep) and cam.unproject_position(ep).distance_to(c) < 38.0 * scale_k:
				on_enemy = true
				break
	var cc := Color(1.0, 0.25, 0.2, 0.95) if on_enemy else Color(1, 1, 1, 0.85)
	var gap := 7.0 * scale_k
	var ln := 11.0 * scale_k
	for d2: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d2 * gap, c + d2 * (gap + ln), Color(0, 0, 0, 0.6), 4.0 * scale_k)
		draw_line(c + d2 * gap, c + d2 * (gap + ln), cc, 2.0 * scale_k)
	draw_circle(c, 2.2 * scale_k, cc)
	if on_enemy:
		draw_arc(c, 16.0 * scale_k, 0.0, TAU, 32, cc, 2.0 * scale_k)
	# Hit direction wedges.
	for h in _hits:
		var k := float(h["t"]) / HIT_TIME
		var a0 := float(h["angle"]) - 0.32
		var pts := PackedVector2Array()
		for s in 9:
			var a := a0 + 0.64 * s / 8.0
			pts.append(c + Vector2(sin(a), -cos(a)) * HIT_RING * scale_k)
		for s in range(8, -1, -1):
			var a := a0 + 0.64 * s / 8.0
			pts.append(c + Vector2(sin(a), -cos(a)) * (HIT_RING + 30.0) * scale_k)
		draw_colored_polygon(pts, Color(1.0, 0.1, 0.05, 0.85 * k * float(h["strength"])))
	# Red vignette pulse.
	if _vignette > 0.01:
		var w := 90.0 * scale_k
		var col := Color(0.8, 0.0, 0.0, _vignette * 0.6)
		var clear := Color(0.8, 0.0, 0.0, 0.0)
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0), Vector2(vs.x, w), Vector2(0, w)]), PackedColorArray([col, col, clear, clear]))
		draw_polygon(PackedVector2Array([Vector2(0, vs.y - w), Vector2(vs.x, vs.y - w), vs, Vector2(0, vs.y)]), PackedColorArray([clear, clear, col, col]))
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, vs.y), Vector2(0, vs.y)]), PackedColorArray([col, clear, clear, col]))
		draw_polygon(PackedVector2Array([Vector2(vs.x - w, 0), Vector2(vs.x, 0), vs, Vector2(vs.x - w, vs.y)]), PackedColorArray([clear, col, col, clear]))
