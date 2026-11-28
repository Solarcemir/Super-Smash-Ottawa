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
const SLOT_KEYS: Array[String] = ["basic", "power", "ultimate"]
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
var _cooldowns: Array[float] = [0.0, 0.0, 0.0]
var _cast_lock := 0.0

@onready var visual: Node3D = $Visual


func _ready() -> void:
	add_to_group("fighter")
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
	if is_node_ready():
		_build_visual()
	elif not ready.is_connected(_build_visual):
		ready.connect(_build_visual, CONNECT_ONE_SHOT)


func set_virtual_input(input: Dictionary) -> void:
	_input = input


func cooldown_left(slot: int) -> float:
	return maxf(_cooldowns[slot], 0.0)


func can_cast(slot: int) -> bool:
	return not ko and def.abilities.size() > slot and def.abilities[slot] != null \
		and _cooldowns[slot] <= 0.0 and _cast_lock <= 0.0 and stun_left <= 0.0


func get_telemetry() -> Dictionary:
	var cds: Array[float] = []
	var cd_max: Array[float] = []
	for i in 3:
		cds.append(cooldown_left(i))
		cd_max.append(def.abilities[i].cooldown if def.abilities.size() > i and def.abilities[i] else 0.0)
	return {
		"character_id": def.id, "display_name": def.display_name, "hp": hp, "max_hp": def.max_hp,
		"percent": percent, "cooldowns": cds, "cooldown_max": cd_max, "ko": ko,
		"speed_ms": Vector3(velocity.x, 0.0, velocity.z).length(),
		# Keys the camera-feed OSD understands (it is hidden in the brawl profile, but keep them valid).
		"alt_m": 0.0, "throttle": 0.0, "flight_time_s": 0.0, "battery_v": 16.0,
	}


# ---------------------------------------------------------------- simulation

func _physics_process(dt: float) -> void:
	for i in 3:
		_cooldowns[i] -= dt
	_cast_lock -= dt
	stun_left -= dt
	_dash_cd -= dt
	if _protect_left > 0.0:
		_protect_left -= dt
		if _protect_left <= 0.0 and _dash_left <= 0.0:
			invulnerable = false
	if not is_multiplayer_authority():
		_follow_network(dt)
		return
	if ko:
		return
	if hitstop_left > 0.0:
		hitstop_left -= dt
		return
	_move(dt)
	for slot in 3:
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
	else:
		velocity.y -= GRAVITY * dt
		if jump and velocity.y < -GLIDE_FALL_SPEED:
			velocity.y = -GLIDE_FALL_SPEED  # hold jump while falling = glide
	if jump and not _jump_prev and stun_left <= 0.0:
		if on_floor:
			velocity.y = def.jump_velocity
		elif _air_jumps_left > 0:
			velocity.y = def.jump_velocity * 0.75
			_air_jumps_left -= 1
	_jump_prev = jump

	if bool(_input.get("dash", false)) and _dash_cd <= 0.0 and _dash_left <= 0.0 and stun_left <= 0.0:
		_dash_dir = wish.normalized() if wish.length() > 0.1 else -global_basis.z
		_dash_left = DASH_TIME
		_dash_cd = DASH_COOLDOWN
		invulnerable = true

	var hv := Vector3(velocity.x, 0.0, velocity.z)
	if _dash_left > 0.0:
		hv = _dash_dir * DASH_SPEED
		_dash_left -= dt
		if _dash_left <= 0.0 and _protect_left <= 0.0:
			invulnerable = false
	elif stun_left > 0.0:
		hv = hv.move_toward(Vector3.ZERO, GROUND_ACCEL * 0.25 * dt)
	else:
		hv = hv.move_toward(wish * def.move_speed, (GROUND_ACCEL if on_floor else AIR_ACCEL) * dt)
	velocity.x = hv.x
	velocity.z = hv.z

	# Face the movement direction (or the aim while casting).
	var face := hv if _cast_lock <= 0.0 else (Vector3(_aim_cache.x, 0.0, _aim_cache.z) - Vector3(global_position.x, 0.0, global_position.z))
	if face.length() > 0.5:
		rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), clampf(TURN_RATE * dt, 0.0, 1.0))

	_step_up(dt)
	move_and_slide()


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
	_cooldowns[slot] = def.abilities[slot].cooldown  # predicted locally; the host re-checks
	_cast_lock = def.abilities[slot].cast_time
	_aim_cache = aim
	_request_cast.rpc_id(1, slot, aim)


@rpc("any_peer", "call_local", "reliable")
func _request_cast(slot: int, aim: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != get_multiplayer_authority():
		return  # only the fighter's owner may cast it
	if ko or slot < 0 or slot >= def.abilities.size():
		return
	_do_cast.rpc(slot, aim)


@rpc("any_peer", "call_local", "reliable")
func _do_cast(slot: int, aim: Vector3) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return  # only the host broadcasts casts
	var ab: AbilityDef = def.abilities[slot]
	_aim_cache = aim
	if not is_multiplayer_authority():
		_cooldowns[slot] = ab.cooldown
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
	_receive_hit.rpc(info.to_dict())


@rpc("any_peer", "call_local", "reliable")
func _receive_hit(d: Dictionary) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	var info := HitInfo.from_dict(d)
	hp = maxf(hp - info.damage, 0.0)
	percent += info.damage * PERCENT_PER_DAMAGE
	stun_left = maxf(stun_left, info.stun)
	last_hit_by = info.attacker_name
	last_hit_ms = Time.get_ticks_msec()
	if is_multiplayer_authority():
		var kb_scale := (1.0 + percent / 100.0) / maxf(def.weight, 0.1)
		velocity += (info.knockback * kb_scale).limit_length(MAX_KNOCKBACK)
		add_hitstop(HITSTOP_VICTIM)
	damaged.emit(info.damage, info)
	if hp <= 0.0 and not ko:
		ko = true
		knocked_out.emit(info.attacker_peer)


## Name of the fighter that gets KO credit right now ("" if nobody hit us recently).
func ko_credit_name() -> String:
	return last_hit_by if Time.get_ticks_msec() - last_hit_ms <= KO_CREDIT_MS else ""


## Host: KO without a hit (fell out of the world / blast zone). Credit goes to the last attacker.
func force_ko() -> void:
	if multiplayer.is_server() and not ko:
		_force_ko.rpc()


@rpc("any_peer", "call_local", "reliable")
func _force_ko() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
		return
	hp = 0.0
	ko = true
	velocity = Vector3.ZERO
	knocked_out.emit(-1)


## Host: bring a KO'd fighter back (modes decide where/when).
func respawn_at(xform: Transform3D) -> void:
	_respawn.rpc(xform)


@rpc("any_peer", "call_local", "reliable")
func _respawn(xform: Transform3D) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 0 and sender != 1:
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
	reset_physics_interpolation()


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
		model.scale = Vector3.ONE * def.model_scale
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
