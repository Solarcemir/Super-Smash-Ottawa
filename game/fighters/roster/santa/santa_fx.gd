extends AbilityEffect
## Santa's three abilities (docs/ROSTER.md): Ho-Ho-Hook, Present Grenade, Naughty-List Eye Lasers.
## Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const RED := Color(1.0, 0.15, 0.15)
const GOLD := Color(1.0, 0.8, 0.25)
const GREEN := Color(0.2, 0.9, 0.35)
const WHITE := Color(1.0, 1.0, 1.0)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 4.5
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"santa_hook":
			_hook()
		"santa_present":
			_present()
		"santa_lasers":
			_lasers()


## 3-hit candy-cane combo; the 3rd hit hooks the target and pulls it in.
func _hook() -> void:
	var w := get_parent()
	var n := int(caster.get_meta(&"santa_combo", 0)) % 3
	if Time.get_ticks_msec() - int(caster.get_meta(&"santa_combo_ms", 0)) > 1200:
		n = 0
	caster.set_meta(&"santa_combo", n + 1)
	caster.set_meta(&"santa_combo_ms", Time.get_ticks_msec())
	var fwd := -caster.global_basis.z
	var right := caster.global_basis.x
	var c := caster.global_position + Vector3.UP * 1.2 + fwd * 1.1
	var sphere := SphereShape3D.new()
	sphere.radius = 1.15 if n < 2 else 1.6
	var hb := make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.2, -1.2 if n < 2 else -1.9)), 0.14)
	var side := 1.0 if n % 2 == 0 else -1.0
	for k in 2:  # candy-cane swoosh: red and white stripes
		var off := Vector3.UP * (0.09 * k)
		Fx.beam(w, c + right * side * 0.8 + Vector3.UP * 0.5 + off, c - right * side * 0.8 - Vector3.UP * 0.3 + off,
			RED if k == 0 else WHITE, 0.06, 0.18, 3.0)
	Fx.burst(w, c, GOLD, 14, 6.0, 0.22, 0.3, 0.0, 50.0, fwd)
	if n == 2:
		hb.pull = true
		hb.damage_mult = 1.4
		Fx.beam(w, caster.global_position + Vector3.UP * 1.3, c + fwd * 1.5, RED, 0.08, 0.25, 3.0)
		Fx.text_pop(w, c + Vector3.UP, "HO HO HOOK!", GOLD, 80, 0.7)
		Fx.sound(w, &"ho_ho_ho", c, -2.0)
	else:
		Fx.sound(w, &"whoosh", c, -6.0)


## Lobbed gift that bursts into a confetti + ribbon shockwave.
func _present() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var from := c.global_position + Vector3.UP * 1.6 - c.global_basis.z * 0.4
	var to := aim_point - from
	var flat := Vector3(to.x, 0.0, to.z)
	var dir := flat.normalized() if flat.length() > 0.1 else -c.global_basis.z
	var dist := clampf(flat.length(), 6.0, 28.0)
	var flight := 1.0
	var g := 20.0
	var vy := clampf(g * flight * 0.5 + to.y / flight, 4.0, 22.0)
	var p := Projectile.spawn(w, from, dir * (dist / flight) + Vector3.UP * vy, c, ab, 0.5)
	p.gravity = g
	p.lifetime = 3.0
	p.spin = Vector3(4.0, 6.0, 0.0)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.55, 0.45, 0.55)
	box.mesh = bm
	box.material_override = Fx.solid_material(RED, 0.25)
	p.add_child(box)
	for k in 2:  # gold ribbon
		var rib := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(0.58 if k == 0 else 0.12, 0.48, 0.12 if k == 0 else 0.58)
		rib.mesh = rm
		rib.material_override = Fx.glow_material(GOLD, 2.0)
		p.add_child(rib)
	Fx.trail(p, GOLD, 20, 0.2, 0.3)
	Fx.sound(w, &"present_bounce", from, -4.0)
	p.on_impact = func(pos: Vector3, _hit: Fighter) -> void:
		Fx.explosion(w, pos, RED, 3.5, GOLD)
		for col: Color in [RED, GOLD, GREEN]:
			Fx.burst(w, pos + Vector3.UP * 0.5, col, 30, 14.0, 0.25, 0.9, -9.0, 180.0)
		Fx.ring(w, pos + Vector3.UP * 0.2, GOLD, 6.0, 0.4)
		Fx.shake(w, pos, 0.45, 40.0)
		Fx.sound(w, &"explosion", pos)
		Fx.sound(w, &"confetti_pop", pos)
		Hitbox.area(w, pos, 5.0, c, ab)


## 3 s of twin eye lasers along Santa's facing (steer by turning); marks targets NAUGHTY.
func _lasers() -> void:
	var w := get_parent()
	var c := caster
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.5, "NAUGHTY LIST!", RED, 130, 1.4)
	Fx.sound(w, &"ho_ho_ho", c.global_position, 2.0)
	Fx.sound(w, &"laser_fire", c.global_position)
	var beams: Array[MeshInstance3D] = []
	for i in 2:
		beams.append(Fx.beam(w, c.global_position, c.global_position + Vector3.UP, Color(1, 0.75, 0.65), 0.05, 0.0, 4.0))
		beams.append(Fx.beam(w, c.global_position, c.global_position + Vector3.UP, RED, 0.22, 0.0, 2.0))
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.2, 1.0)
	var hb := make_hitbox(box, Transform3D.IDENTITY, 3.0)
	hb.rehit_interval = 0.3
	hb.extra = {"status": {"mark": 6.0}}
	var t := 0.0
	var ember := 0.0
	while t < 3.0 and is_inside_tree() and is_instance_valid(c) and not c.ko:
		var dt := get_physics_process_delta_time()
		t += dt
		var fwd := -c.global_basis.z
		var eye := c.global_position + Vector3.UP * 1.7 * c.visual.scale.y + fwd * 0.25
		var dir := (fwd + Vector3.DOWN * 0.3).normalized()
		var end := eye + dir * 30.0
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, end, 1))
		if hit:
			end = hit.position
		for i in 2:
			var off := c.global_basis.x * (0.07 if i == 0 else -0.07)
			Fx.set_beam(beams[i * 2], eye + off, end + off * 3.0)
			Fx.set_beam(beams[i * 2 + 1], eye + off, end + off * 3.0)
		box.size = Vector3(1.4, 1.4, maxf(eye.distance_to(end), 0.5))
		hb.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), (eye + end) * 0.5)
		ember -= dt
		if hit and ember <= 0.0:  # scorch line: embers + a dark mark along the street
			ember = 0.07
			Fx.burst(w, end, Color(1.0, 0.45, 0.1), 10, 5.0, 0.3, 0.4, -2.0)
			Fx.orb(w, end + Vector3.UP * 0.02, Color(0.08, 0.02, 0.0, 0.7), 0.35, 0.0, 0.7)
		await get_tree().physics_frame
	for b in beams:
		if is_instance_valid(b):
			b.queue_free()
