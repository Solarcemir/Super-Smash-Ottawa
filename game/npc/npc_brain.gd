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
## Stay where the players are (free-roaming NPCs only): fights happen on screen, not across the city.
var follow_radius := 35.0        ## wander around the nearest player within this
var leash_players := 70.0        ## farther than this from every player: walk back toward them
var calm_range := 90.0           ## farther than this from every player: no fighting (nobody would see it)
var teleport_range := 200.0      ## farther than this: reappear off-camera ~40 m from a player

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
		_anchor = _nearest_player(me)
		if _anchor and home == Vector3.INF and _anchor.global_position.distance_to(me) > teleport_range:
			_reappear_near(_anchor)
			me = fighter.global_position
		_pick_target(me)
		_think_vehicle(me)
		var far := _anchor != null and home == Vector3.INF and _anchor.global_position.distance_to(me) > leash_players
		if far:
			_wander = _anchor.global_position  # catch up with the players
		elif _target == null and (_wander == Vector3.INF or _flat(_wander - me).length() < 4.0):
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
	if fighter.vehicle == "heli" or fighter.vehicle == "plane":  # hold altitude ~10-22 m above the target/ground
		var ref_y := _target.global_position.y if _target and is_instance_valid(_target) else me.y - 15.0
		inp["jump"] = me.y < ref_y + 10.0
		inp["dash"] = me.y > ref_y + 22.0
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
	if fighter.vehicle != "":  # vehicle guns reach far
		inp["move"] = Vector2(0.3 * _strafe, -1.0 if d > 25.0 else 0.0)
		inp["basic"] = d < 70.0
		inp["power"] = d < 45.0
		return inp
	inp["basic"] = d < 2.7
	inp["power"] = d < 15.0 and randf() < 0.08
	inp["ultimate"] = d < 9.0 and (fighter.hp < fighter.def.max_hp * 0.7 or randf() < 0.01)
	inp["dash"] = d > 4.0 and d < 9.0 and randf() < 0.02
	inp["skill4"] = d < 12.0 and randf() < 0.04
	inp["skill5"] = d < 20.0 and randf() < 0.05
	inp["nuke"] = (fighter.nuke_ready or fighter.nuke_cheat) and d > 30.0 and d < 100.0
	return inp


var _anchor: Fighter  ## nearest human player (refreshed every think)


var _pad_goal := -1


## Now and then walk to a free vehicle nearby and get in (host only, like everything in the brain).
func _think_vehicle(me: Vector3) -> void:
	var s := get_node_or_null("/root/Session")
	if s == null or not s.has_method("free_pad_near") or fighter.vehicle != "" or home != Vector3.INF:
		_pad_goal = -1
		return
	# Only one NPC per team (one in free-for-all) ever rides, and not before the first minute.
	var claims: Dictionary = s.get("npc_riders")
	var claim := str(claims.get(fighter.team, ""))
	if float(s.get("match_elapsed")) < 60.0 or (claim != "" and claim != String(fighter.name)):
		_pad_goal = -1
		return
	if _pad_goal < 0:
		if randf() < 0.03:
			_pad_goal = int(s.call("free_pad_near", me, 60.0))
			if _pad_goal >= 0:
				claims[fighter.team] = String(fighter.name)
		return
	var pads: Array = s.get("pads")
	if _pad_goal >= pads.size() or str((pads[_pad_goal] as Dictionary)["rider"]) != "":
		_pad_goal = -1
		return
	var pn := (pads[_pad_goal] as Dictionary)["node"] as Node3D
	if pn.global_position.distance_to(me) < 6.0:
		s.call("_host_vehicle", fighter, _pad_goal)
		_pad_goal = -1
	else:
		_target = null
		_wander = pn.global_position


func _nearest_player(me: Vector3) -> Fighter:
	var best: Fighter = null
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f and not f.is_npc and not f.ko and (best == null or f.global_position.distance_to(me) < best.global_position.distance_to(me)):
			best = f
	return best


## Teleport (host owns NPC movement; remote copies snap on jumps > 8 m) behind/beside the player, on the ground.
func _reappear_near(p: Fighter) -> void:
	var back := p.global_basis.z  # behind the player's facing = usually off-camera
	var dir := (back + p.global_basis.x * randf_range(-1.0, 1.0)).normalized()
	var spot := p.global_position + dir * randf_range(35.0, 45.0)
	var hit := fighter.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 80.0, spot + Vector3.DOWN * 80.0, 1))
	if hit:
		spot = (hit.position as Vector3) + Vector3.UP * 0.3
	fighter.global_position = spot
	fighter.velocity = Vector3.ZERO
	fighter.reset_physics_interpolation()
	_wander = Vector3.INF
	_target = null


func _pick_target(me: Vector3) -> void:
	# Far from every player: no fights (saves the CPU/GPU of effects nobody sees).
	if home == Vector3.INF and _anchor and _anchor.global_position.distance_to(me) > calm_range:
		_target = null
		return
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
		if f == null or f == fighter or f.ko or f.has_status("invisible") or not _in_leash(f) or fighter.is_ally(f):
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
	if home == Vector3.INF and _anchor:  # roam around the nearest player
		var a0 := randf() * TAU
		var c0 := _anchor.global_position + Vector3(cos(a0), 0.0, sin(a0)) * randf_range(10.0, follow_radius)
		if bounds.size == Vector2.ZERO or bounds.grow(-15.0).has_point(Vector2(c0.x, c0.z)):
			return c0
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
