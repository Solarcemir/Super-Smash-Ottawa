extends AbilityEffect
## Kim Jong-un's three abilities (docs/ROSTER.md): Supreme Clap, Rocket Man, Grand Toy Parade.
## Satirical caricature. Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const RED := Color(1.0, 0.2, 0.25)
const GOLD := Color(1.0, 0.82, 0.3)
const BLUE := Color(0.3, 0.55, 1.0)
const WHITE := Color(1.0, 1.0, 1.0)
const FIREWORKS: Array[Color] = [Color(1, 0.2, 0.25), Color(1, 0.82, 0.3), Color(0.3, 0.9, 1.0), Color(0.6, 1, 0.3), Color(1, 0.4, 0.9)]


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 3.0 if String(p_ability.id) != "kim_parade" else 6.0
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"kim_clap":
			_clap()
		"kim_rocket":
			_rocket_man()
		"kim_parade":
			_parade()


## Applause shockwave in front.
func _clap() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var p := caster.global_position + Vector3.UP * 1.3 + fwd * 1.0
	var sphere := SphereShape3D.new()
	sphere.radius = 1.9
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.2, -2.0)), 0.14)
	var face := Basis.looking_at(fwd, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
	Fx.ring(w, p, WHITE, 2.4, 0.25, 0.15, face)
	Fx.ring(w, p + fwd * 0.8, RED, 3.2, 0.3, 0.1, face)
	Fx.burst(w, p, GOLD, 18, 9.0, 0.22, 0.3, 0.0, 30.0, fwd)
	Fx.sound(w, &"clap", p)


## Rides a firework rocket across the sky and crash-lands in a firework burst.
func _rocket_man() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var dir := aim_dir_flat()
	var rocket := Node3D.new()
	var tube := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18
	cyl.bottom_radius = 0.18
	cyl.height = 1.4
	tube.mesh = cyl
	tube.rotation.x = PI * 0.5
	tube.material_override = Fx.glow_material(RED, 1.2)
	rocket.add_child(tube)
	var nose := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.18
	cone.height = 0.4
	nose.mesh = cone
	nose.rotation.x = -PI * 0.5
	nose.position.z = -0.9
	nose.material_override = Fx.glow_material(GOLD, 1.5)
	rocket.add_child(nose)
	c.add_child(rocket)
	rocket.position = Vector3(0, 0.3, 0)
	Fx.trail(rocket, Color(1.0, 0.6, 0.15), 50, 0.45, 0.5, 30.0)
	Fx.trail(rocket, Color(0.6, 0.6, 0.65), 25, 0.7, 0.9, 50.0)
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.0, "ROCKET MAN!", RED, 110, 1.1)
	Fx.sound(w, &"firework_launch", c.global_position)
	Sfx.play_attached(&"rocket_loop", rocket, -4.0)
	c.force_move(dir * 30.0 + Vector3.UP * 20.0, 1.0)
	await get_tree().create_timer(1.35).timeout
	if is_instance_valid(rocket):
		rocket.queue_free()
	if not is_inside_tree() or not is_instance_valid(c):
		return
	var p := c.global_position
	Fx.explosion(w, p, RED, 4.0, GOLD)
	for i in 5:
		var col: Color = FIREWORKS[i]
		Fx.burst(w, p + Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(-2, 2)), col, 35, 16.0, 0.25, 1.0, -4.0, 180.0)
	Fx.ring(w, p + Vector3.UP * 0.2, GOLD, 7.0, 0.45)
	Fx.shake(w, p, 0.6, 40.0)
	Fx.sound(w, &"firework_burst", p, 2.0)
	Fx.sound(w, &"explosion", p)
	Hitbox.area(w, p + Vector3.UP, 5.5, c, ab)


func _toy_soldier(w: Node, xf: Transform3D, coat: Color) -> Node3D:
	var root := Node3D.new()
	var parts := [
		[Vector3(0, 0.9, 0), Vector3(0.7, 1.0, 0.45), coat],
		[Vector3(0, 0.25, 0), Vector3(0.6, 0.5, 0.4), Color(0.1, 0.1, 0.15)],
		[Vector3(0, 1.65, 0), Vector3(0.5, 0.5, 0.5), Color(1.0, 0.82, 0.68)],
		[Vector3(0, 2.15, 0), Vector3(0.5, 0.6, 0.5), Color(0.08, 0.08, 0.1)],
		[Vector3(0, 0.95, -0.24), Vector3(0.12, 0.9, 0.04), WHITE],
	]
	for part: Array in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.position = part[0]
		mi.material_override = Fx.solid_material(part[2], 0.1)
		root.add_child(mi)
	w.add_child(root)
	root.global_transform = xf
	root.scale = Vector3.ONE * 1.6
	return root


func _toy_tank(w: Node, xf: Transform3D) -> Node3D:
	var root := Node3D.new()
	for part: Array in [[Vector3(0, 0.6, 0), Vector3(3.0, 1.0, 4.2), Color(0.2, 0.55, 0.25)],
			[Vector3(0, 1.4, 0.2), Vector3(1.8, 0.8, 1.8), Color(0.25, 0.65, 0.3)],
			[Vector3(0, 1.45, -1.6), Vector3(0.3, 0.3, 2.4), Color(0.15, 0.4, 0.2)],
			[Vector3(1.55, 0.35, 0), Vector3(0.3, 0.7, 4.4), Color(0.1, 0.1, 0.1)],
			[Vector3(-1.55, 0.35, 0), Vector3(0.3, 0.7, 4.4), Color(0.1, 0.1, 0.1)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = part[1]
		mi.mesh = bm
		mi.position = part[0]
		mi.material_override = Fx.solid_material(part[2], 0.1)
		root.add_child(mi)
	w.add_child(root)
	root.global_transform = xf
	return root


## A marching column of giant tin-toy soldiers and a toy tank: knocks everyone aside.
func _parade() -> void:
	var w := get_parent()
	var c := caster
	var dir := aim_dir_flat()
	var right := dir.cross(Vector3.UP).normalized()
	var start_pos := c.global_position - dir * 3.0
	var basis := Basis.looking_at(dir, Vector3.UP)
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.5, "GRAND TOY PARADE!", RED, 130, 1.5)
	Fx.sound(w, &"march_drums", c.global_position, 2.0)
	var units: Array[Node3D] = []
	var offsets: Array[Vector3] = []
	units.append(_toy_tank(w, Transform3D(basis, start_pos)))
	offsets.append(Vector3.ZERO)
	for row in 3:
		for col in 3:
			var o := -dir * (4.0 + row * 2.4) + right * (col - 1) * 2.2
			units.append(_toy_soldier(w, Transform3D(basis, start_pos + o), BLUE if (row + col) % 2 == 0 else RED))
			offsets.append(o)
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 3.0, 11.0)
	var hb := make_hitbox(box, Transform3D.IDENTITY, 4.0, Vector3.ZERO)
	hb.rehit_interval = 0.6
	var speed := 9.0
	var t := 0.0
	var confetti := 0.0
	while t < 4.0 and is_inside_tree():
		var dt := get_physics_process_delta_time()
		t += dt
		var head := start_pos + dir * speed * t
		for i in units.size():
			if is_instance_valid(units[i]):
				var bob := absf(sin(t * 9.0 + i)) * 0.35 if i > 0 else 0.0
				units[i].global_position = head + offsets[i] + Vector3.UP * bob
		hb.global_transform = Transform3D(basis, head - dir * 4.0 + Vector3.UP * 1.5)
		confetti -= dt
		if confetti <= 0.0:
			confetti = 0.25
			Fx.burst(w, head - dir * 4.0 + Vector3.UP * 4.0, FIREWORKS[randi() % FIREWORKS.size()], 20, 8.0, 0.2, 1.0, -6.0, 180.0)
		await get_tree().physics_frame
	for u in units:
		if is_instance_valid(u):
			Fx.burst(w, u.global_position + Vector3.UP, GOLD, 15, 6.0, 0.3, 0.5, -4.0)
			u.queue_free()
