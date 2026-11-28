extends Node3D
## Every roster character: model + 3 abilities load, and each ability cast at a target standing in front
## does what it should (damage, or the expected status). Offline, flat ground, all casts at once.
## Run: bash tools/godot.sh run res://fighters/core/test/roster_tests.tscn --resolution 960x540
## Optional user args: -- --only=<id> --slot=<0|1|2> --shot-cam  (frame one cast for a screenshot)

const FIGHTER := preload("res://fighters/core/fighter.tscn")
const IDS: Array[String] = ["santa", "grinch", "tungtung", "rudolph", "frosty", "spiderman", "cena", "trump", "kim",
	"carney", "jensen", "dummy"]
## Abilities that are not supposed to damage a target standing in front (they move or buff the caster).
const NO_DAMAGE_OK: Array[String] = ["cena_cantsee", "kim_rocket", "carney_counter", "grinch_heart"]

var results: Array[Dictionary] = []


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "true"
	_build_world()
	await _frames(3)
	var pairs: Array[Dictionary] = []
	var i := 0
	for id in IDS:
		if args.has("only") and str(args["only"]) != id:
			continue
		var def := CharacterDef.load_by_id(StringName(id))
		var ok_model := def.model_scene != null and def.portrait != null
		_check("%s_loads" % id, ok_model and def.abilities.size() >= 3,
			{"model": def.model_scene != null, "portrait": def.portrait != null, "abilities": def.abilities.size()})
		for slot in def.abilities.size():
			if args.has("slot") and int(args["slot"]) != slot:
				continue
			var base := Vector3(float(i % 8) * 60.0 - 240.0, 0.0, float(i / 8) * 60.0 - 240.0)  # 8 x 8 grid on the 700 m ground
			i += 1
			var a := _fighter(CharacterDef.load_by_id(StringName(id)), base)
			var v := _fighter(CharacterDef.new(), base + Vector3(0, 0, -1.9 if slot == 0 else -2.6))  # melee range for basics
			pairs.append({"id": id, "slot": slot, "a": a, "v": v, "ab": String(def.abilities[slot].id) if def.abilities.size() > slot else "?"})
	if args.has("shot-cam") and not pairs.is_empty():
		var cam := Camera3D.new()
		add_child(cam)
		var p0: Fighter = pairs[0]["a"]
		cam.global_position = p0.global_position + Vector3(7.0, 4.5, 6.0)
		cam.look_at(p0.global_position + Vector3(0, 1.2, -3.0))
		cam.current = true
	await _frames(5)
	for p in pairs:
		var a: Fighter = p["a"]
		var v: Fighter = p["v"]
		var key: String = Fighter.SLOT_KEYS[int(p["slot"])]
		a.set_virtual_input({key: true, "aim_point": v.global_position + Vector3.UP})
	await _frames(6)
	for p in pairs:
		(p["a"] as Fighter).set_virtual_input({})
	await _frames(420)  # ultimates run up to 6 s
	for p in pairs:
		var v: Fighter = p["v"]
		var dealt := v.def.max_hp - v.hp if not v.ko else v.def.max_hp
		var ab: String = p["ab"]
		var statuses := ",".join(PackedStringArray(v.statuses.keys()))
		_check("%s" % ab, dealt > 0.0 or ab in NO_DAMAGE_OK,
			{"damage": snappedf(dealt, 0.1), "percent": snappedf(v.percent, 0.1), "victim_statuses": statuses})
	var ok := results.all(func(r: Dictionary) -> bool: return r.pass)
	print("[roster-tests] %s (%d checks)" % ["ALL PASS" if ok else "FAILURES", results.size()])
	if not args.has("shot-cam"):
		get_tree().quit(0 if ok else 1)


func _check(test_name: String, passed: bool, info: Dictionary) -> void:
	results.append({"name": test_name, "pass": passed, "info": info})
	print("[roster-tests] %s %s %s" % ["PASS" if passed else "FAIL", test_name, info])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _fighter(def: CharacterDef, at: Vector3) -> Fighter:
	var f: Fighter = FIGHTER.instantiate()
	f.setup(def, 1)
	add_child(f)
	f.global_position = at
	f.reset_physics_interpolation()
	return f


func _build_world() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(700.0, 1.0, 700.0)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(700.0, 700.0)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.88, 0.95)
	mi.material_override = mat
	ground.add_child(mi)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.6, 0.85)
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.environment.ambient_light_energy = 0.8
	env.environment.glow_enabled = true
	add_child(env)
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, 120.0, 260.0)
	add_child(cam)
	cam.look_at(Vector3.ZERO)
