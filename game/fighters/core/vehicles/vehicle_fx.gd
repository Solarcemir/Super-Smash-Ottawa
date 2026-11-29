extends AbilityEffect
## Vehicle weapons (VehicleKit.WEAPONS): cannon, machine gun, rockets, minigun, homing missiles, bomb.

const FIRE := Color(1.0, 0.5, 0.12)
const TRACER := Color(1.0, 0.9, 0.5)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 5.0
	super.start(p_caster, p_ability, p_aim)
	var w := get_parent()
	var c := caster
	var muzzle := c.global_position + Vector3.UP * 1.8 - c.global_basis.z * 3.0
	var dir := (aim_point - muzzle).normalized()
	match String(ability.id):
		"tank_cannon":
			_shell(w, muzzle, dir * 75.0, 4.0, 4.5, 0.5)
			Fx.burst(w, muzzle, FIRE, 30, 10.0, 0.5, 0.25, 0.0, 30.0, dir)
			Fx.sound(w, &"explosion_small", muzzle, 2.0)
		"tank_mg", "heli_minigun":
			var spread := Vector3(randf_range(-0.03, 0.03), randf_range(-0.02, 0.02), randf_range(-0.03, 0.03))
			var p := Projectile.spawn(w, muzzle, (dir + spread).normalized() * 140.0, c, ability, 0.25)
			p.lifetime = 1.0
			p.add_child(_tracer())
			Fx.sound(w, &"hit_light", muzzle, -10.0)
		"heli_rockets":
			for s in [-1.0, 1.0]:
				_shell(w, muzzle + c.global_basis.x * s * 1.1, dir * 60.0, 0.0, 3.5, 0.4)
			Fx.sound(w, &"firework_launch", muzzle, -2.0)
		"plane_missiles":
			var m := _shell(w, muzzle, dir * 55.0, 0.0, 3.5, 0.45)
			m.homing_target = _target_ahead(c, 120.0)
			m.homing_turn = 2.8
			Fx.sound(w, &"firework_launch", muzzle, -2.0)
		"trex_bite":
			var fwd := -c.global_basis.z
			var mouth := c.global_position + Vector3.UP * 4.5 + fwd * 4.0
			Hitbox.area(w, mouth, 3.2, c, ability, {}, 0.15, (fwd + Vector3.UP * 0.4).normalized())
			Fx.burst(w, mouth, Color(1, 0.95, 0.9), 30, 9.0, 0.35, 0.3, 0.0, 60.0, fwd)
			Fx.text_pop(w, mouth + Vector3.UP, "CHOMP!", Color(1, 0.3, 0.2), 100, 0.6)
			Fx.sound(w, &"slap", mouth, 4.0)
		"trex_roar":
			var head := c.global_position + Vector3.UP * 5.0 - c.global_basis.z * 3.0
			for k in 3:
				Fx.ring(w, head, Color(1, 0.6, 0.2), 10.0 + k * 6.0, 0.5 + k * 0.15, 0.4, Basis.looking_at(-c.global_basis.z, Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5))
			Hitbox.area(w, c.global_position - c.global_basis.z * 8.0, 9.0, c, ability, {"status": {"stuck": 1.5}})
			Fx.text_pop(w, head + Vector3.UP * 2.0, "ROOOAR!", Color(1, 0.5, 0.1), 180, 1.2)
			Fx.shake(w, head, 0.7, 60.0)
			Fx.sound(w, &"stampede", head, 6.0)
		"ptero_eggs":
			var egg := _shell(w, c.global_position + Vector3.DOWN * 0.5, c.velocity * 0.8 + Vector3.DOWN * 6.0, 30.0, 5.0, 0.6)
			egg.get_child(0).queue_free()
			var orn := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 0.55
			sp.height = 1.1
			orn.mesh = sp
			var om := StandardMaterial3D.new()
			om.albedo_color = [Color(0.9, 0.1, 0.15), Color(0.2, 0.7, 0.3), Color(0.2, 0.4, 1.0), Color(1, 0.8, 0.2)][randi() % 4]
			om.metallic = 0.9
			om.roughness = 0.1
			orn.material_override = om
			egg.add_child(orn)
			Fx.sound(w, &"whoosh", c.global_position)
		"ptero_screech":
			Fx.ring(w, c.global_position, Color(0.9, 0.9, 1.0), 18.0, 0.6, 0.5)
			Hitbox.area(w, c.global_position + Vector3.DOWN * 4.0, 12.0, c, ability, {"status": {"stuck": 1.0}}, 0.15, Vector3.UP)
			Fx.text_pop(w, c.global_position + Vector3.UP * 2.0, "SKREEEE!", Color(0.8, 0.9, 1.0), 150, 1.0)
			Fx.sound(w, &"zap", c.global_position, 6.0)
		"bronto_stomp":
			var p := c.global_position
			for k in 3:
				Fx.ring(w, p + Vector3.UP * 0.3, [Color(1, 0.8, 0.5), Color(0.8, 0.7, 0.6), Color(1, 1, 1)][k], 14.0 + k * 7.0, 0.6 + k * 0.2, 0.6)
			Fx.burst(w, p, Color(0.55, 0.5, 0.45), 120, 18.0, 1.0, 1.0, -12.0, 80.0)
			Fx.burst(w, p, Color(0.95, 0.97, 1.0), 80, 14.0, 0.7, 1.2, -6.0, 80.0)
			Hitbox.area(w, p + Vector3.UP, 13.0, c, ability, {}, 0.2, Vector3.UP)
			Fx.text_pop(w, p + Vector3.UP * 16.0, "MEGA STOMP!", Color(1, 0.85, 0.3), 220, 1.2)
			Fx.shake(w, p, 1.2, 120.0)
			Fx.sound(w, &"stomp", p, 10.0)
			Fx.sound(w, &"explosion", p, 4.0)
		"bronto_tail":
			var back := c.global_position + c.global_basis.z * 14.0 + Vector3.UP * 4.0
			Fx.ring(w, back, Color(0.9, 0.9, 0.8), 12.0, 0.4, 0.5)
			Fx.burst(w, back, Color(1, 1, 1), 50, 14.0, 0.5, 0.5, -6.0)
			Hitbox.area(w, back, 10.0, c, ability, {}, 0.2, (c.global_basis.x + Vector3.UP * 0.5).normalized())
			Fx.text_pop(w, back + Vector3.UP * 3.0, "TAIL WHIP!", Color(1, 0.9, 0.6), 150, 0.9)
			Fx.sound(w, &"swing_heavy", back, 8.0)
		"plane_bomb":
			var drop := c.global_position + Vector3.DOWN * 1.0
			_shell(w, drop, c.velocity * 0.9 + Vector3.DOWN * 4.0, 30.0, 8.0, 0.8)
			Fx.sound(w, &"whoosh", drop)


## Explosive projectile with a smoke trail; returns it (missiles add homing).
func _shell(w: Node, from: Vector3, vel: Vector3, gravity: float, blast: float, size: float) -> Projectile:
	var c := caster
	var ab := ability
	var p := Projectile.spawn(w, from, vel, c, ab, size)
	p.gravity = gravity
	p.lifetime = 4.0
	var body := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = size * 0.35
	cy.bottom_radius = size * 0.35
	cy.height = size * 2.4
	body.mesh = cy
	body.rotation.x = -PI * 0.5
	body.material_override = Fx.solid_material(Color(0.25, 0.27, 0.22), 0.0)
	p.add_child(body)
	Fx.trail(p, Color(0.75, 0.75, 0.75), 30, 0.5, 0.6, 20.0)
	Fx.trail(p, FIRE, 20, 0.25, 0.2, 10.0)
	var owner_ref: WeakRef = weakref(c)  # the shooter may leave the game while the shell is still flying
	p.on_impact = func(pos: Vector3, _hit: Fighter) -> void:
		var shooter := owner_ref.get_ref() as Fighter
		Fx.explosion(w, pos, FIRE, blast * 0.7, Color(1, 0.9, 0.6))
		Fx.burst(w, pos, Color(0.35, 0.32, 0.3), int(blast * 8), blast * 2.0, 0.6, 0.9, -8.0)
		Fx.shake(w, pos, minf(blast * 0.1, 0.8), blast * 8.0)
		Fx.sound(w, &"explosion" if blast > 5.0 else &"explosion_small", pos)
		Hitbox.area(w, pos, blast, shooter, ab)
	return p


func _tracer() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.05
	cy.height = 1.6
	mi.mesh = cy
	mi.rotation.x = -PI * 0.5
	mi.material_override = Fx.glow_material(TRACER, 4.0)
	return mi


func _target_ahead(c: Fighter, max_d: float) -> Fighter:
	var best: Fighter = null
	var best_s := INF
	var fwd := -c.global_basis.z
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f == null or f == c or f.ko:
			continue
		var to := f.global_position - c.global_position
		var d := to.length()
		if d < max_d and to.normalized().dot(fwd) > 0.5 and d < best_s:
			best_s = d
			best = f
	return best
