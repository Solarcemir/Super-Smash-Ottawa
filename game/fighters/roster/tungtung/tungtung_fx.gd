extends AbilityEffect
## Tung Tung Tung Sahur's three abilities (docs/ROSTER.md): Tung, Home Run, Wake-Up Call.
## Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const ORANGE := Color(1.0, 0.55, 0.12)
const FIRE := Color(1.0, 0.35, 0.05)
const WOOD := Color(0.75, 0.52, 0.3)
const WHITE := Color(1.0, 1.0, 0.95)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 3.0
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"tung_bat":
			_tung()
		"tung_homerun":
			_home_run()
		"tung_wakeup":
			_wake_up()


func _swing_arc(w: Node, center: Vector3, color: Color, radius: float, width: float) -> void:
	var fwd := -caster.global_basis.z
	var right := caster.global_basis.x
	var prev := center + right * radius
	for k in range(1, 7):  # half-circle swoosh in front
		var a := PI * float(k) / 6.0
		var p := center + right * cos(a) * radius + fwd * sin(a) * radius
		Fx.beam(w, prev, p, color, width, 0.16, 3.0)
		prev = p


## Bat swings; the 3rd hit in a row ("TUNG-TUNG-TUNG") launches upward.
func _tung() -> void:
	var w := get_parent()
	var n := int(caster.get_meta(&"tung_combo", 0)) % 3
	if Time.get_ticks_msec() - int(caster.get_meta(&"tung_combo_ms", 0)) > 1300:
		n = 0
	caster.set_meta(&"tung_combo", n + 1)
	caster.set_meta(&"tung_combo_ms", Time.get_ticks_msec())
	var fwd := -caster.global_basis.z
	var c := caster.global_position + Vector3.UP * 1.1
	var sphere := SphereShape3D.new()
	sphere.radius = 1.4
	var up := n == 2
	var hb := make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.1, -1.4)), 0.14, (Vector3.UP * 1.4 + fwd * 0.3) if up else Vector3.ZERO)
	_swing_arc(w, c, ORANGE if up else WOOD, 1.6, 0.08 if up else 0.05)
	Fx.burst(w, c + fwd * 1.4, ORANGE, 16, 7.0, 0.25, 0.3, 0.0, 60.0, fwd)
	if up:
		hb.damage_mult = 1.5
		Fx.text_pop(w, c + Vector3.UP * 1.2, "TUNG-TUNG-TUNG!", ORANGE, 90, 0.8)
		Fx.ring(w, c + fwd * 1.4, FIRE, 2.5, 0.3, 0.2)
		Fx.sound(w, &"tung_tung_tung", c)
	else:
		Fx.text_pop(w, c + Vector3.UP * 1.0 + fwd, "TUNG!", WOOD, 60, 0.5)
		Fx.sound(w, &"wood_tung", c, -3.0)


## Wind-up glow, then a full swing that sends the target across the city.
func _home_run() -> void:
	var w := get_parent()
	var c := caster
	var hand := c.global_position + Vector3.UP * 1.2 + c.global_basis.x * 0.5
	var glow := Fx.orb(w, hand, FIRE, 0.2, 3.0)
	var tw := glow.create_tween()
	tw.tween_property(glow, "scale", Vector3.ONE * 3.0, 0.35)
	Fx.sound(w, &"swing_heavy", hand, -4.0)
	await get_tree().create_timer(0.35).timeout
	if is_instance_valid(glow):
		glow.queue_free()
	if not is_inside_tree() or not is_instance_valid(c) or c.ko:
		return
	var fwd := -c.global_basis.z
	var center := c.global_position + Vector3.UP * 1.1
	var sphere := SphereShape3D.new()
	sphere.radius = 1.8
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.1, -1.5)), 0.16, (fwd + Vector3.UP * 0.55).normalized())
	_swing_arc(w, center, FIRE, 2.0, 0.12)
	Fx.flash(w, center + fwd * 2.0, WHITE, 14.0, 30.0, 0.5)  # stadium lights
	Fx.burst(w, center + fwd * 1.6, ORANGE, 40, 14.0, 0.3, 0.5, -3.0, 40.0, fwd)
	Fx.text_pop(w, center + Vector3.UP * 1.5 + fwd * 1.5, "HOME RUN!", ORANGE, 140, 1.3)
	Fx.shake(w, center, 0.4, 30.0)
	Fx.sound(w, &"home_run", center, 2.0)
	Fx.sound(w, &"crowd_cheer", center)
	Fx.sound(w, &"bat_swing", center)


## Three ground pounds: expanding orange shockwaves that stun everyone within 25 m.
func _wake_up() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	for i in 3:
		if not is_inside_tree() or not is_instance_valid(c) or c.ko:
			return
		var p := c.global_position
		Fx.text_pop(w, p + Vector3.UP * (3.0 + i), "TUNG" + "!".repeat(i + 1), ORANGE, 110 + i * 25, 0.9)
		Fx.ring(w, p + Vector3.UP * 0.15, ORANGE, 25.0, 0.6, 0.35)
		Fx.ring(w, p + Vector3.UP * 0.15, FIRE, 16.0, 0.5, 0.25)
		Fx.burst(w, p, WOOD, 40, 12.0, 0.45, 0.7, -10.0, 80.0)
		Fx.flash(w, p + Vector3.UP * 2.0, ORANGE, 8.0, 30.0, 0.35)
		Fx.shake(w, p, 0.7, 60.0)
		Fx.sound(w, &"wood_tung", p, 4.0)
		Fx.sound(w, &"shockwave", p)
		Hitbox.area(w, p + Vector3.UP, 25.0, c, ab, {}, 0.15, Vector3.UP * 0.6)
		await get_tree().create_timer(0.6).timeout
