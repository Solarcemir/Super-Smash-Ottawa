extends AbilityEffect
## Jensen Huang's three abilities (docs/ROSTER.md): Leather Jacket Whip, The More You Buy, RTX ON.
## Stylised caricature, no logos. Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

const GREEN := Color(0.46, 0.9, 0.1)
const DARK := Color(0.06, 0.06, 0.07)
const CHROME := Color(0.85, 0.9, 0.85)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 4.0 if String(p_ability.id) != "jensen_rtx" else 7.5
	super.start(p_caster, p_ability, p_aim)
	match String(ability.id):
		"jensen_whip":
			_whip()
		"jensen_cards":
			_throw_card(caster.global_position + Vector3.UP * 1.4 - caster.global_basis.z * 0.5,
				(aim_point - caster.global_position - Vector3.UP * 1.4).normalized(), 0)
			Fx.text_pop(get_parent(), caster.global_position + Vector3.UP * 2.8, "THE MORE YOU BUY...", GREEN, 90, 1.0)
		"jensen_rtx":
			_rtx_on()


## Jacket-sleeve whip: a long curved green lash with sparks.
func _whip() -> void:
	var w := get_parent()
	var fwd := -caster.global_basis.z
	var right := caster.global_basis.x
	var side := 1.0 if int(caster.get_meta(&"jensen_whip", 0)) % 2 == 0 else -1.0
	caster.set_meta(&"jensen_whip", int(caster.get_meta(&"jensen_whip", 0)) + 1)
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 1.4, 3.2)
	make_hitbox(box, Transform3D(Basis(), Vector3(0, 1.2, -2.0)), 0.14)
	var hand := caster.global_position + Vector3.UP * 1.3 + right * side * 0.4
	var prev := hand
	for k in range(1, 8):
		var t := float(k) / 7.0
		var p := hand + fwd * 3.4 * t + right * side * sin(t * PI) * 0.9 + Vector3.UP * (0.4 * sin(t * PI * 2.0))
		Fx.beam(w, prev, p, GREEN if k % 2 == 0 else DARK, 0.045 * (1.0 - t * 0.6), 0.18, 3.0)
		prev = p
	Fx.burst(w, prev, GREEN, 16, 8.0, 0.2, 0.3, 0.0, 60.0, fwd)
	Fx.sound(w, &"zap", prev, -5.0)


## A graphics card that splits into more cards on every hit (2 generations).
func _throw_card(from: Vector3, dir: Vector3, gen: int) -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var p := Projectile.spawn(w, from, dir * 32.0, c, ab, 0.45)
	p.lifetime = 1.6
	p.spin = Vector3(0, 14.0, 0)
	p.damage_mult = 1.0 if gen == 0 else 0.7
	var card := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.7, 0.1, 0.38)
	card.mesh = bm
	card.material_override = Fx.solid_material(DARK, 0.0)
	p.add_child(card)
	var strip := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.72, 0.03, 0.06)
	strip.mesh = sm
	strip.position = Vector3(0, 0.06, 0.12)
	strip.material_override = Fx.glow_material(GREEN, 3.0)
	p.add_child(strip)
	Fx.trail(p, GREEN, 20, 0.15, 0.25)
	Fx.sound(w, &"card_throw", from, -4.0)
	p.on_impact = func(pos: Vector3, hit: Fighter) -> void:
		Fx.burst(w, pos, GREEN, 24, 8.0, 0.25, 0.4, -2.0)
		if hit == null or gen >= 2 or not is_inside_tree():
			return
		Fx.text_pop(w, pos + Vector3.UP * 1.5, "...THE MORE YOU SAVE!", GREEN, 80, 0.9)
		Fx.sound(w, &"card_split", pos)
		var targets := _nearest(pos, 18.0, [hit, c], 2)
		for i in 2:
			var d := Vector3(randf_range(-1, 1), 0.4, randf_range(-1, 1)).normalized()
			if i < targets.size():
				d = ((targets[i] as Fighter).global_position + Vector3.UP - pos).normalized()
			_throw_card(pos + Vector3.UP * 0.6 + d * 0.8, d, gen + 1)


func _nearest(pos: Vector3, radius: float, skip: Array, count: int) -> Array:
	var found: Array = []
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f and not f.ko and not skip.has(f) and f.global_position.distance_to(pos) < radius:
			found.append(f)
	found.sort_custom(func(a: Fighter, b: Fighter) -> bool: return a.global_position.distance_to(pos) < b.global_position.distance_to(pos))
	return found.slice(0, count)


## RTX ON: a chrome bubble and three "frame-generated" chrome clones that laser nearby enemies for 6 s.
func _rtx_on() -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	Fx.text_pop(w, c.global_position + Vector3.UP * 3.8, "RTX ON", GREEN, 160, 1.5)
	Fx.flash(w, c.global_position + Vector3.UP * 2.0, GREEN, 12.0, 30.0, 0.7)
	Fx.ring(w, c.global_position + Vector3.UP * 0.1, GREEN, 10.0, 0.5, 0.2)
	Fx.sound(w, &"rtx_on", c.global_position, 2.0)
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = CHROME
	chrome.metallic = 1.0
	chrome.roughness = 0.08
	chrome.emission_enabled = true
	chrome.emission = GREEN * 0.15
	var bubble := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 9.0
	sphere.height = 18.0
	bubble.mesh = sphere
	var glass := chrome.duplicate() as StandardMaterial3D
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.8, 1.0, 0.8, 0.12)
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	bubble.material_override = glass
	w.add_child(bubble)
	bubble.global_position = c.global_position
	var clones: Array[Node3D] = []
	var anims: Array[AnimationPlayer] = []
	if c.def.model_scene:
		for i in 3:
			var m := c.def.model_scene.instantiate() as Node3D
			w.add_child(m)
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = chrome
			var ap := AnimationPlayer.new()
			m.add_child(ap)
			ap.root_node = NodePath("..")
			ap.add_animation_library(&"", FighterAnimator.library())
			ap.play(&"Idle")
			clones.append(m)
			anims.append(ap)
	var t := 0.0
	var shot := 0.0
	while t < 6.0 and is_inside_tree() and is_instance_valid(c) and not c.ko:
		var dt := get_physics_process_delta_time()
		t += dt
		shot -= dt
		bubble.global_position = c.global_position
		for i in clones.size():
			var a := t * 1.2 + i * TAU / 3.0
			clones[i].global_position = c.global_position + Vector3(cos(a) * 2.6, 0.0, sin(a) * 2.6)
			clones[i].rotation.y = c.rotation.y + deg_to_rad(c.def.model_yaw)
		if shot <= 0.0:
			shot = 0.7
			for i in clones.size():
				var from := clones[i].global_position + Vector3.UP * 1.4
				var targets := _nearest(from, 18.0, [c], 1)
				if targets.is_empty():
					continue
				var to := (targets[0] as Fighter).global_position + Vector3.UP
				Fx.beam(w, from, to, GREEN, 0.07, 0.15, 4.0)
				Fx.burst(w, to, GREEN, 12, 6.0, 0.2, 0.25, 0.0)
				anims[i].play(&"Punch_Cross")
				anims[i].queue(&"Idle")
				Hitbox.area(w, to, 1.3, c, ab)
			Fx.sound(w, &"laser_fire", c.global_position, -6.0)
		await get_tree().physics_frame
	for m in clones:
		if is_instance_valid(m):
			Fx.burst(w, m.global_position + Vector3.UP, GREEN, 30, 7.0, 0.3, 0.5, 1.0)
			m.queue_free()
	if is_instance_valid(bubble):
		bubble.queue_free()
