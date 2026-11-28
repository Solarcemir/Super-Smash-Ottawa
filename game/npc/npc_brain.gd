class_name NpcBrain
extends Node
## Drives one NPC fighter through set_virtual_input(), exactly like a player would (docs/ROSTER.md
## "NPC fights"). Runs on the host only (NPC fighters are host-owned; their state streams to everyone).
## - Wanders the city; fights the nearest fighter it can see: other NPCs within `aggro_range`, players only
##   when they come close (`player_range`) or hit it first.
## - Guard mode (Carney at Parliament): `home` + `leash` — fights near home and walks back after.
## - Super-jumps over whatever blocks it; stays inside `bounds`.
## Owner: Part B (first version written by Part A's Claude while B was offline; edit freely).

var fighter: Fighter
var home := Vector3.INF          ## guard point; INF = free roaming
var leash := 45.0
var aggro_range := 30.0          ## other NPCs
var player_range := 14.0         ## players (unless they hit us first)
var hates: Array[String] = []    ## character ids to pick first (Carney -> trump)
var bounds := Rect2()            ## map rectangle (x, z); empty = no limit

var _target: Fighter
var _wander := Vector3.INF
var _think := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _jump_t := 0.0
var _strafe := 1.0
var _strafe_t := 0.0


func _physics_process(dt: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		queue_free()
		return
	if fighter.ko:
		fighter.set_virtual_input({})
		_target = null
		return
	var me := fighter.global_position
	_think -= dt
	if _think <= 0.0:
		_think = 0.25 + randf() * 0.15
		_pick_target(me)
		if _target == null and (_wander == Vector3.INF or _flat(_wander - me).length() < 4.0):
			_wander = _random_point(me)
		# Stuck (wall, building): super-jump and try another way.
		if _flat(me - _last_pos).length() < 0.6:
			_stuck_t += 0.3
		else:
			_stuck_t = 0.0
		_last_pos = me
		if _stuck_t > 0.9:
			_jump_t = 0.15
			_stuck_t = 0.0
			if _target == null:
				_wander = _random_point(me)
	_strafe_t -= dt
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(0.8, 2.0)
		_strafe = -_strafe
	_jump_t -= dt
	var inp := {}
	if _target and is_instance_valid(_target) and not _target.ko:
		inp = _fight(me)
	else:
		_target = null
		var goal := home if home != Vector3.INF and me.distance_to(home) > 8.0 else _wander
		var to := _flat(goal - me)
		if to.length() > 2.0:
			inp = {"move": Vector2(0.0, -1.0), "look_yaw": atan2(-to.x, -to.z)}
		else:
			inp = {"move": Vector2.ZERO, "look_yaw": fighter.rotation.y}
	inp["jump"] = _jump_t > 0.0
	fighter.set_virtual_input(inp)


func _fight(me: Vector3) -> Dictionary:
	var to := _target.global_position - me
	var flat := _flat(to)
	var d := flat.length()
	var inp := {"look_yaw": atan2(-flat.x, -flat.z), "aim_point": _target.global_position + Vector3.UP}
	if d > 2.2:
		inp["move"] = Vector2(0.25 * _strafe, -1.0)
	else:
		inp["move"] = Vector2(0.7 * _strafe, 0.2)  # circle the target at punching range
	if to.y > 3.0 and d < 12.0:
		_jump_t = maxf(_jump_t, 0.12)  # target on a roof: super jump after it
	inp["basic"] = d < 2.7
	inp["power"] = d < 15.0 and randf() < 0.08
	inp["ultimate"] = d < 9.0 and (fighter.hp < fighter.def.max_hp * 0.7 or randf() < 0.01)
	inp["dash"] = d > 4.0 and d < 9.0 and randf() < 0.02
	return inp


func _pick_target(me: Vector3) -> void:
	# Revenge first: whoever hit us in the last 4 s.
	if fighter.last_hit_by != "" and Time.get_ticks_msec() - fighter.last_hit_ms < 4000:
		var att := fighter.get_parent().get_node_or_null(NodePath(fighter.last_hit_by)) as Fighter
		if att and not att.ko and att.global_position.distance_to(me) < 45.0 and _in_leash(att):
			_target = att
			return
	var best: Fighter = null
	var best_score := INF
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f == null or f == fighter or f.ko or f.has_status("invisible") or not _in_leash(f):
			continue
		var d := f.global_position.distance_to(me)
		var reach := aggro_range if f.is_npc else player_range
		if d > reach:
			continue
		var score := d * (0.4 if String(f.def.id) in hates else 1.0)
		if score < best_score:
			best_score = score
			best = f
	# Keep the current target unless the new one is clearly better (no flip-flopping).
	if _target and is_instance_valid(_target) and not _target.ko and best != _target and _in_leash(_target):
		var cur := _target.global_position.distance_to(me)
		if cur < aggro_range and (best == null or cur < best_score * 1.5):
			return
	_target = best


func _in_leash(f: Fighter) -> bool:
	return home == Vector3.INF or f.global_position.distance_to(home) < leash


func _random_point(me: Vector3) -> Vector3:
	if home != Vector3.INF:
		var a := randf() * TAU
		return home + Vector3(cos(a), 0.0, sin(a)) * randf_range(4.0, leash * 0.4)
	for i in 8:
		var a := randf() * TAU
		var p := me + Vector3(cos(a), 0.0, sin(a)) * randf_range(25.0, 70.0)
		if bounds.size == Vector2.ZERO or bounds.grow(-25.0).has_point(Vector2(p.x, p.z)):
			return p
	var c := bounds.get_center() if bounds.size != Vector2.ZERO else Vector2(me.x, me.z)
	return Vector3(c.x, me.y, c.y)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
