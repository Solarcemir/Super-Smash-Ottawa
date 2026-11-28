extends AbilityEffect
## John Cena's three abilities (docs/ROSTER.md): Five Knuckle Shuffle, You Can't See Me, Attitude Adjustment.
## Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const GREEN := Color(0.45, 0.95, 0.3)
const ORANGE := Color(1.0, 0.55, 0.1)
const WHITE := Color(1.0, 1.0, 1.0)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 3.0
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"cena_shuffle":
			_shuffle()
		"cena_cantsee":
			_cant_see_me()
		"cena_aa":
			_attitude_adjustment()


## 5-hit punch combo; hitting out of invisibility deals +50%.
func _shuffle() -> void:
	var w := get_parent()
	var n := int(caster.get_meta(&"cena_combo", 0)) % 5
	if Time.get_ticks_msec() - int(caster.get_meta(&"cena_combo_ms", 0)) > 1000:
		n = 0
	caster.set_meta(&"cena_combo", n + 1)
	caster.set_meta(&"cena_combo_ms", Time.get_ticks_msec())
	var fwd := -caster.global_basis.z
	var fist := caster.global_position + Vector3.UP * 1.3 + fwd * 1.0 + caster.global_basis.x * (0.25 if n % 2 == 0 else -0.25)
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0 if n < 4 else 1.4
	var hb := make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.2, -1.1)), 0.12)
	if caster.has_status("invisible"):
		hb.damage_mult = 1.5
		caster.statuses.erase("invisible")
		Fx.text_pop(w, fist + Vector3.UP, "SURPRISE!", ORANGE, 90, 0.8)
	Fx.burst(w, fist, ORANGE if n % 2 == 0 else GREEN, 14, 7.0, 0.22, 0.25, 0.0, 40.0, fwd)
	if n == 4:
		hb.damage_mult *= 1.8
		Fx.ring(w, fist, GREEN, 2.2, 0.25, 0.2, Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5))
		Fx.text_pop(w, fist + Vector3.UP * 0.8, "FIVE KNUCKLE SHUFFLE!", GREEN, 80, 0.9)
		Fx.sound(w, &"hit_heavy", fist)
	else:
		Fx.sound(w, &"whoosh", fist, -7.0)


## Hand wave, then truly invisible to other players for 4 s.
func _cant_see_me() -> void:
	var w := get_parent()
	var c := caster
	var face := c.global_position + Vector3.UP * 1.7 - c.global_basis.z * 0.45
	for k in 3:  # the wave: three quick green streaks across the face
		var off := Vector3.UP * (0.12 * (k - 1))
		Fx.beam(w, face - c.global_basis.x * 0.45 + off, face + c.global_basis.x * 0.45 + off, GREEN, 0.04, 0.35, 3.0)
	Fx.text_pop(w, face + Vector3.UP * 1.2, "YOU CAN'T SEE ME!", GREEN, 110, 1.2)
	Fx.burst(w, c.global_position + Vector3.UP, Color(0.8, 1.0, 0.8, 0.6), 40, 5.0, 0.3, 0.6, 1.0)
	Fx.sound(w, &"trumpet_sting", face)
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(c):
		c.add_status("invisible", 4.0)


## Grab the nearest enemy in front, lift, and slam them through the street.
func _attitude_adjustment() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var fwd := -c.global_basis.z
	var target: Fighter = null
	var best := 6.0
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f and f != c and not f.ko:
			var d := f.global_position.distance_to(c.global_position + fwd * 1.5)
			if d < best:
				best = d
				target = f
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.5, "ATTITUDE ADJUSTMENT!", ORANGE, 120, 1.4)
	Fx.sound(w, &"swing_heavy", c.global_position)
	var spot := target.global_position if target else c.global_position + fwd * 2.0
	# Grab: green flash on the target and Cena hops; the slam lands on wherever the target is 0.45 s later.
	Fx.burst(w, spot + Vector3.UP, GREEN, 30, 6.0, 0.3, 0.5, 2.0)
	Fx.ring(w, spot + Vector3.UP, GREEN, 1.6, 0.3, 0.15)
	c.force_move(Vector3.UP * 9.0 + fwd * 2.0, 0.2)
	await get_tree().create_timer(0.45).timeout
	if not is_inside_tree() or not is_instance_valid(c):
		return
	var p := target.global_position if is_instance_valid(target) and not target.ko else spot
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 20.0, 1))
	var floor_p: Vector3 = ground.position if ground else p
	# Slam: crater, debris, big launch.
	Fx.explosion(w, floor_p, ORANGE, 3.5, GREEN)
	Fx.ring(w, floor_p + Vector3.UP * 0.1, ORANGE, 9.0, 0.45, 0.35)
	Fx.burst(w, floor_p, Color(0.45, 0.42, 0.4), 50, 12.0, 0.5, 0.9, -14.0, 70.0)
	Fx.orb(w, floor_p + Vector3.UP * 0.03, Color(0.05, 0.04, 0.03, 0.8), 1.6, 0.0, 0.8)
	Fx.shake(w, floor_p, 0.9, 50.0)
	Fx.sound(w, &"land_heavy", floor_p, 4.0)
	Fx.sound(w, &"explosion", floor_p)
	Hitbox.area(w, p + Vector3.UP * 0.8, 3.0, c, ab, {"status": {"stuck": 0.6}}, 0.15, (fwd * 0.5 + Vector3.UP * 0.8).normalized())
