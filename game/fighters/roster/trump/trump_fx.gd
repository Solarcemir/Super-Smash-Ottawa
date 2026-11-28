extends AbilityEffect
## Donald Trump's three abilities (docs/ROSTER.md): Tremendous Slap, Build the Wall, Tariff Storm.
## Satirical caricature. Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const GOLD := Color(1.0, 0.8, 0.25)
const RED := Color(1.0, 0.2, 0.2)
const WHITE := Color(1.0, 1.0, 1.0)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 4.0 if String(p_ability.id) != "trump_wall" else 7.5
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"trump_slap":
			_slap()
		"trump_wall":
			_wall()
		"trump_tariff":
			_tariff_storm()


## Wide open-hand slap that knocks sideways.
func _slap() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var right := caster.global_basis.x
	var box := BoxShape3D.new()
	box.size = Vector3(2.8, 1.6, 1.6)
	make_hitbox(box, Transform3D(Basis(), Vector3(0, 1.2, -1.3)), 0.14, (-right + fwd * 0.4 + Vector3.UP * 0.3).normalized())
	var c := caster.global_position + Vector3.UP * 1.3 + fwd * 1.2
	Fx.beam(w, c + right * 1.3, c - right * 1.3, GOLD, 0.1, 0.16, 3.0)
	Fx.burst(w, c - right * 0.6, GOLD, 16, 8.0, 0.25, 0.3, 0.0, 50.0, -right)
	Fx.text_pop(w, c + Vector3.UP * 0.8, "TREMENDOUS!", GOLD, 70, 0.6)
	Fx.sound(w, &"slap", c)


## A golden wall rises in front: blocks fighters and projectiles for 6 s and bounces enemies away.
func _wall() -> void:
	var w := get_parent()
	var fwd := aim_dir_flat()
	var base := caster.global_position + fwd * 3.2
	var xf := Transform3D(Basis.looking_at(fwd, Vector3.UP), base)
	var body := StaticBody3D.new()
	body.collision_layer = 1  # world_static: fighters and projectiles collide with it
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(7.0, 3.6, 0.7)
	cs.shape = shape
	body.add_child(cs)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	mesh.mesh = bm
	mesh.material_override = Fx.solid_material(GOLD, 0.25)
	body.add_child(mesh)
	for k in 3:  # brick lines
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(7.05, 0.06, 0.75)
		line.mesh = lm
		line.position.y = -1.2 + 1.2 * k
		line.material_override = Fx.solid_material(Color(0.55, 0.38, 0.08), 0.0)
		body.add_child(line)
	var plate := Label3D.new()
	plate.text = "BUILD THE WALL!"
	plate.font_size = 96
	plate.outline_size = 16
	plate.modulate = RED
	plate.pixel_size = 0.006
	plate.position = Vector3(0, 0.4, -0.37)
	plate.rotation.y = PI
	body.add_child(plate)
	w.add_child(body)
	body.global_transform = xf.translated(Vector3.DOWN * 3.6)
	var rise := body.create_tween()
	rise.tween_property(body, "global_position:y", base.y + 1.8, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Fx.burst(w, base, Color(0.5, 0.45, 0.4), 40, 9.0, 0.45, 0.6, -10.0, 70.0)
	Fx.shake(w, base, 0.4, 30.0)
	Fx.text_pop(w, base + Vector3.UP * 4.5, "...and Ottawa paid for it", WHITE, 60, 1.6)
	Fx.sound(w, &"wall_rise", base)
	# Rising wall bounces whoever stands on its line.
	var hit := BoxShape3D.new()
	hit.size = Vector3(7.5, 3.6, 2.4)
	var hb := make_hitbox(hit, Transform3D.IDENTITY, 0.35, (fwd + Vector3.UP * 0.6).normalized())
	hb.global_transform = Transform3D(xf.basis, base + Vector3.UP * 1.8)
	await get_tree().create_timer(6.0).timeout
	if not is_instance_valid(body):
		return
	var sink := body.create_tween()
	sink.tween_property(body, "global_position:y", base.y - 2.0, 0.4)
	sink.tween_callback(body.queue_free)


## Giant price tags rain on the aim area for 3 s; each hit makes cooldowns 25% longer for 8 s.
func _tariff_storm() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var center := aim_point
	var off := center - c.global_position
	if off.length() > 35.0:
		center = c.global_position + off.normalized() * 35.0
	Fx.text_pop(w, center + Vector3.UP * 6.0, "TARIFF STORM!", GOLD, 150, 1.6)
	Fx.ring(w, center + Vector3.UP * 0.1, RED, 10.0, 0.6, 0.2)
	Fx.sound(w, &"trumpet_sting", c.global_position)
	var t := 0.0
	var k := 0
	while t < 3.0 and is_inside_tree():
		var a := randf() * TAU
		var r := 0.0 if k == 0 else randf() * 9.0  # first tag on the aim point, the rest bunched toward the centre
		var land := center + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(land + Vector3.UP * 30.0, land + Vector3.DOWN * 30.0, 1))
		if hit:
			land = hit.position
		_drop_tag(w, land, c, ab, k % 4 == 0)
		k += 1
		await get_tree().create_timer(0.15).timeout
		t += 0.15


func _drop_tag(w: Node, land: Vector3, c: Fighter, ab: AbilityDef, loud: bool) -> void:
	var tag := Node3D.new()
	var card := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.6, 0.9, 0.08)
	card.mesh = bm
	card.material_override = Fx.solid_material(GOLD, 0.3)
	tag.add_child(card)
	var label := Label3D.new()
	label.text = "TARIFF\n25%"
	label.font_size = 72
	label.outline_size = 12
	label.modulate = RED
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.z = 0.1
	tag.add_child(label)
	w.add_child(tag)
	tag.global_position = land + Vector3.UP * 16.0
	tag.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	var fall := tag.create_tween()
	fall.tween_property(tag, "global_position", land + Vector3.UP * 0.5, 0.55).set_ease(Tween.EASE_IN)
	fall.tween_callback(func() -> void:
		Fx.burst(w, land + Vector3.UP * 0.3, GOLD, 18, 7.0, 0.3, 0.4, -6.0)
		Fx.ring(w, land + Vector3.UP * 0.1, GOLD, 2.6, 0.3, 0.2)
		if loud:
			Fx.sound(w, &"tariff_drop", land)
		Hitbox.area(w, land + Vector3.UP, 2.4, c, ab, {"status": {"tariff": 8.0, "slow": 0.6}}))
	fall.tween_interval(0.5)
	fall.tween_callback(tag.queue_free)
