extends AbilityEffect
## Skills 4 and 5 for every fighter (keys F and C): a themed LEAP SLAM and a themed BARRAGE, one shared
## script driven by the table below (name, colours, projectile shape, text, sound per character).
## Abilities live in each roster/<id>/character.tres as slots 3 and 4 with effect_scene = extra_fx.tscn.

const T := {
	# leap slams
	"santa_dive": {"kind": "slam", "c1": Color(1, 0.15, 0.15), "c2": Color(1, 0.8, 0.25), "text": "SLEIGH DIVE!", "sfx": &"ho_ho_ho"},
	"grinch_wreck": {"kind": "slam", "c1": Color(0.45, 0.85, 0.15), "c2": Color(0.6, 0.2, 0.8), "text": "WHO-VILLE WRECK!", "sfx": &"stomp"},
	"tung_logslam": {"kind": "slam", "c1": Color(1, 0.55, 0.12), "c2": Color(0.75, 0.52, 0.3), "text": "TUNG!!!", "sfx": &"wood_tung"},
	"rudolph_stomp": {"kind": "slam", "c1": Color(1, 0.15, 0.1), "c2": Color(0.3, 0.4, 1), "text": "REINDEER STOMP!", "sfx": &"stampede"},
	"frosty_avalanche": {"kind": "slam", "c1": Color(0.6, 0.9, 1), "c2": Color(1, 1, 1), "text": "AVALANCHE!", "sfx": &"ice_shatter"},
	"spider_drop": {"kind": "slam", "c1": Color(1, 0.15, 0.2), "c2": Color(0.2, 0.4, 1), "text": "SPIDER DROP!", "sfx": &"web_shoot"},
	"cena_legdrop": {"kind": "slam", "c1": Color(0.45, 0.95, 0.3), "c2": Color(1, 0.55, 0.1), "text": "TOP ROPE!", "sfx": &"crowd_cheer"},
	"trump_order": {"kind": "slam", "c1": Color(1, 0.8, 0.25), "c2": Color(1, 0.2, 0.2), "text": "EXECUTIVE ORDER!", "sfx": &"trumpet_sting"},
	"kim_stomp": {"kind": "slam", "c1": Color(1, 0.2, 0.25), "c2": Color(1, 0.82, 0.3), "text": "SUPREME STOMP!", "sfx": &"march_drums"},
	"carney_maple": {"kind": "slam", "c1": Color(1, 0.12, 0.12), "c2": Color(1, 1, 1), "text": "MAPLE AVALANCHE!", "sfx": &"stomp"},
	"jensen_drop": {"kind": "slam", "c1": Color(0.46, 0.9, 0.1), "c2": Color(0.85, 0.9, 0.85), "text": "DATACENTER DROP!", "sfx": &"rtx_on"},
	# barrages
	"santa_coal": {"kind": "barrage", "c1": Color(0.08, 0.08, 0.08), "c2": Color(1, 0.35, 0.1), "shape": "sphere", "text": "NAUGHTY COAL!", "sfx": &"whoosh"},
	"grinch_ornaments": {"kind": "barrage", "c1": Color(0.9, 0.1, 0.15), "c2": Color(0.45, 0.85, 0.15), "shape": "sphere", "text": "ROTTEN ORNAMENTS!", "sfx": &"pop"},
	"tung_splinters": {"kind": "barrage", "c1": Color(0.6, 0.4, 0.2), "c2": Color(1, 0.55, 0.12), "shape": "cone", "text": "SPLINTER STORM!", "sfx": &"bat_swing"},
	"rudolph_flares": {"kind": "barrage", "c1": Color(1, 0.1, 0.1), "c2": Color(1, 0.7, 0.5), "shape": "sphere", "text": "RED NOSE FLARES!", "sfx": &"nose_beam"},
	"frosty_icicles": {"kind": "barrage", "c1": Color(0.7, 0.92, 1), "c2": Color(1, 1, 1), "shape": "cone", "text": "ICICLE SPRAY!", "sfx": &"freeze"},
	"spider_webbombs": {"kind": "barrage", "c1": Color(0.95, 0.97, 1), "c2": Color(1, 0.2, 0.2), "shape": "sphere", "text": "WEB BOMBS!", "sfx": &"web_shoot", "status": {"stuck": 1.0}},
	"cena_belts": {"kind": "barrage", "c1": Color(1, 0.82, 0.25), "c2": Color(0.1, 0.1, 0.1), "shape": "box", "text": "TITLE BELTS!", "sfx": &"trumpet_sting"},
	"trump_bills": {"kind": "barrage", "c1": Color(0.4, 0.75, 0.35), "c2": Color(1, 0.8, 0.25), "shape": "box", "text": "GOLDEN BILLS!", "sfx": &"card_throw"},
	"kim_missiles": {"kind": "barrage", "c1": Color(1, 0.2, 0.2), "c2": Color(1, 0.75, 0.2), "shape": "cylinder", "text": "MISSILE TEST!", "sfx": &"firework_launch"},
	"carney_loonies": {"kind": "barrage", "c1": Color(1, 0.8, 0.3), "c2": Color(1, 0.15, 0.15), "shape": "coin", "text": "LOONIE BARRAGE!", "sfx": &"pop"},
	"jensen_tensors": {"kind": "barrage", "c1": Color(0.46, 0.9, 0.1), "c2": Color(0.1, 0.1, 0.1), "shape": "box", "text": "TENSOR CORES!", "sfx": &"zap"},
}


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim: Vector3) -> void:
	lifetime = 4.0
	super.start(p_caster, p_ability, p_aim)
	var e: Dictionary = T.get(String(ability.id), {"kind": "slam", "c1": caster.def.aura_color, "c2": Color.WHITE, "text": "", "sfx": &"stomp"})
	if e["kind"] == "slam":
		_slam(e)
	else:
		_barrage(e)


## Leap up and forward, then crash down: shockwave rings, debris, a light pillar, area damage that launches.
func _slam(e: Dictionary) -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var c1: Color = e["c1"]
	var c2: Color = e["c2"]
	var dir := aim_dir_flat()
	Fx.burst(w, c.global_position, c2, 24, 8.0, 0.4, 0.4, -6.0, 70.0)
	Fx.sound(w, &"super_jump", c.global_position)
	c.force_move(dir * 16.0 + Vector3.UP * 15.0, 0.5)
	Fx.trail(c, c1, 40, 0.4, 0.5)
	await get_tree().create_timer(0.7).timeout
	if not is_inside_tree() or not is_instance_valid(c) or c.ko:
		return
	c.force_move(Vector3.DOWN * 30.0, 0.15)
	await get_tree().create_timer(0.12).timeout
	if not is_inside_tree() or not is_instance_valid(c):
		return
	var p := c.global_position
	Fx.text_pop(w, p + Vector3.UP * 3.5, str(e["text"]), c1, 120, 1.0)
	Fx.ring(w, p + Vector3.UP * 0.2, c1, 9.0, 0.45, 0.4)
	Fx.ring(w, p + Vector3.UP * 0.4, c2, 6.0, 0.35, 0.25)
	Fx.burst(w, p, c1, 60, 14.0, 0.5, 0.6, -10.0, 75.0)
	Fx.burst(w, p, Color(0.5, 0.47, 0.44), 40, 10.0, 0.5, 0.8, -14.0, 70.0)
	Fx.beam(w, p, p + Vector3.UP * 14.0, c2, 0.5, 0.35, 4.0)
	Fx.flash(w, p + Vector3.UP * 2.0, c1, 8.0, 18.0, 0.4)
	Fx.shake(w, p, 0.6, 40.0)
	Fx.sound(w, e["sfx"], p, 2.0)
	Fx.sound(w, &"land_heavy", p, 2.0)
	Hitbox.area(w, p + Vector3.UP, 7.0, c, ab, {}, 0.15, Vector3.UP * 0.8 + dir * 0.4)


## A fan of 7 themed projectiles that each burst in a small explosion.
func _barrage(e: Dictionary) -> void:
	var w := get_parent()
	var c := caster
	var ab := ability
	var c1: Color = e["c1"]
	var c2: Color = e["c2"]
	var from := c.global_position + Vector3.UP * 1.6 - c.global_basis.z * 0.6
	var aim := (aim_point - from).normalized()
	Fx.text_pop(w, from + Vector3.UP * 1.5, str(e["text"]), c1.lightened(0.2), 90, 0.9)
	var extra: Dictionary = {"status": e["status"]} if e.has("status") else {}
	for i in 7:
		if not is_inside_tree() or not is_instance_valid(c):
			return
		var yaw := deg_to_rad(-27.0 + 9.0 * i)
		var d := (Basis(Vector3.UP, yaw) * aim + Vector3.UP * 0.08).normalized()
		var p := Projectile.spawn(w, from, d * 38.0, c, ab, 0.45)
		p.gravity = 3.0
		p.lifetime = 2.0
		p.extra = extra
		p.spin = Vector3(9.0, 7.0, 0.0)
		p.add_child(_mesh(str(e.get("shape", "sphere")), c1))
		Fx.trail(p, c2, 18, 0.2, 0.3)
		Fx.sound(w, e["sfx"], from, -6.0)
		p.on_impact = func(pos: Vector3, _hit: Fighter) -> void:
			Fx.explosion(w, pos, c2, 1.6, c1)
			Fx.sound(w, &"explosion_small", pos, -6.0)
			var splash := Hitbox.area(w, pos, 2.2, c, ab, extra)
			splash.damage_mult = 0.5
		await get_tree().create_timer(0.06).timeout


func _mesh(shape: String, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	match shape:
		"box":
			var b := BoxMesh.new()
			b.size = Vector3(0.7, 0.12, 0.4)
			mi.mesh = b
		"cone":
			var cn := CylinderMesh.new()
			cn.top_radius = 0.0
			cn.bottom_radius = 0.15
			cn.height = 0.8
			mi.mesh = cn
			mi.rotation.x = -PI * 0.5
		"cylinder":
			var cy := CylinderMesh.new()
			cy.top_radius = 0.12
			cy.bottom_radius = 0.12
			cy.height = 0.9
			mi.mesh = cy
			mi.rotation.x = -PI * 0.5
		"coin":
			var co := CylinderMesh.new()
			co.top_radius = 0.3
			co.bottom_radius = 0.3
			co.height = 0.06
			mi.mesh = co
		_:
			var sp := SphereMesh.new()
			sp.radius = 0.28
			sp.height = 0.56
			mi.mesh = sp
	mi.material_override = Fx.solid_material(col, 0.35)
	return mi
