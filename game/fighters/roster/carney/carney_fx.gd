extends AbilityEffect
## Mark Carney's three abilities (docs/ROSTER.md): Elbows Up, Rate Cut, Counter-Tariffs.

const MAPLE := Color(0.95, 0.1, 0.12)
const WHITE := Color(1, 1, 1)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = {"carney_elbows": 0.8, "carney_rate": 3.5, "carney_counter": 6.0}.get(String(p_ability.id), 3.0)
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"carney_elbows":
			_elbows_up()
		"carney_rate":
			_rate_cut()
		"carney_counter":
			_counter_tariffs()


func _elbows_up() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	caster.force_move(fwd * 16.0, 0.15)
	var sphere := SphereShape3D.new()
	sphere.radius = 1.2
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.1, -1.2)), 0.18)
	await get_tree().create_timer(0.1).timeout
	if not is_inside_tree() or not is_instance_valid(caster):
		return
	var p := caster.global_position + Vector3.UP * 1.2 - caster.global_basis.z * 1.1
	Fx.burst(w, p, MAPLE, 24, 8.0, 0.35, 0.45, -5.0, 60.0, fwd)
	Fx.burst(w, p, WHITE, 10, 6.0, 0.2, 0.3, -2.0)
	Fx.text_pop(w, p + Vector3.UP * 0.8, "ELBOWS UP!", MAPLE, 80, 0.7)
	Fx.sound(w, &"swing_heavy", p, -4.0)


func _rate_cut() -> void:
	var w := get_parent()
	var from := caster.global_position + Vector3.UP * 1.3 - caster.global_basis.z * 0.6
	var dir := (aim_point - from).normalized()
	var p := Projectile.spawn(w, from, dir * 26.0, caster, ability, 0.6)
	Fx.sound(w, &"rate_cut", from)
	p.lifetime = 2.5
	p.extra = {"status": {"slow": 4.0}}
	# Spinning sign: white disc with the red "-0.25%".
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 0.05
	disc.mesh = cyl
	disc.rotation.x = PI * 0.5
	disc.material_override = Fx.glow_material(WHITE, 1.4)
	p.add_child(disc)
	var label := Label3D.new()
	label.text = "-0.25%"
	label.font_size = 64
	label.outline_size = 10
	label.modulate = MAPLE
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	p.add_child(label)
	Fx.trail(p, MAPLE, 25, 0.25, 0.35)
	p.spin = Vector3(0, 0, 18.0)
	p.on_impact = func(pos: Vector3, hit: Fighter) -> void:
		Fx.burst(w, pos, MAPLE, 30, 7.0, 0.35, 0.45, -3.0)
		Fx.ring(w, pos, WHITE, 2.0, 0.3)
		Fx.sound(w, &"pop", pos, -4.0)
		if hit:
			Fx.text_pop(w, pos + Vector3.UP, "RATES CUT!", MAPLE, 90, 0.9)


func _counter_tariffs() -> void:
	var w := get_parent()
	var c := caster
	c.add_status("reflect", 5.0)
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.5, "COUNTER-TARIFFS!", MAPLE, 120, 1.4)
	Fx.sound(w, &"shield_up", c.global_position, 2.0)
	Fx.flash(w, c.global_position + Vector3.UP * 1.5, MAPLE, 10.0, 25.0, 0.6)
	Fx.ring(w, c.global_position + Vector3.UP * 0.1, MAPLE, 6.0, 0.45)
	Fx.shake(w, c.global_position, 0.4, 40.0)
	Hitbox.area(w, c.global_position + Vector3.UP, 5.0, c, ability)
	# Shield bubble + orbiting maple leaves that follow Carney.
	var shield := Fx.orb(c, c.global_position + Vector3.UP * 1.0, Color(1.0, 0.2, 0.2, 0.25), 1.6, 1.3)
	var leaves: Array[MeshInstance3D] = []
	for i in 6:
		var leaf := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.35, 0.4, 0.04)
		leaf.mesh = prism
		leaf.material_override = Fx.glow_material(MAPLE, 2.5)
		c.add_child(leaf)
		leaves.append(leaf)
	var t := 0.0
	while t < 5.0 and is_inside_tree() and is_instance_valid(c):
		var dt := get_process_delta_time()
		t += dt
		for i in leaves.size():
			var a := t * 3.0 + i * TAU / leaves.size()
			leaves[i].position = Vector3(cos(a) * 1.7, 1.0 + 0.4 * sin(a * 2.0), sin(a) * 1.7)
			leaves[i].rotation = Vector3(0, -a, 0)
		await get_tree().process_frame
	for n in leaves:
		if is_instance_valid(n):
			n.queue_free()
	if is_instance_valid(shield):
		Fx.burst(w, shield.global_position, MAPLE, 40, 8.0, 0.35, 0.5, -2.0)
		shield.queue_free()
