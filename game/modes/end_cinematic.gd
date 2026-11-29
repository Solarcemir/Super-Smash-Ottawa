class_name EndCinematic
extends Node
## ~15 s ending played on every peer before the results screen (each peer sees its own outcome), staged
## INSIDE Parliament: a Christmas-dressed House of Commons (green carpet, benches, the Speaker's chair,
## stained glass, chandeliers, tree, garlands) built high above the Hill so only the interior is seen.
## WIN  - your fighters dance under fireworks, the Prime Minister thanks you... with a 25% tariff on presents;
##        plot twist: Santa was Tung Tung Tung Sahur all along; then someone types "Merry Xmas!" (nuke).
## LOSE - your fighters lie in the snow, the presents fly away, a pterodactyl carries off the SOLD tree;
##        plot twist: Jensen Huang bought Christmas (subscription); Christmas moves to February 30th.
## Letterbox bars, typewriter subtitles, a slow dolly camera. Esc / Enter skips after 1.5 s.

signal finished

const STEP := 3.0

var session: Node
var win := true
var cast: Array[String] = []
var title := ""                   ## "TEAM RED" / the winner's name
var _world: Node3D
var _cam: Camera3D
var _sub: Label
var _fade: ColorRect
var _center := Vector3.ZERO
var _actors: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _t := 0.0
var _done := false
var _cam_from := Vector3.ZERO
var _cam_to := Vector3.ZERO
var _floor_y := 0.0
var _speaker := Vector3.ZERO   ## the Speaker's chair (plot twists appear there)


func play(p_session: Node, p_win: bool, p_cast: Array[String], p_title: String) -> void:
	session = p_session
	win = p_win
	cast = p_cast
	title = p_title
	_world = session.get("world_root")
	_hide_game_ui()
	_build_ui()
	_stage()
	await _timeline()
	if not _done:
		_finish()


func _process(dt: float) -> void:
	_t += dt
	if _cam:
		var k := clampf(_t / 15.0, 0.0, 1.0)
		_cam.global_position = _cam_from.lerp(_cam_to, k * k * (3.0 - 2.0 * k))
		_cam.look_at(_center + Vector3.UP * 1.6)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and _t > 1.5 and (k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER or k.keycode == KEY_SPACE):
		get_viewport().set_input_as_handled()
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


# ---------------------------------------------------------------- setup

func _hide_game_ui() -> void:
	for key in ["hud", "chat", "pause_menu"]:
		var n: Variant = session.get(key)
		if n is CanvasItem:
			(n as CanvasItem).visible = false
		elif n is CanvasLayer:
			(n as CanvasLayer).visible = false
	var co: Variant = session.get("combat_overlay")
	if co is Control:
		((co as Control).get_parent() as CanvasLayer).visible = false
	var sl: Variant = session.get("_skills_label")
	if sl is Control:
		((sl as Control).get_parent() as CanvasLayer).visible = false


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.anchor_right = 1.0
		if top:
			bar.offset_bottom = 120
		else:
			bar.anchor_top = 1.0
			bar.anchor_bottom = 1.0
			bar.offset_top = -150
		layer.add_child(bar)
	_sub = Label.new()
	_sub.anchor_left = 0.08
	_sub.anchor_right = 0.92
	_sub.anchor_top = 1.0
	_sub.anchor_bottom = 1.0
	_sub.offset_top = -138
	_sub.offset_bottom = -20
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sub.add_theme_font_size_override("font_size", 34)
	_sub.add_theme_color_override("font_color", Color(1, 0.97, 0.85))
	_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_sub.add_theme_constant_override("outline_size", 10)
	layer.add_child(_sub)
	var hint := Label.new()
	hint.text = "Esc / Enter: skip"
	hint.anchor_left = 1.0
	hint.anchor_right = 1.0
	hint.offset_left = -220
	hint.offset_top = 40
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	layer.add_child(hint)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.8)


func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, _floor_y, p.z)  # the chamber floor


func _actor(id: String, pos: Vector3, anim: StringName, face_yaw := 0.0) -> Node3D:
	var def := CharacterDef.load_by_id(StringName(id))
	if def.model_scene == null:
		return null
	var m := def.model_scene.instantiate() as Node3D
	_world.add_child(m)
	m.global_position = _ground(pos)
	m.rotation.y = face_yaw  # charkit models face +Z: yaw 0 looks at the camera
	m.scale = Vector3.ONE * def.model_scale * Fighter.SIZE
	Toon.apply(m)
	var ap := AnimationPlayer.new()
	m.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library(&"", FighterAnimator.library())
	_play(ap, anim)
	_actors.append(m)
	_anims.append(ap)
	return m


func _play(ap: AnimationPlayer, anim: StringName) -> void:
	ap.play(anim if ap.has_animation(anim) else &"Idle")


func _stage() -> void:
	var spawns: Array = session.get("_spawns")
	var base: Transform3D = spawns[0] if not spawns.is_empty() else Transform3D.IDENTITY
	var origin := Vector3(base.origin.x, base.origin.y + 1400.0, base.origin.z)  # high above the Hill: only the room shows
	_floor_y = origin.y
	_build_chamber(origin)
	_center = origin + Vector3(0, 0, -3.5)
	_speaker = origin + Vector3(0, 0, -10.2)
	var n := cast.size()
	for i in n:
		_actor(cast[i], _center + Vector3(2.0 + i * 1.9, 0, 0.6 * i), &"Dance" if win else &"Death01", -0.35)  # to the side: Santa stays in view
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_world.add_child(_cam)
	_cam_from = origin + Vector3(-0.5, 3.0, 7.5)
	_cam_to = origin + Vector3(1.2, 2.0, 1.5)
	_cam.global_position = _cam_from
	_cam.current = true
	Sfx.play(&"ho_ho_ho" if win else &"ui_error")


func _say(text: String) -> void:
	_sub.text = text
	_sub.visible_ratio = 0.0
	create_tween().tween_property(_sub, "visible_ratio", 1.0, minf(1.4, 0.03 * text.length()))


func _wait(s: float) -> bool:
	await get_tree().create_timer(s).timeout
	return not _done and is_inside_tree()


# ---------------------------------------------------------------- the two endings

func _timeline() -> void:
	if win:
		await _win()
	else:
		await _lose()


func _win() -> void:
	_say("THE HOUSE OF COMMONS, DECEMBER 24TH.  %s FOUGHT THEIR WAY INTO PARLIAMENT!" % title)
	_confetti(4)
	if not await _wait(STEP):
		return
	_say("The REAL Santa Claus is waiting for them inside...")
	var santa := _actor("santa", _speaker + Vector3(0, 0, 5.6), &"Idle_Talking")
	if santa:
		Fx.text_pop(_world, santa.global_position + Vector3.UP * 3.6, "HO HO HO!", Color(1, 0.3, 0.25), 130, 2.0)
	Sfx.play(&"ho_ho_ho")
	if not await _wait(STEP):
		return
	_say("SANTA: \"Congratulations! You saved Christmas!\"")
	_confetti(8)
	for ap in _anims:
		_play(ap, &"Dance")
	if santa:
		_play(_anims[_actors.find(santa)], &"Idle_Talking")
	if not await _wait(STEP):
		return
	_say("...wait. Something is off about Santa.")
	if santa:  # push the camera in on Santa
		_cam_to = santa.global_position + Vector3(0.8, 2.0, 4.2)
		_center = santa.global_position + Vector3(0, -0.2, 0)
		_t = 9.0
	if not await _wait(1.4):
		return
	# PLOT TWIST: he pulls his head off... it's the Grinch.
	var pos := santa.global_position if santa else _speaker + Vector3(0, 0, 5.6)
	var head := _santa_head()
	_world.add_child(head)
	head.global_position = pos + Vector3.UP * 2.35 * Fighter.SIZE * 0.82
	if santa:
		santa.visible = false
	var grinch := _actor("grinch", pos, &"Dance")
	Fx.burst(_world, pos + Vector3.UP * 2.0, Color(0.85, 0.85, 0.85), 90, 6.0, 0.6, 1.0, 1.0)
	var toss := head.create_tween().set_parallel()
	toss.tween_property(head, "global_position", head.global_position + Vector3(2.8, 3.0, 1.5), 0.9).set_ease(Tween.EASE_OUT)
	toss.tween_property(head, "rotation", Vector3(2.5, 4.0, 1.2), 0.9)
	toss.chain().tween_property(head, "global_position:y", _floor_y + 0.4, 0.5).set_ease(Tween.EASE_IN)
	_say("PLOT TWIST: SANTA PULLS OFF HIS HEAD... IT WAS THE GRINCH ALL ALONG!")
	Sfx.play(&"trumpet_sting")
	if grinch:
		Fx.text_pop(_world, pos + Vector3.UP * 4.0, "MWAHAHAHA!", Color(0.45, 0.85, 0.15), 160, 2.5)
	for ap in _anims:
		if grinch == null or ap != _anims[_actors.find(grinch)]:
			_play(ap, &"Hit_Chest")
	if not await _wait(STEP - 1.4 + 0.6):
		return
	_say("THE GRINCH: \"Thanks for the presents, losers!\"")
	for k in 6:  # every present flies into the Grinch's arms
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * randf_range(0.5, 0.9)
		box.mesh = bm
		box.material_override = Fx.solid_material([Color(0.85, 0.08, 0.12), Color(0.12, 0.55, 0.25), Color(0.15, 0.3, 0.85), Color(1, 0.75, 0.15)][k % 4], 0.2)
		_world.add_child(box)
		box.global_position = _ground(pos + Vector3(randf_range(-6, 6), 0.4, randf_range(3, 9)))
		box.create_tween().tween_property(box, "global_position", pos + Vector3(0, 1.6 + k * 0.5, 0.4), 0.8).set_delay(k * 0.1)
	Sfx.play(&"steal")
	if not await _wait(1.3):
		return
	if grinch:  # ...and super-jumps out through the roof
		var jump := grinch.create_tween()
		jump.tween_property(grinch, "global_position:y", _floor_y + 16.0, 0.7).set_ease(Tween.EASE_IN)
		Fx.burst(_world, pos, Color(0.45, 0.85, 0.15), 60, 10.0, 0.4, 0.6, -6.0)
		Sfx.play(&"super_jump")
	await _wait(1.0)
	if not _done:
		create_tween().tween_property(_fade, "color:a", 1.0, 0.6)
		await _wait(0.6)


## The rubber Santa head the Grinch was wearing: face, beard, moustache, hat.
func _santa_head() -> Node3D:
	var h := Node3D.new()
	var s := Fighter.SIZE * 0.9
	var parts := [[Vector3(0, 0, 0), Vector3(0.24, 0.27, 0.24), Color(0.98, 0.8, 0.68)],
		[Vector3(0, -0.2, -0.12), Vector3(0.22, 0.2, 0.16), Color(0.97, 0.97, 0.97)],
		[Vector3(0, 0.27, 0), Vector3(0.25, 0.08, 0.25), Color(0.97, 0.97, 0.97)],
		[Vector3(0.09, 0.05, -0.21), Vector3(0.035, 0.035, 0.02), Color(0.15, 0.35, 0.8)],
		[Vector3(-0.09, 0.05, -0.21), Vector3(0.035, 0.035, 0.02), Color(0.15, 0.35, 0.8)]]
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		mi.mesh = sm
		mi.scale = (part[1] as Vector3) * s * 2.0
		mi.position = (part[0] as Vector3) * s
		mi.material_override = Fx.solid_material(part[2], 0.0)
		h.add_child(mi)
	var hat := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.24 * s
	cone.height = 0.45 * s
	hat.mesh = cone
	hat.position = Vector3(0, 0.5 * s, 0.05)
	hat.rotation.x = 0.4
	hat.material_override = Fx.solid_material(Color(0.85, 0.06, 0.1), 0.0)
	h.add_child(hat)
	return h


func _lose() -> void:
	_say("THE HOUSE OF COMMONS, DECEMBER 24TH.  CHRISTMAS WAS NOT SAVED.")
	Fx.burst(_world, _center + Vector3.UP * 10, Color(0.95, 0.97, 1), 160, 3.0, 0.25, 3.0, -2.0)
	if not await _wait(STEP):
		return
	_say("%s voted to cancel Christmas. Motion carried." % title)
	for i in 8:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * randf_range(0.6, 1.2)
		box.mesh = bm
		box.material_override = Fx.solid_material([Color(0.85, 0.08, 0.12), Color(0.12, 0.55, 0.25), Color(0.15, 0.3, 0.85), Color(1, 0.75, 0.15)][i % 4], 0.2)
		_world.add_child(box)
		box.global_position = _center + Vector3(randf_range(-5, 5), 0.5, randf_range(-2, 2))
		var tw := box.create_tween()
		tw.tween_property(box, "global_position", box.global_position + Vector3(randf_range(-6, 6), 11, randf_range(-10, 4)), 2.5).set_ease(Tween.EASE_IN)
	Sfx.play(&"steal")
	if not await _wait(STEP):
		return
	_say("The giant Christmas tree was sold to pay for the tariffs.")
	var ptero := DinoKit.make("ptero")
	_world.add_child(ptero)
	ptero.global_position = _center + Vector3(-14, 7, -2)
	ptero.rotation.y = -PI * 0.5
	var tree := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.4
	cone.height = 3.5
	tree.mesh = cone
	tree.material_override = Fx.solid_material(Color(0.1, 0.42, 0.2), 0.1)
	tree.position = Vector3(0, -3.0, 0)
	ptero.add_child(tree)
	var sold := Label3D.new()
	sold.text = "SOLD"
	sold.font_size = 120
	sold.outline_size = 20
	sold.modulate = Color(1, 0.2, 0.2)
	sold.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sold.position = Vector3(0, -1.2, 0)
	ptero.add_child(sold)
	ptero.create_tween().tween_property(ptero, "global_position", _center + Vector3(14, 8, -2), STEP + 0.5)
	if not await _wait(STEP):
		return
	_say("PLOT TWIST: Jensen Huang bought Parliament. Christmas is a subscription now: $19.99/month.")
	var j := _actor("jensen", _speaker + Vector3(0, 0.9, 0.4), &"Idle_Talking")
	if j:
		Fx.flash(_world, j.global_position + Vector3.UP * 2, Color(0.46, 0.9, 0.1), 14.0, 22.0, 0.6)
		Fx.text_pop(_world, j.global_position + Vector3.UP * 5, "CHRISTMAS+ RTX ON", Color(0.46, 0.9, 0.1), 130, 2.5)
	Sfx.play(&"rtx_on")
	if not await _wait(STEP):
		return
	_say("Christmas has been rescheduled to February 30th.")
	Sfx.play(&"ui_back")
	await _wait(STEP - 0.6)
	if not _done:
		create_tween().tween_property(_fade, "color:a", 1.0, 0.6)
		await _wait(0.6)


func _confetti(n: int) -> void:
	for i in n:
		var p := _center + Vector3(randf_range(-5, 5), 10.0, randf_range(-6, 4))
		var col: Color = [Color(1, 0.2, 0.25), Color(1, 0.82, 0.3), Color(0.3, 0.9, 1), Color(0.6, 1, 0.3), Color(1, 0.4, 0.9)][i % 5]
		Fx.burst(_world, p, col, 50, 6.0, 0.2, 2.2, -3.0)
	Sfx.play(&"confetti_pop")
	Sfx.play(&"crowd_cheer")


func _fireworks(n: int) -> void:
	for i in n:
		var p := _center + Vector3(randf_range(-14, 14), randf_range(10, 20), randf_range(-14, -4))
		var col: Color = [Color(1, 0.2, 0.25), Color(1, 0.82, 0.3), Color(0.3, 0.9, 1), Color(0.6, 1, 0.3), Color(1, 0.4, 0.9)][i % 5]
		Fx.burst(_world, p, col, 60, 14.0, 0.25, 1.2, -4.0)
		Fx.flash(_world, p, col, 4.0, 20.0, 0.4)
	Sfx.play(&"firework_burst")


func _price_tag(p: Vector3) -> void:
	var tag := Label3D.new()
	tag.text = "TARIFF\n25%"
	tag.font_size = 80
	tag.outline_size = 14
	tag.modulate = Color(1, 0.25, 0.2)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_world.add_child(tag)
	tag.global_position = p
	var tw := tag.create_tween()
	tw.tween_property(tag, "global_position:y", _center.y + 1.5, 1.2).set_ease(Tween.EASE_IN)


# ---------------------------------------------------------------- the House of Commons, Christmas edition

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


static func _m(col: Color, rough := 0.6, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m


## Floor at origin.y, 16 m wide (x), 24 m long (z: Speaker's end at -12, the door at +12), 13 m high.
func _build_chamber(origin: Vector3) -> void:
	var room := Node3D.new()
	room.name = "CommonsChamber"
	_world.add_child(room)
	room.global_position = origin
	var oak := _m(Color(0.28, 0.16, 0.08), 0.45)
	var carpet := _m(Color(0.1, 0.34, 0.18), 0.9)
	var leather := _m(Color(0.08, 0.36, 0.2), 0.5)
	var stone := _m(Color(0.74, 0.7, 0.62), 0.8)
	var gold := _m(Color(1.0, 0.78, 0.3), 0.25, 1.0)
	_box(room, Vector3(0, -0.1, 0), Vector3(16.5, 0.2, 24.5), carpet)
	_box(room, Vector3(0, 13.1, 0), Vector3(16.5, 0.2, 24.5), oak)
	for side: float in [-1.0, 1.0]:
		_box(room, Vector3(side * 8.2, 6.5, 0), Vector3(0.4, 13.0, 24.5), oak)
		for i in 4:  # tiered green benches
			var x: float = side * (3.6 + i * 1.05)
			_box(room, Vector3(x, 0.25 + i * 0.4, 0.5), Vector3(1.0, 0.5 + i * 0.8, 17.0), oak)
			_box(room, Vector3(x, 0.65 + i * 0.8, 0.5), Vector3(0.9, 0.16, 17.0), leather)
			_box(room, Vector3(x + side * 0.42, 1.1 + i * 0.8, 0.5), Vector3(0.12, 0.7, 17.0), leather)
		for k in 6:  # stone pillars and stained glass
			var z := -10.0 + k * 4.0
			var pil := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.32
			c.bottom_radius = 0.38
			c.height = 13.0
			pil.mesh = c
			pil.material_override = stone
			pil.position = Vector3(side * 7.7, 6.5, z)
			room.add_child(pil)
			var glass_col: Color = [Color(0.2, 0.35, 0.95), Color(0.9, 0.15, 0.15), Color(1.0, 0.75, 0.2)][k % 3]
			_box(room, Vector3(side * 7.95, 9.2, z + 2.0), Vector3(0.08, 3.4, 1.8), _m(glass_col, 0.3, 0.0, 2.2))
		_lights_line(room, Vector3(side * 7.8, 12.4, -11.5), Vector3(side * 7.8, 12.4, 11.5), 28)  # garland
		var wreath := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.45
		tor.outer_radius = 0.75
		wreath.mesh = tor
		wreath.material_override = _m(Color(0.1, 0.4, 0.18), 0.8)
		wreath.position = Vector3(side * 7.9, 6.0, 0.0)
		wreath.rotation = Vector3(0, 0, PI * 0.5)
		room.add_child(wreath)
	_box(room, Vector3(0, 6.5, -12.2), Vector3(16.5, 13.0, 0.4), oak)
	_box(room, Vector3(0, 6.5, 12.2), Vector3(16.5, 13.0, 0.4), oak)
	# The Speaker's chair with its canopy, the table with the gold mace.
	_box(room, Vector3(0, 0.6, -10.4), Vector3(2.2, 1.2, 1.6), oak)
	_box(room, Vector3(0, 2.6, -11.1), Vector3(2.2, 4.0, 0.3), oak)
	_box(room, Vector3(0, 4.9, -10.6), Vector3(2.8, 0.4, 1.4), oak)
	_box(room, Vector3(0, 5.3, -10.6), Vector3(0.5, 0.5, 0.5), gold)
	_box(room, Vector3(0, 0.5, -6.8), Vector3(2.4, 1.0, 3.4), oak)
	_box(room, Vector3(0, 1.08, -6.8), Vector3(0.12, 0.12, 2.6), gold)
	# Canadian flag behind the Speaker and the season's greeting.
	_box(room, Vector3(-1.5, 8.0, -11.95), Vector3(1.5, 2.4, 0.05), _m(Color(0.85, 0.08, 0.1), 0.7))
	_box(room, Vector3(0.0, 8.0, -11.95), Vector3(1.5, 2.4, 0.05), _m(Color(0.97, 0.97, 0.97), 0.7))
	_box(room, Vector3(1.5, 8.0, -11.95), Vector3(1.5, 2.4, 0.05), _m(Color(0.85, 0.08, 0.1), 0.7))
	_box(room, Vector3(0.0, 8.0, -11.9), Vector3(0.7, 0.7, 0.05), _m(Color(0.85, 0.08, 0.1), 0.7))
	var banner := Label3D.new()
	banner.text = "MERRY CHRISTMAS, OTTAWA"
	banner.font_size = 160
	banner.outline_size = 24
	banner.modulate = Color(1.0, 0.85, 0.35)
	banner.pixel_size = 0.008
	banner.position = Vector3(0, 10.6, -11.8)
	room.add_child(banner)
	# A Christmas tree by the Speaker.
	var tree := Node3D.new()
	tree.position = Vector3(-5.0, 0, -9.0)
	room.add_child(tree)
	for k in 4:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.1
		cm.bottom_radius = 2.0 - k * 0.42
		cm.height = 2.0
		cone.mesh = cm
		cone.material_override = _m(Color(0.08, 0.38, 0.18), 0.8)
		cone.position = Vector3(0, 1.0 + k * 1.4, 0)
		tree.add_child(cone)
	_box(tree, Vector3(0, 6.9, 0), Vector3(0.5, 0.5, 0.5), _m(Color(1, 0.85, 0.2), 0.2, 0.0, 4.0))
	_lights_line(tree, Vector3(-1.8, 1.0, 0.6), Vector3(1.4, 5.2, 0.6), 14)
	# Warm chandeliers.
	for k in 3:
		var p := Vector3(0, 10.5, -8.0 + k * 7.0)
		var ring := MeshInstance3D.new()
		var rt := TorusMesh.new()
		rt.inner_radius = 0.9
		rt.outer_radius = 1.05
		ring.mesh = rt
		ring.material_override = gold
		ring.position = p
		room.add_child(ring)
		for b in 8:
			var a := TAU * b / 8.0
			_box(room, p + Vector3(cos(a), 0.15, sin(a)) * 1.0, Vector3(0.1, 0.25, 0.1), _m(Color(1, 0.85, 0.55), 0.3, 0.0, 6.0))
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.55)
		l.light_energy = 7.0
		l.omni_range = 18.0
		l.shadow_enabled = true
		l.position = p + Vector3.DOWN * 0.5
		room.add_child(l)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.9, 0.8)
	fill.light_energy = 4.0
	fill.omni_range = 16.0
	fill.position = Vector3(0, 3.0, 6.0)
	room.add_child(fill)
	for zf: float in [-8.0, -2.0]:  # warm fill on the Speaker's end and the aisle
		var f2 := OmniLight3D.new()
		f2.light_color = Color(1.0, 0.85, 0.65)
		f2.light_energy = 3.5
		f2.omni_range = 12.0
		f2.position = Vector3(0, 3.5, zf)
		room.add_child(f2)


func _lights_line(parent: Node3D, a: Vector3, b: Vector3, n: int) -> void:
	var cols := [Color(1, 0.2, 0.2), Color(0.2, 1, 0.3), Color(0.3, 0.5, 1), Color(1, 0.85, 0.2), Color(1, 0.4, 0.9)]
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		bulb.mesh = sm
		bulb.material_override = _m(cols[i % cols.size()], 0.3, 0.0, 4.0)
		bulb.position = a.lerp(b, t) + Vector3.DOWN * 0.3 * sin(t * PI * 6.0)
		parent.add_child(bulb)
