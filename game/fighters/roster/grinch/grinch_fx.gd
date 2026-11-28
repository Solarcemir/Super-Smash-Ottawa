extends AbilityEffect
## The Grinch's three abilities (docs/ROSTER.md): Grabby Claws, Stole Your Christmas, Heart Grew Three Sizes.

const GREEN := Color(0.45, 0.95, 0.2)
const PURPLE := Color(0.6, 0.2, 0.9)
const PINK := Color(1.0, 0.35, 0.6)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = {"grinch_claws": 0.8, "grinch_steal": 1.2, "grinch_heart": 9.5}.get(String(p_ability.id), 3.0)
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"grinch_claws":
			_claws()
		"grinch_steal":
			_steal()
		"grinch_heart":
			_heart()


func _claws() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var right := caster.global_basis.x
	var sphere := SphereShape3D.new()
	sphere.radius = 1.1
	var hb := make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.1, -1.1)), 0.12)
	hb.extra = {"heal_attacker": 10.0}
	var c := caster.global_position + Vector3.UP * 1.2 + fwd * 1.0
	for k in 3:  # three claw slashes
		var off := right * (0.25 * (k - 1))
		Fx.beam(w, c + off + Vector3.UP * 0.5 - right * 0.4, c + off - Vector3.UP * 0.5 + right * 0.4, GREEN, 0.04, 0.22, 3.5)
	Fx.burst(w, c, GREEN, 18, 7.0, 0.25, 0.3, 0.0, 50.0, fwd)
	Fx.sound(w, &"slap", c, -4.0)


func _steal() -> void:
	var w := get_parent()
	var fwd := (aim_point - caster.global_position)
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else -caster.global_basis.z
	caster.force_move(fwd * 36.0, 0.28)
	var smoke := Fx.trail(caster, Color(0.35, 0.8, 0.2), 60, 0.6, 0.6, 60.0)
	var sparkle := Fx.trail(caster, PURPLE, 25, 0.25, 0.4)
	# The hitbox rides with the Grinch while he dashes.
	var sphere := SphereShape3D.new()
	sphere.radius = 1.3
	var hb := Hitbox.new()
	var cs := CollisionShape3D.new()
	cs.shape = sphere
	hb.add_child(cs)
	hb.setup(caster, ability, fwd + Vector3.UP * 0.2)
	hb.extra = {"steal_power": true}
	caster.add_child(hb)
	hb.position = Vector3(0, 1.0, 0)
	Fx.text_pop(w, caster.global_position + Vector3.UP * 2.5, "YOINK!", GREEN, 110, 0.9)
	Fx.sound(w, &"steal", caster.global_position)
	await get_tree().create_timer(0.32).timeout
	if is_instance_valid(hb):
		hb.queue_free()
	for e in [smoke, sparkle]:
		if is_instance_valid(e):
			(e as GPUParticles3D).emitting = false
			get_tree().create_timer(0.8).timeout.connect((e as Node).queue_free)


func _heart() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	c.add_status("giant", 8.0)
	Fx.text_pop(w, c.global_position + Vector3.UP * 4.0, "HEART GREW 3 SIZES!", PINK, 120, 1.5)
	Fx.sound(w, &"grow", c.global_position, 2.0)
	Fx.burst(w, c.global_position + Vector3.UP * 1.5, PINK, 90, 12.0, 0.55, 1.0, 3.0)
	Fx.flash(w, c.global_position + Vector3.UP * 2.0, PINK, 12.0, 30.0, 0.8)
	var aura := Fx.trail(c, GREEN, 40, 0.7, 0.8, 80.0)
	for i in 7:  # stomps
		await get_tree().create_timer(1.0).timeout
		if not is_inside_tree() or not is_instance_valid(c) or c.ko:
			break
		var p := c.global_position
		Fx.ring(w, p + Vector3.UP * 0.1, PINK, 7.0, 0.4, 0.25)
		Fx.ring(w, p + Vector3.UP * 0.1, GREEN, 5.0, 0.35, 0.3)
		Fx.burst(w, p, Color(0.8, 0.8, 0.8), 30, 8.0, 0.6, 0.6, -8.0, 80.0)
		Fx.shake(w, p, 0.4, 40.0)
		Fx.sound(w, &"stomp", p)
		Hitbox.area(w, p + Vector3.UP, 6.5, c, ab)
	if is_instance_valid(aura):
		aura.queue_free()
	if is_instance_valid(c):
		c.hp = minf(c.hp + 200.0, c.def.max_hp)
		Fx.burst(w, c.global_position + Vector3.UP * 2.0, PINK, 120, 10.0, 0.5, 1.2, 2.0)
		Fx.text_pop(w, c.global_position + Vector3.UP * 3.0, "+200 HP", PINK, 110, 1.2)
		Fx.sound(w, &"heart_burst", c.global_position)
