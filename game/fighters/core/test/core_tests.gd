extends Node3D
## Automated checks of the fighter contracts (docs/ARCHITECTURE.md) on a flat test ground, offline.
## Run: bash tools/godot.sh run res://fighters/core/test/core_tests.tscn --resolution 960x540
## Writes ../shots/fighter_core_tests.json and prints PASS/FAIL per check.

const FIGHTER := preload("res://fighters/core/fighter.tscn")
const PUNCH := preload("res://fighters/core/test/test_punch.tscn")

var results: Array[Dictionary] = []


func _ready() -> void:
	_build_world()
	await _frames(3)
	await _test_jump()
	await _test_air_jump()
	await _test_glide()
	await _test_dash()
	await _test_step_up()
	await _test_cast_hit_cooldown()
	await _test_ko()
	await _test_web_swing()
	await _test_nuke()
	await _test_vehicles()
	await _test_no_friendly_fire()
	var ok := results.all(func(r: Dictionary) -> bool: return r.pass)
	var out := ProjectSettings.globalize_path("res://").path_join("../shots/fighter_core_tests.json").simplify_path()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"all_pass": ok, "results": results}, "  "))
	f.close()
	print("[core-tests] %s -> %s" % ["ALL PASS" if ok else "FAILURES", out])
	get_tree().quit(0 if ok else 1)


func _check(test_name: String, passed: bool, info: Dictionary) -> void:
	results.append({"name": test_name, "pass": passed, "info": info})
	print("[core-tests] %s %s %s" % ["PASS" if passed else "FAIL", test_name, info])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _build_world() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	add_child(ground)
	var step := StaticBody3D.new()  # 0.3 m curb at z = -8 .. -12
	var cs2 := CollisionShape3D.new()
	var box2 := BoxShape3D.new()
	box2.size = Vector3(6.0, 0.3, 4.0)
	cs2.shape = box2
	cs2.position = Vector3(40.0, 0.15, -10.0)
	step.add_child(cs2)
	add_child(step)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 10.0, 25.0)
	add_child(cam)
	cam.look_at(Vector3.ZERO)


func _fighter(at: Vector3, with_ability := false) -> Fighter:
	var d := CharacterDef.new()
	if with_ability:
		var ab := AbilityDef.new()
		ab.id = &"test_punch"
		ab.cooldown = 1.0
		ab.cast_time = 0.05
		ab.damage = 100.0
		ab.knockback = 12.0
		ab.effect_scene = PUNCH
		d.abilities = [ab, ab, ab]
	var f: Fighter = FIGHTER.instantiate()
	f.setup(d, 1)
	add_child(f)
	f.global_position = at
	f.reset_physics_interpolation()
	return f


func _test_jump() -> void:
	var f := _fighter(Vector3(0, 0, 0))
	await _frames(5)
	f.set_virtual_input({"jump": true})
	await _frames(2)
	f.set_virtual_input({})
	var top := 0.0
	for i in 150:
		await get_tree().physics_frame
		top = maxf(top, f.global_position.y)
	_check("super_jump_height", top > 8.0 and top < 13.0, {"max_y": snappedf(top, 0.1)})
	f.queue_free()


func _test_air_jump() -> void:
	var f := _fighter(Vector3(10, 0, 0))
	await _frames(5)
	f.set_virtual_input({"jump": true})
	await _frames(2)
	f.set_virtual_input({})
	while f.velocity.y > 0.0:
		await get_tree().physics_frame
	var apex1 := f.global_position.y
	f.set_virtual_input({"jump": true})
	await _frames(2)
	f.set_virtual_input({})
	var top := apex1
	for i in 120:
		await get_tree().physics_frame
		top = maxf(top, f.global_position.y)
	_check("air_jump", top > apex1 + 5.0, {"apex1": snappedf(apex1, 0.1), "apex2": snappedf(top, 0.1)})
	f.queue_free()


func _test_glide() -> void:
	var f := _fighter(Vector3(20, 0, 0))
	await _frames(5)
	f.set_virtual_input({"jump": true})
	await _frames(2)
	f.set_virtual_input({})
	while f.velocity.y > -1.0:
		await get_tree().physics_frame
	f.set_virtual_input({"jump": true})  # held: glide (the air jump is consumed on the press)
	await _frames(60)
	var fall := -f.velocity.y
	_check("glide_fall_speed", fall <= Fighter.GLIDE_FALL_SPEED + 0.5, {"fall_speed": snappedf(fall, 0.01)})
	f.queue_free()


func _test_dash() -> void:
	var f := _fighter(Vector3(30, 0, 0))
	await _frames(5)
	f.set_virtual_input({"move": Vector2(0, -1), "dash": true, "look_yaw": 0.0})
	var peak := 0.0
	for i in 8:
		await get_tree().physics_frame
		peak = maxf(peak, Vector2(f.velocity.x, f.velocity.z).length())
	_check("dash_speed", peak >= 20.0, {"peak": snappedf(peak, 0.1)})
	f.queue_free()


func _test_step_up() -> void:
	var f := _fighter(Vector3(40, 0, -4))
	await _frames(5)
	f.set_virtual_input({"move": Vector2(0, -1), "look_yaw": 0.0})
	var top := 0.0
	for i in 90:  # walks over the 0.3 m step (z -8..-12) and off the far side
		await get_tree().physics_frame
		if f.global_position.z < -8.5 and f.global_position.z > -11.5:
			top = maxf(top, f.global_position.y)
	_check("step_up_30cm", top > 0.25 and f.global_position.z < -12.0,
		{"max_y_on_step": snappedf(top, 0.01), "end_z": snappedf(f.global_position.z, 0.1)})
	f.queue_free()


## Spider-Elf passive: jump, use up the air jumps, then the next press webs the wall ahead and zips toward it.
func _test_web_swing() -> void:
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(20.0, 40.0, 1.0)
	cs.shape = bx
	wall.add_child(cs)
	add_child(wall)
	wall.position = Vector3(-60.0, 20.0, -25.0)
	var f: Fighter = FIGHTER.instantiate()
	f.setup(CharacterDef.load_by_id(&"spiderman"), 1)
	add_child(f)
	f.global_position = Vector3(-60.0, 0.0, 0.0)
	f.reset_physics_interpolation()
	await _frames(5)
	var z0 := f.global_position.z
	for i in 2 + f.def.air_jumps:  # floor jump, every air jump, then the web
		f.set_virtual_input({"jump": true, "look_yaw": 0.0})
		await _frames(2)
		f.set_virtual_input({"look_yaw": 0.0})
		await _frames(12)
	await _frames(10)
	var moved := z0 - f.global_position.z
	_check("web_swing_zips_to_wall", moved > 4.0, {"moved_toward_wall_m": snappedf(moved, 0.1)})
	f.queue_free()
	wall.queue_free()


## The nuke (earned with 2 KOs): KOs everyone around the impact point, never the caster.
func _test_nuke() -> void:
	var c: Fighter = FIGHTER.instantiate()
	c.setup(CharacterDef.load_by_id(&"santa"), 1)
	add_child(c)
	c.global_position = Vector3(150.0, 0.0, 0.0)
	var victims: Array[Fighter] = []
	for k in 3:
		var v := _fighter(Vector3(150.0 + (k - 1) * 6.0, 0.0, -50.0))
		victims.append(v)
	await _frames(5)
	c.nuke_ready = true
	c.set_virtual_input({"nuke": true, "aim_point": Vector3(150.0, 0.0, -50.0)})
	await _frames(3)
	c.set_virtual_input({})
	await _frames(200)  # bomb falls ~1.7 s
	var kos := victims.filter(func(v: Fighter) -> bool: return v.ko).size()
	_check("nuke_kos_everyone_but_caster", kos == 3 and not c.ko and not c.nuke_ready, {"kos": kos, "caster_ko": c.ko})
	for v in victims:
		v.queue_free()
	c.queue_free()


## Vehicles: a helicopter climbs with Space; a tank's cannon (LMB) hits a target ahead.
func _test_vehicles() -> void:
	var h := _fighter(Vector3(-150.0, 0.0, 0.0))
	await _frames(5)
	h.set_vehicle("heli", -1)
	h.set_virtual_input({"jump": true})
	await _frames(90)
	var alt := h.global_position.y
	h.queue_free()
	var t := _fighter(Vector3(-150.0, 0.0, 60.0))
	var v := _fighter(Vector3(-150.0, 0.0, 46.0))
	await _frames(5)
	t.set_vehicle("tank", -1)
	t.set_virtual_input({"basic": true, "aim_point": v.global_position + Vector3.UP})
	await _frames(4)
	t.set_virtual_input({})
	await _frames(60)
	_check("vehicles_heli_climbs_tank_cannon_hits", alt > 6.0 and v.hp < v.def.max_hp,
		{"heli_alt": snappedf(alt, 0.1), "victim_hp": v.hp})
	t.queue_free()
	v.queue_free()


## Team mode: a teammate's punch does nothing; an enemy's punch lands.
func _test_no_friendly_fire() -> void:
	var a := _fighter(Vector3(-100.0, 0.0, -100.0), true)
	var ally := _fighter(Vector3(-100.0, 0.0, -101.6))
	await _frames(5)
	a.team = 0
	ally.team = 0
	a.set_virtual_input({"basic": true, "aim_point": ally.global_position})
	await _frames(6)
	a.set_virtual_input({})
	await _frames(30)
	var ally_hp := ally.hp
	ally.team = 1
	await _frames(70)  # cooldown 1 s
	a.set_virtual_input({"basic": true, "aim_point": ally.global_position})
	await _frames(6)
	a.set_virtual_input({})
	await _frames(30)
	_check("no_friendly_fire", is_equal_approx(ally_hp, ally.def.max_hp) and ally.hp < ally.def.max_hp,
		{"hp_after_teammate_hit": ally_hp, "hp_after_enemy_hit": ally.hp})
	a.queue_free()
	ally.queue_free()


func _test_cast_hit_cooldown() -> void:
	var a := _fighter(Vector3(60, 0, 0), true)
	var v := _fighter(Vector3(60, 0, -1.6))
	await _frames(5)
	var casts := [0]
	a.ability_cast.connect(func(_s: int) -> void: casts[0] += 1)
	a.set_virtual_input({"basic": true, "aim_point": v.global_position})
	await _frames(40)  # held for 0.66 s: cooldown 1 s must allow only one cast
	a.set_virtual_input({})
	await _frames(20)
	var knock := Vector2(v.velocity.x, v.velocity.z).length() + v.global_position.distance_to(Vector3(60, 0, -1.6))
	_check("cast_hits_victim", v.hp < v.def.max_hp and v.percent > 0.0 and knock > 1.0,
		{"hp": v.hp, "percent": v.percent, "moved_or_vel": snappedf(knock, 0.1)})
	_check("cooldown_blocks_spam", casts[0] == 1, {"casts": casts[0]})
	a.queue_free()
	v.queue_free()


func _test_ko() -> void:
	var a := _fighter(Vector3(80, 0, 0), true)
	var v := _fighter(Vector3(80, 0, -1.6))
	v.hp = 50.0
	await _frames(5)
	var kos := [0]
	v.knocked_out.connect(func(_by: int) -> void: kos[0] += 1)
	a.set_virtual_input({"basic": true, "aim_point": v.global_position})
	await _frames(20)
	a.set_virtual_input({})
	await _frames(5)
	_check("ko_at_zero_hp", v.ko and kos[0] == 1, {"ko": v.ko, "signals": kos[0]})
	a.queue_free()
	v.queue_free()
