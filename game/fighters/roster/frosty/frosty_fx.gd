extends AbilityEffect
## Frosty's three abilities (docs/ROSTER.md): Snowball Volley, Carrot Missile, Hard Freeze.

const ICE := Color(0.55, 0.85, 1.0)
const SNOW := Color(0.95, 0.98, 1.0)
const CARROT := Color(1.0, 0.45, 0.08)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 4.0
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"frosty_snowball":
			_snowballs()
		"frosty_carrot":
			_carrot()
		"frosty_freeze":
			_hard_freeze()


func _hand() -> Vector3:
	return caster.global_position + Vector3.UP * 1.4 - caster.global_basis.z * 0.5


func _snowballs() -> void:
	var w := get_parent()
	for i in 3:
		if not is_instance_valid(caster):
			return
		var from := _hand() + caster.global_basis.x * (0.25 * (i - 1))
		var dir := (aim_point - from).normalized()
		var p := Projectile.spawn(w, from, dir * 34.0 + Vector3.UP * 2.0, caster, ability, 0.35)
		Fx.sound(w, &"snowball_throw", from, -3.0)
		p.gravity = 5.0
		p.lifetime = 2.0
		Fx.orb(p, p.global_position, SNOW, 0.18, 1.6)
		Fx.trail(p, ICE, 16, 0.18, 0.25)
		p.on_impact = func(pos: Vector3, hit: Fighter) -> void:
			Fx.burst(w, pos, SNOW, 26, 6.0, 0.35, 0.5, -9.0)
			Fx.sound(w, &"snowball_splat", pos, -3.0)
			Fx.ring(w, pos, ICE, 1.6 if hit else 1.0, 0.25)
		await get_tree().create_timer(0.09).timeout


func _carrot() -> void:
	var w := get_parent()
	var from := caster.global_position + Vector3.UP * 1.6 - caster.global_basis.z * 0.4
	var dir := (aim_point - from).normalized()
	var p := Projectile.spawn(w, from, dir * 24.0, caster, ability, 0.5)
	Fx.sound(w, &"sneeze", from)
	Sfx.play_attached(&"rocket_loop", p, -6.0)  # freed with the carrot
	p.lifetime = 4.5
	p.homing_target = _target_near(aim_point, 25.0)
	p.homing_turn = 3.2
	var carrot := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.14
	cone.height = 0.6
	carrot.mesh = cone
	carrot.rotation.x = -PI * 0.5
	carrot.material_override = Fx.glow_material(CARROT, 1.6)
	p.add_child(carrot)
	Fx.trail(p, CARROT, 40, 0.3, 0.35)
	Fx.trail(p, Color(0.6, 0.6, 0.65), 25, 0.5, 0.8, 40.0)
	Fx.text_pop(w, from + Vector3.UP, "CARROT!", CARROT, 80, 0.8)
	var c := caster
	var ab := ability
	p.on_impact = func(pos: Vector3, _hit: Fighter) -> void:
		Fx.explosion(w, pos, CARROT, 2.6, Color(1, 0.9, 0.5))
		Fx.sound(w, &"explosion_small", pos)
		Hitbox.area(w, pos, 3.0, c, ab)


func _hard_freeze() -> void:
	var w := get_parent()
	var center := caster.global_position
	var r := 14.0
	var dome := Fx.orb(w, center, Color(0.45, 0.8, 1.0, 0.12), 1.0, 0.9)
	dome.scale = Vector3.ONE * 0.1
	var tw := dome.create_tween()
	tw.tween_property(dome, "scale", Vector3.ONE * r, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	Fx.ring(w, center + Vector3.UP * 0.1, ICE, r, 0.5, 0.15)
	Fx.flash(w, center + Vector3.UP * 3.0, ICE, 12.0, r * 3.0, 0.8)
	Fx.text_pop(w, center + Vector3.UP * 4.0, "HARD FREEZE!", ICE, 130, 1.4)
	Fx.sound(w, &"freeze", center, 2.0)
	Fx.shake(w, center, 0.6, 60.0)
	for i in 6:  # swirling blizzard
		var a := i * TAU / 6.0
		Fx.burst(w, center + Vector3(cos(a), 0.5, sin(a)) * r * 0.6, ICE, 22, 10.0, 0.3, 1.4, -1.0, 180.0)
	await get_tree().create_timer(0.35).timeout
	Hitbox.area(w, center, r, caster, ability, {"status": {"freeze": 2.0}})
	await get_tree().create_timer(2.3).timeout
	if not is_inside_tree():
		return
	Fx.burst(w, center + Vector3.UP * 2.0, ICE, 70, 18.0, 0.4, 0.9, -12.0)
	Fx.sound(w, &"ice_shatter", center, 2.0)
	var fade := dome.create_tween()
	fade.tween_property(dome.material_override, "albedo_color:a", 0.0, 0.4)
	fade.tween_callback(dome.queue_free)


func _target_near(p: Vector3, radius: float) -> Fighter:
	var best: Fighter = null
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f and f != caster and not f.ko and f.global_position.distance_to(p) < radius:
			if best == null or f.global_position.distance_to(p) < best.global_position.distance_to(p):
				best = f
	return best
