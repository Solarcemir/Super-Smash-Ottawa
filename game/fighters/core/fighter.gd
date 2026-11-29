class_name Fighter
extends CharacterBody3D
## Shared fighter body for players and NPCs (docs/ARCHITECTURE.md). Driven ONLY through
## set_virtual_input(): PlayerController for the local player, AIController for NPCs, tests directly.
## Movement is simulated by the owning peer (multiplayer authority); hp/percent/KOs by the host.
## Casting: owner -> _request_cast (host validates) -> _do_cast on every peer spawns the effect scene.

signal damaged(amount: float, info: HitInfo)
signal knocked_out(by_peer: int)
signal ability_cast(slot: int)

const GRAVITY := 30.0
const GLIDE_FALL_SPEED := 4.0
const DASH_SPEED := 24.0
const DASH_TIME := 0.18
const DASH_COOLDOWN := 0.7
const STEP_HEIGHT := 0.45
const GROUND_ACCEL := 70.0
const AIR_ACCEL := 28.0
const TURN_RATE := 14.0
const PERCENT_PER_DAMAGE := 0.2   ## 50 damage -> +10 %
const SLOT_KEYS: Array[String] = ["basic", "power", "ultimate", "skill4", "skill5", "nuke"]
const SLOTS := 6
const NUKE_SLOT := 5  ## earned with 2 KOs (session grants it); see fighters/core/nuke/
const LAYER_PLAYER := 1 << 2
const LAYER_NPC := 1 << 4
const MOVE_MASK := (1 << 0) | (1 << 1) | (1 << 3) | (1 << 8)  ## world_static, world_dynamic, vehicle, boundary

var def: CharacterDef
var peer_id := 1          ## owning peer (NPCs: 1 = host)
var is_npc := false
var hp := 1000.0
var percent := 0.0
var invulnerable := false
var stun_left := 0.0
var ko := false
var hitstop_left := 0.0       ## brief freeze on hits (attacker and victim) for impact feel
var last_hit_by := ""         ## node name of the last fighter that hit us (KO credit for falls)
var last_hit_ms := 0
var _protect_left := 0.0      ## spawn protection
## Status effects (seconds left), applied on every peer from HitInfo.extra or by the fighter's own
## ability effects: slow, stuck, freeze, mark, blind, zap, reflect, giant, invisible, tariff.
var statuses: Dictionary = {}
var _borrowed_power: AbilityDef  ## Grinch's "Stole Your Christmas": next Power cast uses this
var _ice: MeshInstance3D


func has_status(s: String) -> bool:
	return float(statuses.get(s, 0.0)) > 0.0


func add_status(s: String, seconds: float) -> void:
	statuses[s] = maxf(float(statuses.get(s, 0.0)), seconds)


func ability_for(slot: int) -> AbilityDef:
	if slot == NUKE_SLOT:
		return Nuke.ability()
	if vehicle != "":
		return VehicleKit.weapon(vehicle, slot) if slot <= 1 else null  # LMB / Q fire the vehicle's guns
	if slot == AbilityDef.Slot.POWER and _borrowed_power:
		return _borrowed_power
	return def.abilities[slot] if def.abilities.size() > slot else null


## Grinch steal: the next Power cast is the stolen one, available right now.
func borrow_power(ab: AbilityDef) -> void:
	_borrowed_power = ab
	_cooldowns[AbilityDef.Slot.POWER] = 0.0


var _force_vel := Vector3.ZERO
var _force_left := 0.0


## Ability-driven movement (lunges, charges, web zips). Only the owner simulates movement, so this is a
## no-op on other peers; effects call it on every peer and the owner applies it.
func force_move(vel: Vector3, seconds: float) -> void:
	if not is_local():
		return
	_force_vel = vel
	_force_left = seconds
	if absf(vel.y) > 0.01:
		velocity.y = vel.y


## Trump's Tariff Storm: cooldowns 25% longer while "tariff" lasts.
func _cooldown_mult() -> float:
	return 1.25 if has_status("tariff") else 1.0


func _move_mult() -> float:
	if has_status("freeze"):
		return 0.0
	var m := 1.0
	if has_status("slow"):
		m *= 0.5
	if has_status("stuck"):
		m *= 0.25
	return m


func _tick_statuses(dt: float) -> void:
	for s in statuses.keys():
		statuses[s] = float(statuses[s]) - dt
		if float(statuses[s]) <= 0.0:
			statuses.erase(s)
	# Visible state: ice block while frozen, giant scale, invisibility for other players.
	var frozen := has_status("freeze")
	if frozen and _ice == null:
		_ice = MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1, 2.1, 1.1)
		_ice.mesh = box
		_ice.position.y = 1.0
		_ice.material_override = Fx.glow_material(Color(0.5, 0.85, 1.0, 0.45), 1.2)
		add_child(_ice)
		Fx.burst(get_parent(), global_position + Vector3.UP, Color(0.7, 0.9, 1.0), 25, 5.0, 0.3, 0.5)
	elif not frozen and _ice != null:
		Fx.burst(get_parent(), global_position + Vector3.UP, Color(0.75, 0.95, 1.0), 45, 9.0, 0.35, 0.6, -10.0)
		_ice.queue_free()
		_ice = null
	var target_scale := 2.6 if has_status("giant") else 1.0
	visual.scale = visual.scale.lerp(Vector3.ONE * target_scale, clampf(dt * 6.0, 0.0, 1.0))
	if vehicle != "" and not VehicleKit.is_mount(vehicle):
		visual.visible = false  # inside a tank / heli / plane
	elif not is_local():
		visual.visible = not has_status("invisible")
	if has_status("zap") and randf() < dt * 8.0:
		Fx.burst(get_parent(), global_position + Vector3(randf_range(-0.4, 0.4), randf_range(0.4, 1.8), randf_range(-0.4, 0.4)),
			Color(0.5, 0.8, 1.0), 10, 7.0, 0.2, 0.18, 0.0)

## Jam tuning (2026-11-28): bigger fighters (easier to hit), lower first jump, higher air jump.
const SIZE := 1.25
const JUMP_SCALE := 0.68       ## first jump ~10 m (was ~21 m)
const AIR_JUMP_MULT := 0.95    ## air jump ~19 m: higher than the first one
const HITSTOP_VICTIM := 0.08
const MAX_KNOCKBACK := 45.0  ## m/s; Smash-style scaling, capped so a city block is the worst launch
const SPAWN_PROTECT := 1.5
const KO_CREDIT_MS := 6000

## Replicated by the owner, read by remote copies (see net sync in modes/session.gd).
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_vel := Vector3.ZERO

var _input: Dictionary = {}
var _air_jumps_left := 0
var _jump_prev := false
var _dash_left := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector3.ZERO
var _cooldowns: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var nuke_ready := false
var nuke_cheat := false
var team := -1  ## -1 = free for all; 0 red / 1 blue in team mode (host assigns, session._rpc_team)  ## "Merry Xmas!" in chat: unlimited nukes, 1 s apart
var _cast_lock := 0.0

@onready var visual: Node3D = $Visual


func _ready() -> void:
	add_to_group("fighter")
	for c in get_children():  # bigger body = bigger hurtbox (shape duplicated: the scene resource is shared)
		var cs := c as CollisionShape3D
		if cs and cs.shape is CapsuleShape3D:
			var cap := (cs.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
			cap.radius *= SIZE * 1.15
			cap.height *= SIZE
			cs.shape = cap
			cs.position.y *= SIZE
	floor_snap_length = 0.45
	floor_max_angle = deg_to_rad(50.0)
	collision_mask = MOVE_MASK
	if def == null:
		setup(CharacterDef.new(), peer_id)
	net_pos = global_position


## Call before or right after adding to the tree.
func setup(p_def: CharacterDef, p_peer: int, p_npc := false) -> void:
	def = p_def
	peer_id = p_peer
	is_npc = p_npc
	hp = def.max_hp
	percent = 0.0
	ko = false
	_air_jumps_left = def.air_jumps
	collision_layer = LAYER_NPC if is_npc else LAYER_PLAYER
	set_multiplayer_authority(1 if is_npc else peer_id)
	_auth_cache = -1
	if is_node_ready():
		_build_visual()
	elif not ready.is_connected(_build_visual):
		ready.connect(_build_visual, CONNECT_ONE_SHOT)


func set_virtual_input(input: Dictionary) -> void:
	_input = input


var _auth_cache := -1


## True if this peer simulates this fighter (its owner; NPCs: the host). Cached: authority never changes
## after setup, and asking the network every frame errors once a connection has closed.
func is_local() -> bool:
	if _auth_cache < 0:
		_auth_cache = 1 if is_multiplayer_authority() else 0
	return _auth_cache == 1


func cooldown_left(slot: int) -> float:
	return maxf(_cooldowns[slot], 0.0)


func can_cast(slot: int) -> bool:
	return not ko and ability_for(slot) != null and not has_status("freeze") \
		and _cooldowns[slot] <= 0.0 and _cast_lock <= 0.0 and stun_left <= 0.0 and (slot != NUKE_SLOT or nuke_ready or nuke_cheat)


var respawn_delay := 3.0     ## shown by the HUD while KO'd (the mode sets the real delay)
var _ko_ms := 0
var _was_on_floor := true
var _last_vy := 0.0


func _player_name() -> String:
	if is_npc:
		return def.display_name
	var p: Dictionary = Net.players.get(peer_id, {})
	return str(p.get("name", Net.local_name))


## 3D one-shot that follows this fighter (in the fighters' world; see Fx.sound for fixed positions).
func sfx(id: StringName, volume_db := 0.0) -> void:
	Sfx.play_attached(id, self, volume_db, 0.08)


func get_telemetry() -> Dictionary:
	var cds: Array[float] = []
	var cd_max: Array[float] = []
	for i in 3:
		cds.append(cooldown_left(i))
		cd_max.append(def.abilities[i].cooldown if def.abilities.size() > i and def.abilities[i] else 0.0)
	return {
		"character_id": def.id, "display_name": def.display_name, "hp": hp, "max_hp": def.max_hp,
		"percent": percent, "cooldowns": cds, "cooldown_max": cd_max, "ko": ko,
		"alive": not ko, "respawn_in": maxf(respawn_delay - float(Time.get_ticks_msec() - _ko_ms) / 1000.0, 0.0) if ko else 0.0,
		"peer_id": peer_id, "player_name": _player_name(),
		"extra_cooldowns": [cooldown_left(3), cooldown_left(4)], "nuke_ready": nuke_ready,
		"speed_ms": Vector3(velocity.x, 0.0, velocity.z).length(),
		# Keys the camera-feed OSD understands (it is hidden in the brawl profile, but keep them valid).
		"alt_m": 0.0, "throttle": 0.0, "flight_time_s": 0.0, "battery_v": 16.0,
	}


# ---------------------------------------------------------------- simulation

func _physics_process(dt: float) -> void:
	for i in SLOTS:
		_cooldowns[i] -= dt
	_cast_lock -= dt
	stun_left -= dt
	_dash_cd -= dt
	_web_cd -= dt
	_tick_statuses(dt)
	if _protect_left > 0.0:
		_protect_left -= dt
		if _protect_left <= 0.0 and _dash_left <= 0.0:
			invulnerable = false
	if not is_local():
		_follow_network(dt)
		return
	if ko:
		return
	if hitstop_left > 0.0:
		hitstop_left -= dt
		return
	var interact := bool(_input.get("interact", false))
	if interact and not _interact_prev:
		var session := get_node_or_null("/root/Session")
		if session and session.has_method("request_vehicle_toggle"):
			session.call("request_vehicle_toggle", self)
	_interact_prev = interact
	if vehicle != "":
		_move_vehicle(dt)
	else:
		_move(dt)
	for slot in SLOTS:
		if bool(_input.get(SLOT_KEYS[slot], false)) and can_cast(slot):
			var aim: Variant = _input.get("aim_point", null)
			_try_cast(slot, aim if aim is Vector3 else global_position - global_basis.z * 30.0)
	net_pos = global_position
	net_yaw = rotation.y
	net_vel = velocity
	if is_online():
		_net_clock += dt
		if _net_clock >= NET_INTERVAL:
			_net_clock = 0.0
			# Only to peers whose session finished loading (otherwise the node doesn't exist there yet).
			var me := multiplayer.get_unique_id()
			for pid in Net.players:
				if pid != me and Net.is_loaded(pid):
					_net_state.rpc_id(pid, global_position, rotation.y, velocity, invulnerable)


const NET_INTERVAL := 1.0 / 30.0
var _net_clock := 0.0


func is_online() -> bool:
	if not multiplayer.has_multiplayer_peer() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Host -> itself + every peer whose session finished loading. A plain .rpc() also reaches peers still
## loading the scene, which then log "node not found".
func _broadcast(method: StringName, args: Array) -> void:
	var targets := _loaded_peers()
	_trusted_local = true  # the local call may run inside a client's RPC: don't let its sender id veto it
	callv(method, args)
	_trusted_local = false
	for pid in targets:
		callv(&"rpc_id", [pid, method] + args)


var _trusted_local := false


## True for the host's own calls (direct or via _broadcast) and for RPCs sent by the host.
func _from_host() -> bool:
	if _trusted_local:
		return true
	var s := multiplayer.get_remote_sender_id()
	return s == 0 or s == 1


## Host: give / take the nuke (2 KOs). Local first (never through an RPC sender check), then the peers.
func set_nuke(on: bool) -> void:
	nuke_ready = on
	_send_loaded(&"_set_nuke", [on])
	if on:
		Fx.text_pop(get_parent(), global_position + Vector3.UP * 3.2, "NUKE READY! (G)", Color(1.0, 0.35, 0.1), 120, 2.0)


func is_ally(other: Fighter) -> bool:
	return other != null and team >= 0 and other.team == team


## Host: the chat cheat. Local first, then the peers (the owner needs it to press G).
func set_nuke_cheat(on: bool) -> void:
	nuke_cheat = on
	_send_loaded(&"_set_nuke_cheat", [on])


@rpc("any_peer", "call_remote", "reliable")
func _set_nuke_cheat(on: bool) -> void:
	if _from_host():
		nuke_cheat = on


@rpc("any_peer", "call_remote", "reliable")
func _set_nuke(on: bool) -> void:
	if not _from_host():
		return
	nuke_ready = on
	if on:
		Fx.text_pop(get_parent(), global_position + Vector3.UP * 3.2, "NUKE READY! (G)", Color(1.0, 0.35, 0.1), 120, 2.0)


## Only the remote part of _broadcast (the caller runs the local side itself).
func _send_loaded(method: StringName, args: Array) -> void:
	for pid in _loaded_peers():
		callv(&"rpc_id", [pid, method] + args)


func _loaded_peers() -> Array[int]:
	var targets: Array[int] = []
	if is_online():
		var me := multiplayer.get_unique_id()
		for pid in Net.players:
			if pid != me and Net.is_loaded(pid):
				targets.append(pid)
	return targets


## Host -> a late joiner: health of a fighter that already exists (hits before they loaded).
func sync_health_to(pid: int) -> void:
	_sync_health.rpc_id(pid, hp, percent, ko)


@rpc("any_peer", "call_remote", "reliable")
func _sync_health(p_hp: float, p_percent: float, p_ko: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	hp = p_hp
	percent = p_percent
	ko = p_ko


## Owner -> everyone else, ~30 Hz. Remote copies ease toward it in _follow_network().
@rpc("authority", "call_remote", "unreliable_ordered")
func _net_state(p: Vector3, y: float, v: Vector3, invuln: bool) -> void:
	net_pos = p
	net_yaw = y
	net_vel = v
	invulnerable = invuln  # dash i-frames simulated by the owner; the host needs them to skip hits


## Owner/AI helpers.
func add_hitstop(t: float) -> void:
	hitstop_left = maxf(hitstop_left, t)


# ---------------------------------------------------------------- vehicles (VehicleKit; session owns the pads)

var vehicle := ""        ## "", "tank", "heli", "plane"
var vehicle_pad := -1
var _vehicle_mesh: Node3D
var _interact_prev := false


## Every peer (session RPC): become / stop being a vehicle.
func set_vehicle(kind: String, pad: int) -> void:
	vehicle = kind
	vehicle_pad = pad
	if _vehicle_mesh:
		_vehicle_mesh.queue_free()
		_vehicle_mesh = null
	visual.visible = kind == "" or VehicleKit.is_mount(kind)  # dinosaurs: you ride on top
	visual.position = VehicleKit.saddle(kind)
	if kind != "":
		_vehicle_mesh = VehicleKit.build(kind)
		add_child(_vehicle_mesh)
		velocity = Vector3.ZERO
	Fx.burst(get_parent(), global_position + Vector3.UP, def.aura_color, 30, 8.0, 0.4, 0.4, -4.0)
	sfx(&"respawn" if kind == "" else &"rocket_loop", -4.0)


func _move_vehicle(dt: float) -> void:
	var move: Variant = _input.get("move", Vector2.ZERO)
	var mv: Vector2 = move if move is Vector2 else Vector2.ZERO
	var yaw := float(_input.get("look_yaw", rotation.y))
	var up := bool(_input.get("jump", false))
	var down := bool(_input.get("dash", false))
	var speed: float = (VehicleKit.SPEC[vehicle] as Dictionary)["speed"]
	var wish := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0.0, mv.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	match vehicle:
		"tank", "trex", "bronto":
			if not is_on_floor():
				velocity.y -= GRAVITY * dt
			elif vehicle == "trex" and up:
				velocity.y = 16.0  # the T-rex can jump
			var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(wish * speed * _move_mult(), 30.0 * dt)
			velocity.x = hv.x
			velocity.z = hv.z
			if hv.length() > 0.5:
				rotation.y = lerp_angle(rotation.y, atan2(-hv.x, -hv.z), clampf(3.0 * dt, 0.0, 1.0))
			_step_up(dt)
		"heli", "ptero":
			var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(wish * speed * _move_mult(), 25.0 * dt)
			velocity.x = hv.x
			velocity.z = hv.z
			velocity.y = move_toward(velocity.y, 12.0 if up else (-12.0 if down else 0.0), 30.0 * dt)
			rotation.y = lerp_angle(rotation.y, yaw, clampf(4.0 * dt, 0.0, 1.0))
		"plane":
			var thr := clampf(1.0 - mv.y * 0.45, 0.6, 1.5)  # W faster, S slower
			rotation.y = lerp_angle(rotation.y, yaw, clampf(2.2 * dt, 0.0, 1.0))
			var vy := (16.0 if up else 0.0) - (16.0 if down else 0.0)
			velocity = -global_basis.z * speed * thr * _move_mult() + Vector3.UP * vy
	if global_position.y > 320.0:
		velocity.y = minf(velocity.y, 0.0)
	move_and_slide()


func _move(dt: float) -> void:
	var move: Variant = _input.get("move", Vector2.ZERO)
	var mv: Vector2 = move if move is Vector2 else Vector2.ZERO
	var yaw := float(_input.get("look_yaw", rotation.y))
	var wish := Basis(Vector3.UP, yaw) * Vector3(mv.x, 0.0, mv.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var jump := bool(_input.get("jump", false))
	var on_floor := is_on_floor()

	if on_floor:
		_air_jumps_left = def.air_jumps
		if not _was_on_floor and _last_vy < -10.0:
			sfx(&"land_heavy" if _last_vy < -28.0 else &"land", -4.0)
	else:
		velocity.y -= GRAVITY * dt
		if jump and velocity.y < -GLIDE_FALL_SPEED:
			velocity.y = -GLIDE_FALL_SPEED  # hold jump while falling = glide
	if jump and not _jump_prev and stun_left <= 0.0 and _move_mult() > 0.3:
		if on_floor:
			velocity.y = def.jump_velocity * JUMP_SCALE
			sfx(&"super_jump", -3.0)
		elif _air_jumps_left > 0:
			velocity.y = def.jump_velocity * AIR_JUMP_MULT
			_air_jumps_left -= 1
			sfx(&"air_jump", -3.0)
		elif def.web_swing and _web_cd <= 0.0:
			_web_swing()
	_jump_prev = jump
	_was_on_floor = on_floor
	_last_vy = velocity.y

	if bool(_input.get("dash", false)) and _dash_cd <= 0.0 and _dash_left <= 0.0 and stun_left <= 0.0 and _move_mult() > 0.3:
		_dash_dir = wish.normalized() if wish.length() > 0.1 else -global_basis.z
		_dash_left = DASH_TIME
		_dash_cd = DASH_COOLDOWN
		invulnerable = true
		sfx(&"dash", -2.0)

	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if _dash_left > 0.0:
		hv = _dash_dir * DASH_SPEED
		_dash_left -= dt
		if _dash_left <= 0.0 and _protect_left <= 0.0:
			invulnerable = false
	elif _force_left > 0.0:
		hv = Vector3(_force_vel.x, 0.0, _force_vel.z)
		_force_left -= dt
	elif stun_left > 0.0:
		hv = hv.move_toward(Vector3.ZERO, GROUND_ACCEL * 0.25 * dt)
	else:
		hv = hv.move_toward(wish * def.move_speed * _move_mult(), (GROUND_ACCEL if on_floor else AIR_ACCEL) * dt)
	velocity.x = hv.x
	velocity.z = hv.z

	# Face the movement direction (or the aim while casting).
	var face := hv if _cast_lock <= 0.0 else (Vector3(_aim_cache.x, 0.0, _aim_cache.z) - Vector3(global_position.x, 0.0, global_position.z))
	if face.length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), clampf(TURN_RATE * dt, 0.0, 1.0))

	_step_up(dt)
	move_and_slide()


var _web_cd := 0.0


## Spider-Elf passive: web the nearest facade ahead (aim direction, tilted up) and zip toward it.
func _web_swing() -> void:
	var look := Basis(Vector3.UP, float(_input.get("look_yaw", rotation.y))) * Vector3.FORWARD
	var from := global_position + Vector3.UP * 1.5
	var space := get_world_3d().direct_space_state
	for up: float in [0.6, 0.95, 0.3]:
		var dir := (look + Vector3.UP * up).normalized()
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 45.0, 1))
		if hit:
			var p: Vector3 = hit.position
			var to := p - from
			force_move(to.normalized() * 34.0 + Vector3.UP * 7.0, clampf(to.length() / 34.0, 0.15, 0.7))
			_web_cd = 0.8
			_broadcast(&"_web_fx", [p])
			return


@rpc("authority", "call_local", "unreliable")
func _web_fx(p: Vector3) -> void:
	var hand := global_position + Vector3.UP * 1.5
	Fx.beam(get_parent(), hand, p, Color(0.95, 0.97, 1.0), 0.03, 0.35, 2.0)
	Fx.burst(get_parent(), p, Color(0.95, 0.97, 1.0), 10, 5.0, 0.2, 0.3, -3.0)
	sfx(&"web_shoot", -4.0)


## Curbs and stairs: if the body is blocked by a low vertical edge, lift it up and over.
func _step_up(dt: float) -> void:
	if not is_on_floor():
		return
	var horiz := Vector3(velocity.x, 0.0, velocity.z) * dt
	if horiz.length() < 0.001:
		return
	var col := KinematicCollision3D.new()
	if not test_move(global_transform, horiz, col) or col.get_normal().y > 0.7:
		return
	var up := Vector3.UP * STEP_HEIGHT
	if test_move(global_transform, up):
		return
	if test_move(global_transform.translated(up), horiz):
		return
	global_position += up


func _follow_network(dt: float) -> void:
	# Remote copy: ease toward the owner's replicated state (~30 Hz) and extrapolate with its velocity.
	net_pos += net_vel * dt
	global_position = global_position.lerp(net_pos, clampf(dt * 15.0, 0.0, 1.0))
	if global_position.distance_to(net_pos) > 8.0:
		global_position = net_pos  # teleports / respawns
	rotation.y = lerp_angle(rotation.y, net_yaw, clampf(dt * 15.0, 0.0, 1.0))


# ---------------------------------------------------------------- abilities

var _aim_cache := Vector3.ZERO


func _try_cast(slot: int, aim: Vector3) -> void:
	_cooldowns[slot] = ability_for(slot).cooldown * _cooldown_mult()  # predicted locally; the host re-checks
	_cast_lock = ability_for(slot).cast_time
	_aim_cache = aim
	_request_cast.rpc_id(1, slot, aim)


@rpc("any_peer", "call_local", "reliable")
func _request_cast(slot: int, aim: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != get_multiplayer_authority():
		return  # only the fighter's owner may cast it
	if ko or slot < 0 or slot >= SLOTS or ability_for(slot) == null:
		return
	if slot == NUKE_SLOT:
		if nuke_cheat:
			pass  # Merry Xmas! cheat: the 1 s cooldown is the only limit
		elif not nuke_ready:
			return
		else:
			set_nuke(false)  # one nuke per 2 KOs
	if not aim.is_finite() or aim.distance_to(global_position) > 300.0:
		aim = global_position - global_basis.z * 30.0  # sanitize what a peer sends
	# Run it here directly: calling the _do_cast RPC locally from inside this handler would still carry the
	# client's sender id, fail _do_cast's host-only check, and the cast (effect + hitbox) would never exist
	# on the host -> clients could not hit anyone. Then tell the other loaded peers.
	_cast_now(slot, aim)
	_send_loaded(&"_do_cast", [slot, aim])


@rpc("any_peer", "call_local", "reliable")
func _do_cast(slot: int, aim: Vector3) -> void:
	if not _from_host():
		return  # only the host broadcasts casts
	_cast_now(slot, aim)


func _cast_now(slot: int, aim: Vector3) -> void:
	var ab: AbilityDef = ability_for(slot)
	if ab == null:
		return
	if slot == AbilityDef.Slot.POWER and _borrowed_power:
		_borrowed_power = null  # a stolen power is used once
	_aim_cache = aim
	if not is_local():
		_cooldowns[slot] = ab.cooldown * _cooldown_mult()
	ability_cast.emit(slot)
	if ab.cast_time > 0.0:
		await get_tree().create_timer(ab.cast_time).timeout
	if ab.effect_scene == null or not is_inside_tree():
		return
	var fx: Node = ab.effect_scene.instantiate()
	get_parent().add_child(fx)
	if fx is AbilityEffect:
		var effect := fx as AbilityEffect
		effect.global_position = global_position
		effect.global_rotation = Vector3(0.0, rotation.y, 0.0)
		effect.start(self, ab, aim)


# ---------------------------------------------------------------- damage (host-authoritative)

func apply_hit(info: HitInfo) -> void:
	if not multiplayer.is_server() or ko or invulnerable:
		return
	if team >= 0 and info.attacker_name != "":  # team mode: no friendly fire (attacks, explosions, nukes)
		var att := get_parent().get_node_or_null(NodePath(info.attacker_name)) as Fighter
		if att and att != self and att.team == team:
			return
	_broadcast(&"_receive_hit", [info.to_dict()])


@rpc("any_peer", "call_local", "reliable")
func _receive_hit(d: Dictionary) -> void:
	if not _from_host():
		return
	var info := HitInfo.from_dict(d)
	if vehicle != "":
		info.damage *= 0.5  # vehicle armour
	if has_status("mark"):
		info.damage *= 1.25  # Santa's naughty list
	hp = maxf(hp - info.damage, 0.0)
	percent += info.damage * PERCENT_PER_DAMAGE
	var st: Variant = info.extra.get("status", {})
	if st is Dictionary:
		for s in st:
			add_status(str(s), float(st[s]))
	var attacker: Fighter = null
	if info.attacker_name != "":
		attacker = get_parent().get_node_or_null(NodePath(info.attacker_name)) as Fighter
	if attacker and info.extra.has("heal_attacker"):
		attacker.hp = minf(attacker.hp + float(info.extra["heal_attacker"]), attacker.def.max_hp)
	if info.extra.has("steal_power"):
		_cooldowns[AbilityDef.Slot.POWER] = maxf(_cooldowns[AbilityDef.Slot.POWER], 8.0)
		if attacker and def.abilities.size() > 1:
			attacker.borrow_power(def.abilities[AbilityDef.Slot.POWER])
	sfx(&"hit_light" if info.damage < 45.0 else (&"hit_medium" if info.damage < 80.0 else &"hit_heavy"))
	Fx.hit_spark(get_parent(), global_position + Vector3.UP * 1.1,
		attacker.def.aura_color if attacker else Color(1, 0.9, 0.6), info.damage)
	stun_left = maxf(stun_left, info.stun)
	last_hit_by = info.attacker_name
	last_hit_ms = Time.get_ticks_msec()
	if is_local():
		var kb_scale := (1.0 + percent / 100.0) / maxf(def.weight, 0.1)
		velocity += (info.knockback * kb_scale).limit_length(MAX_KNOCKBACK)
		add_hitstop(HITSTOP_VICTIM)
	damaged.emit(info.damage, info)
	if hp <= 0.0 and not ko:
		ko = true
		_ko_fx()
		knocked_out.emit(info.attacker_peer)


func _ko_fx() -> void:
	_ko_ms = Time.get_ticks_msec()
	Fx.sound(get_parent(), &"ko_star", global_position, 2.0)
	var p := global_position + Vector3.UP
	Fx.explosion(get_parent(), p, def.aura_color, 3.0, Color(1, 1, 0.85))
	Fx.text_pop(get_parent(), p + Vector3.UP * 1.5, "K.O.!", Color(1.0, 0.85, 0.2), 140)


## Name of the fighter that gets KO credit right now ("" if nobody hit us recently).
func ko_credit_name() -> String:
	return last_hit_by if Time.get_ticks_msec() - last_hit_ms <= KO_CREDIT_MS else ""


## Host: KO without a hit (fell out of the world / blast zone). Credit goes to the last attacker.
func force_ko() -> void:
	if multiplayer.is_server() and not ko:
		_broadcast(&"_force_ko", [])


@rpc("any_peer", "call_local", "reliable")
func _force_ko() -> void:
	if not _from_host():
		return
	hp = 0.0
	ko = true
	velocity = Vector3.ZERO
	_ko_fx()
	knocked_out.emit(-1)


## Host: bring a KO'd fighter back (modes decide where/when).
func respawn_at(xform: Transform3D) -> void:
	_broadcast(&"_respawn", [xform])


@rpc("any_peer", "call_local", "reliable")
func _respawn(xform: Transform3D) -> void:
	if not _from_host():
		return
	hp = def.max_hp
	percent = 0.0
	ko = false
	stun_left = 0.0
	last_hit_by = ""
	velocity = Vector3.ZERO
	global_transform = xform
	net_pos = xform.origin
	net_vel = Vector3.ZERO
	invulnerable = true
	_protect_left = SPAWN_PROTECT
	statuses.clear()
	sfx(&"respawn", -2.0)
	_borrowed_power = null
	reset_physics_interpolation()
	Fx.burst(get_parent(), xform.origin + Vector3.UP, def.aura_color, 50, 6.0, 0.4, 0.9, 4.0, 25.0)
	Fx.ring(get_parent(), xform.origin + Vector3.UP * 0.1, def.aura_color, 3.0, 0.5)


# ---------------------------------------------------------------- visuals

func _build_visual() -> void:
	for c in visual.get_children():
		c.queue_free()
	var old_anim := get_node_or_null("Animator")
	if old_anim:
		old_anim.queue_free()
	if def.model_scene:
		var model := def.model_scene.instantiate() as Node3D
		model.rotation.y = deg_to_rad(def.model_yaw)
		model.scale = Vector3.ONE * def.model_scale * SIZE
		visual.add_child(model)
		Toon.apply(model)
		var animator := FighterAnimator.new()
		animator.name = "Animator"
		add_child(animator)
		animator.setup(self, model)
		return
	# Placeholder until the character has a model: capsule in its signature colour + a facing nose.
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.8
	body.mesh = cap
	body.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = def.aura_color
	mat.rim_enabled = true
	mat.rim = 0.6
	mat.emission_enabled = true
	mat.emission = def.aura_color * 0.25
	body.material_override = mat
	visual.add_child(body)
	var nose := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.18, 0.18, 0.35)
	nose.mesh = box
	nose.position = Vector3(0.0, 1.45, -0.4)
	nose.material_override = mat
	visual.add_child(nose)
