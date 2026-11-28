extends AbilityEffect
## The nuke: a bomb falls on the aim point (40-120 m away), then a blinding flash, a huge fireball, a rising
## mushroom cloud, three shockwaves, broken street furniture and fires burning for 10 s. Everyone except
## the caster within RADIUS (x Hitbox.AREA_SCALE) is KO'd, credited to the caster.

const RADIUS := 60.0
const FIRE := Color(1.0, 0.42, 0.06)
const HOT := Color(1.0, 0.95, 0.75)
const SMOKE := Color(0.22, 0.19, 0.17, 0.85)
const WARN := Color(1.0, 0.12, 0.08)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 16.0
	super.start(p_caster, p_ability, p_aim)
	_drop()


func _drop() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var off := aim_point - c.global_position
	off.y = 0.0
	var target := aim_point
	if off.length() > 120.0:
		target = c.global_position + off.normalized() * 120.0
	elif off.length() < 40.0:
		target = c.global_position + aim_dir_flat() * 40.0
	var g := target
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(target + Vector3.UP * 250.0, target + Vector3.DOWN * 250.0, 1))
	if hit:
		g = hit.position
	# Warning: siren text, target ring, countdown beeps.
	Fx.text_pop(w, g + Vector3.UP * 14.0, "NUKE INCOMING!", WARN, 240, 2.4)
	Fx.ring(w, g + Vector3.UP * 0.4, WARN, RADIUS, 1.7, 0.8)
	Fx.sound(w, &"ui_countdown", c.global_position, 6.0)
	Fx.sound(w, &"firework_launch", g, 6.0)
	# The bomb.
	var bomb := Node3D.new()
	var dark := Fx.solid_material(Color(0.22, 0.25, 0.2), 0.0)
	for part: Array in [[Vector3.ZERO, Vector3(1.0, 3.2, 1.0), dark], [Vector3(0, -1.9, 0), Vector3(0.9, 0.9, 0.9), dark],
			[Vector3(0, 1.8, 0), Vector3(2.0, 0.15, 0.15), dark], [Vector3(0, 1.8, 0), Vector3(0.15, 0.15, 2.0), dark],
			[Vector3(0, 0.3, 0), Vector3(1.05, 0.35, 1.05), Fx.glow_material(Color(1.0, 0.85, 0.1), 2.0)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.position = part[0]
		mi.material_override = part[2]
		bomb.add_child(mi)
	w.add_child(bomb)
	bomb.global_position = g + Vector3.UP * 170.0
	Fx.trail(bomb, Color(0.8, 0.8, 0.8), 40, 0.8, 0.8, 20.0)
	var fall := bomb.create_tween()
	fall.tween_property(bomb, "global_position", g + Vector3.UP * 1.5, 1.7).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	for i in 3:
		await get_tree().create_timer(0.55).timeout
		Fx.sound(w, &"ui_countdown", c.global_position if is_instance_valid(c) else g, 6.0)
	await get_tree().create_timer(0.05).timeout
	if is_instance_valid(bomb):
		bomb.queue_free()
	if is_inside_tree():
		_detonate(w, g, c, ab)


func _detonate(w: Node, g: Vector3, c: Fighter, ab: AbilityDef) -> void:
	# Blinding flash + everyone's screen shakes.
	Fx.flash(w, g + Vector3.UP * 25.0, HOT, 80.0, 500.0, 1.4)
	Fx.shake(w, g, 1.6, 600.0)
	Fx.sound(w, &"explosion", g, 10.0)
	Fx.sound(w, &"shockwave", g, 8.0)
	Fx.text_pop(w, g + Vector3.UP * 30.0, "BOOM", HOT, 360, 2.0)
	# KO everyone around (host applies it; the caster is the hitbox owner, so immune).
	Hitbox.area(w, g + Vector3.UP * 3.0, RADIUS, c if is_instance_valid(c) else null, ab, {}, 0.35, Vector3.UP)
	_break_street(g)
	# Fireball: white core, orange ball, both swelling then cooling.
	var core := Fx.orb(w, g + Vector3.UP * 8.0, HOT, 1.0, 8.0)
	var ball := Fx.orb(w, g + Vector3.UP * 10.0, FIRE, 1.0, 5.0)
	var tw := ball.create_tween().set_parallel()
	tw.tween_property(core, "scale", Vector3.ONE * 18.0, 0.35)
	tw.tween_property(ball, "scale", Vector3.ONE * 34.0, 0.8).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(ball, "global_position:y", g.y + 45.0, 3.5)
	tw.tween_property(ball.material_override, "albedo_color", SMOKE, 3.5)
	tw.tween_property(core, "scale", Vector3.ONE * 0.1, 0.8)
	tw.chain().tween_callback(core.queue_free)
	# Shockwaves along the ground and in the air.
	for i in 3:
		Fx.ring(w, g + Vector3.UP * (0.6 + i * 4.0), [HOT, FIRE, Color(0.55, 0.5, 0.45)][i], RADIUS * (1.3 + i * 0.5), 1.2 + i * 0.5, 2.5)
	# Debris and fire blast.
	Fx.burst(w, g + Vector3.UP * 2.0, FIRE, 260, 45.0, 2.2, 2.0, 4.0)
	Fx.burst(w, g + Vector3.UP * 2.0, Color(0.35, 0.3, 0.28), 160, 38.0, 1.6, 2.5, -14.0)
	Fx.burst(w, g + Vector3.UP * 6.0, HOT, 120, 60.0, 1.2, 0.8, 0.0)
	# Scorched ground.
	var scorch := Fx.orb(w, g + Vector3.UP * 0.05, Color(0.04, 0.03, 0.02, 0.9), RADIUS * 0.55, 0.0, 0.9)
	scorch.scale = Vector3(1.0, 0.02, 1.0)
	# Mushroom cloud: a stem of rising smoke and a cap of fire turning to smoke, for ~5 s.
	var fires: Array[Vector3] = []
	for i in 16:
		var a := randf() * TAU
		var r := sqrt(randf()) * RADIUS * 0.8
		fires.append(g + Vector3(cos(a) * r, 0.5, sin(a) * r))
	var t := 0.0
	while t < 10.0 and is_inside_tree():
		var k := minf(t / 4.0, 1.0)
		if t < 5.0:
			Fx.burst(w, g + Vector3.UP * (6.0 + 40.0 * k), SMOKE, 30, 6.0, 4.0, 1.6, 6.0, 60.0)
			Fx.burst(w, g + Vector3.UP * (12.0 + 50.0 * k), FIRE.lerp(SMOKE, k), 40, 14.0, 5.0, 1.4, 2.0, 180.0)
		for fp in fires:  # fires keep burning
			if randf() < 0.35:
				Fx.burst(w, fp, FIRE, 14, 4.0, 1.2, 0.9, 7.0, 25.0)
		if randf() < 0.2:
			Fx.sound(w, &"explosion_small", fires[randi() % fires.size()], -4.0)
		t += 0.35
		await get_tree().create_timer(0.35).timeout
	if is_instance_valid(ball):
		var fade := ball.create_tween()
		fade.tween_property(ball.material_override, "albedo_color:a", 0.0, 2.0)
		fade.tween_callback(ball.queue_free)
	if is_instance_valid(scorch):
		get_tree().create_timer(20.0).timeout.connect(scorch.queue_free)


## Breaks lamps, traffic lights and trees in the blast (physics/breakables).
func _break_street(g: Vector3) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS * Hitbox.AREA_SCALE
	q.shape = sphere
	q.transform = Transform3D(Basis(), g)
	q.collision_mask = 1 | 2
	for r: Dictionary in get_world_3d().direct_space_state.intersect_shape(q, 512):
		var col: Object = r.get("collider")
		if col and col.has_meta("bf"):
			var p := (col as Node3D).global_position if col is Node3D else g
			BreakableField.break_hit(col, 999.0, ((p - g).normalized() + Vector3.UP * 0.5) * 25.0)
