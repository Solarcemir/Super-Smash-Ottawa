extends AbilityEffect
## Spider-Elf's three abilities (docs/ROSTER.md): Web Jab, Web Yank, Christmas Lights Web.

const RED := Color(0.95, 0.12, 0.15)
const BLUE := Color(0.2, 0.4, 1.0)
const WEB := Color(0.95, 0.97, 1.0)
const BULBS: Array[Color] = [Color(1, 0.15, 0.1), Color(0.2, 1, 0.3), Color(1, 0.8, 0.1), Color(0.3, 0.5, 1)]


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 5.0
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"spider_jab":
			_jab()
		"spider_yank":
			_yank()
		"spider_lights":
			_lights_web()


func _jab() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var hand := caster.global_position + Vector3.UP * 1.3 + fwd * 0.6
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.2, -1.1)), 0.12)
	Fx.sound(w, &"whoosh", hand, -6.0)
	Fx.beam(w, hand, hand + fwd * 2.2 + Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.3), 0), WEB, 0.03, 0.18)
	Fx.burst(w, hand + fwd * 0.8, RED, 14, 6.0, 0.25, 0.25, 0.0, 40.0, fwd)


func _yank() -> void:
	var w := get_parent()
	var c := caster
	var from := c.global_position + Vector3.UP * 1.4
	var dir := (aim_point - from).normalized()
	var p := Projectile.spawn(w, from, dir * 70.0, c, ability, 0.35)
	Fx.sound(w, &"web_shoot", from)
	p.lifetime = 0.6
	p.pull = true
	p.extra = {"status": {"stuck": 0.6}}
	Fx.orb(p, p.global_position, WEB, 0.15, 2.0)
	var line := Fx.beam(w, from, from, WEB, 0.035, 0.0, 2.2)
	var follow := func() -> void:
		if is_instance_valid(p) and is_instance_valid(c) and is_instance_valid(line):
			Fx.set_beam(line, c.global_position + Vector3.UP * 1.4, p.global_position)
	get_tree().process_frame.connect(follow)
	p.on_impact = func(pos: Vector3, hit: Fighter) -> void:
		if get_tree().process_frame.is_connected(follow):
			get_tree().process_frame.disconnect(follow)
		if is_instance_valid(line):
			Fx.set_beam(line, c.global_position + Vector3.UP * 1.4 if is_instance_valid(c) else pos, pos)
			var tw := line.create_tween()
			tw.tween_property(line.material_override, "albedo_color:a", 0.0, 0.3)
			tw.tween_callback(line.queue_free)
		Fx.burst(w, pos, WEB, 30, 7.0, 0.25, 0.4, -4.0)
		if hit == null and is_instance_valid(c):
			# Missed a fighter, hit a wall: zip toward it (web-swing mobility).
			var to := pos - c.global_position
			c.force_move(to.normalized() * 34.0 + Vector3.UP * 10.0, clampf(to.length() / 34.0, 0.1, 0.6))
			Fx.text_pop(w, pos, "THWIP!", WEB, 70, 0.6)
			Fx.sound(w, &"whoosh", c.global_position, -2.0)


func _lights_web() -> void:
	var w := get_parent()
	var center := caster.global_position
	var r := 10.0
	Fx.text_pop(w, center + Vector3.UP * 3.5, "DECK THE HALLS!", RED, 120, 1.4)
	Fx.sound(w, &"web_shoot", center, 2.0)
	Fx.sound(w, &"sleigh_bells", center)
	Fx.flash(w, center + Vector3.UP * 3.0, Color(1, 0.9, 0.6), 10.0, r * 3.0, 0.6)
	Fx.shake(w, center, 0.45, 50.0)
	var strands: Array[MeshInstance3D] = []
	var bulbs: Array[MeshInstance3D] = []
	var spokes := 10
	for i in spokes:
		var a := i * TAU / spokes
		var outer := center + Vector3(cos(a) * r, 0.4 + 2.5 * float(i % 2), sin(a) * r)
		var top := center + Vector3.UP * 5.5
		strands.append(Fx.beam(w, top, outer, WEB, 0.03, 0.0, 1.5))
		for k in 5:  # coloured bulbs along each strand
			var t := (k + 1) / 6.0
			bulbs.append(Fx.orb(w, top.lerp(outer, t), BULBS[(i + k) % BULBS.size()], 0.16, 3.5))
	for i in spokes:  # outer ring of lights
		var a0 := i * TAU / spokes
		var a1 := (i + 1) * TAU / spokes
		strands.append(Fx.beam(w, center + Vector3(cos(a0) * r, 1.5, sin(a0) * r), center + Vector3(cos(a1) * r, 1.5, sin(a1) * r), WEB, 0.03, 0.0, 1.5))
	# Trap + zap: multi-hit area for 4 s.
	var sphere := SphereShape3D.new()
	sphere.radius = r
	var hb := make_hitbox(sphere, Transform3D.IDENTITY, 4.0)
	hb.global_position = center + Vector3.UP
	hb.rehit_interval = 0.5
	hb.extra = {"status": {"stuck": 0.7, "zap": 0.7}}
	for t in 8:  # twinkle
		await get_tree().create_timer(0.5).timeout
		if not is_inside_tree():
			break
		for b in bulbs:
			if is_instance_valid(b):
				b.visible = randf() > 0.25
		Fx.sound(w, &"zap", center, -5.0)
		Fx.burst(w, center + Vector3(randf_range(-r, r) * 0.6, 1.0, randf_range(-r, r) * 0.6), Color(0.6, 0.85, 1.0), 16, 8.0, 0.2, 0.2, 0.0)
	for n in strands + bulbs:
		if is_instance_valid(n):
			n.queue_free()
	Fx.burst(w, center + Vector3.UP * 2.0, Color(1, 0.9, 0.5), 80, 12.0, 0.35, 0.8, -6.0)
