extends AbilityEffect
## Rudolph's three abilities (docs/ROSTER.md): Antler Jab, Nose Beam, Lead the Sleigh.

const RED := Color(1.0, 0.1, 0.08)
const GOLD := Color(1.0, 0.8, 0.3)
const MODEL := "res://fighters/roster/rudolph/model.glb"


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = {"rudolph_jab": 0.6, "rudolph_beam": 1.6, "rudolph_sleigh": 3.5}.get(String(p_ability.id), 3.0)
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"rudolph_jab":
			_jab()
		"rudolph_beam":
			_nose_beam()
		"rudolph_sleigh":
			_sleigh()


func _jab() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0, 1.6, -1.0)), 0.12)
	var tip := caster.global_position + Vector3.UP * 1.9 + fwd * 1.2
	Fx.burst(w, tip, GOLD, 14, 6.0, 0.25, 0.25, 0.0, 40.0, fwd)
	Fx.burst(w, tip, RED, 8, 4.0, 0.2, 0.2, 0.0)
	Fx.sound(w, &"whoosh", tip, -6.0)


func _nose_beam() -> void:
	var w := get_parent()
	var c := caster
	var nose := c.global_position + Vector3.UP * 1.65 - c.global_basis.z * 0.35
	var dir := (aim_point - nose).normalized()
	var end := nose + dir * 40.0
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(nose, end, 1))
	if hit:
		end = hit.position
	var core := Fx.beam(w, nose, end, Color(1, 0.6, 0.55), 0.09, 0.0, 4.0)
	var glow := Fx.beam(w, nose, end, RED, 0.35, 0.0, 1.6)
	Fx.flash(w, nose, RED, 10.0, 14.0, 1.0)
	Fx.text_pop(w, nose + Vector3.UP, "BLINK!", RED, 80, 0.8)
	Fx.sound(w, &"nose_beam", nose)
	# Multi-hit box along the beam.
	var length := nose.distance_to(end)
	var box := BoxShape3D.new()
	box.size = Vector3(0.9, 0.9, length)
	var hb := make_hitbox(box, Transform3D.IDENTITY, 1.0, dir + Vector3.UP * 0.2)
	hb.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), (nose + end) * 0.5)
	hb.rehit_interval = 0.25
	hb.extra = {"status": {"blind": 0.6}}
	for i in 10:
		await get_tree().create_timer(0.1).timeout
		if not is_inside_tree():
			return
		var m := glow.material_override as StandardMaterial3D
		m.albedo_color.a = 0.55 + 0.4 * absf(sin(i * 2.3))  # flicker
		Fx.burst(w, end, RED, 12, 6.0, 0.3, 0.25, -2.0)
	for b in [core, glow]:
		var tw := (b as MeshInstance3D).create_tween()
		tw.tween_property((b as MeshInstance3D).material_override, "albedo_color:a", 0.0, 0.15)
		tw.tween_callback((b as Node).queue_free)


func _sleigh() -> void:
	var w := get_parent()
	var c := caster
	var dir := aim_point - c.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else -c.global_basis.z
	var right := dir.cross(Vector3.UP).normalized()
	var start_pos := c.global_position - dir * 6.0
	var basis := Basis.looking_at(-dir, Vector3.UP)  # models face +Z: look away from the run direction
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.5, "LEAD THE SLEIGH!", RED, 120, 1.4)
	Fx.sound(w, &"stampede", c.global_position, 2.0)
	Fx.sound(w, &"sleigh_bells", c.global_position)
	Fx.shake(w, c.global_position, 0.4, 50.0)
	var herd: Array[Node3D] = []
	var scene := load(MODEL) as PackedScene
	for i in 7:  # V formation
		var row := (i + 1) / 2
		var side := 0.0 if i == 0 else (1.0 if i % 2 == 1 else -1.0)
		var deer := scene.instantiate() as Node3D
		w.add_child(deer)
		deer.global_transform = Transform3D(basis, start_pos - dir * row * 2.2 + right * side * row * 1.6)
		Toon.apply(deer)
		var ap := AnimationPlayer.new()
		deer.add_child(ap)
		ap.root_node = NodePath("..")
		ap.add_animation_library(&"", FighterAnimator.library())
		ap.play(&"Sprint")
		ap.speed_scale = 1.6
		Fx.trail(deer, RED, 30, 0.35, 0.5)
		herd.append(deer)
	# One wide hitbox that runs with the herd.
	var box := BoxShape3D.new()
	box.size = Vector3(9.0, 3.0, 4.0)
	var hb := make_hitbox(box, Transform3D.IDENTITY, 2.4, dir + Vector3.UP * 0.6)
	var speed := 22.0
	var t := 0.0
	while t < 2.4 and is_inside_tree():
		var dt := get_physics_process_delta_time()
		t += dt
		for d in herd:
			if is_instance_valid(d):
				d.global_position += dir * speed * dt
		hb.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), start_pos + dir * speed * t + Vector3.UP * 1.2)
		if int(t * 10.0) % 4 == 0:
			Fx.burst(w, start_pos + dir * speed * t, Color(0.9, 0.9, 0.95), 10, 4.0, 0.5, 0.5, -3.0, 70.0)
		await get_tree().physics_frame
	for d in herd:
		if is_instance_valid(d):
			Fx.burst(w, d.global_position + Vector3.UP, GOLD, 30, 6.0, 0.35, 0.6, 2.0)
			d.queue_free()
	Fx.text_pop(w, start_pos + dir * speed * 2.4 + Vector3.UP * 2.0, "JINGLE!", GOLD, 100, 1.0)
