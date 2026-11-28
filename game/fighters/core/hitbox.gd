class_name Hitbox
extends Area3D
## Attack volume (physics layer 7) that detects fighter bodies (layer 3 player, 5 npc).
## Only the host applies hits; clients just see the visuals. Each fighter is hit once per Hitbox.

const LAYER_ATTACK := 1 << 6
const AREA_SCALE := 1.3  ## jam tuning: every ability reaches 30% further (Hitbox.area, make_hitbox, projectiles)
const MASK_FIGHTERS := (1 << 2) | (1 << 4)

var owner_fighter: Fighter
var ability: AbilityDef
var knock_dir := Vector3.ZERO
var extra: Dictionary = {}       ## copied into HitInfo.extra (statuses etc.)
var damage_mult := 1.0
var pull := false                ## knockback toward the owner instead of away (web yank)
var rehit_interval := 0.0        ## > 0: the same fighter can be hit again after this many seconds
var _hit: Dictionary = {}


## Area hit (explosions, domes, stomps) that doesn't depend on the effect node staying alive:
## a sphere Hitbox under `parent` at `pos`, active for `active` seconds, then freed.
static func area(parent: Node, pos: Vector3, radius: float, p_owner: Fighter, p_ability: AbilityDef,
		p_extra := {}, active := 0.15, p_knock_dir := Vector3.ZERO) -> Hitbox:
	radius *= AREA_SCALE
	var hb := Hitbox.new()
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	cs.shape = sphere
	hb.add_child(cs)
	hb.setup(p_owner if is_instance_valid(p_owner) else null, p_ability, p_knock_dir)
	hb.extra = p_extra
	parent.add_child(hb)
	hb.global_position = pos
	parent.get_tree().create_timer(active).timeout.connect(hb.disable)
	parent.get_tree().create_timer(active + 0.2).timeout.connect(hb.queue_free)
	return hb


## Shared by Hitbox and Projectile: HitInfo for `victim` hit at `from` by `owner`'s ability.
static func build_info(p_owner: Fighter, p_ability: AbilityDef, victim: Fighter, from: Vector3,
		p_knock_dir := Vector3.ZERO, p_extra := {}, p_mult := 1.0, p_pull := false) -> HitInfo:
	var info := HitInfo.new()
	info.attacker_peer = p_owner.peer_id if p_owner else 0
	info.attacker_name = String(p_owner.name) if p_owner else ""
	if p_ability:
		info.ability_id = p_ability.id
		info.damage = p_ability.damage * p_mult
		info.stun = p_ability.stun
	var dir := p_knock_dir
	if p_pull and p_owner:
		dir = p_owner.global_position - victim.global_position
		dir.y = 0.0
		dir = dir.normalized() + Vector3.UP * 0.3
	elif dir.length() < 0.01:
		dir = victim.global_position - from
		dir.y = 0.0
		dir = dir.normalized() + Vector3.UP * 0.35
	info.knockback = dir.normalized() * (p_ability.knockback if p_ability else 10.0)
	info.extra = p_extra.duplicate(true)
	return info


func setup(p_owner: Fighter, p_ability: AbilityDef, p_knock_dir := Vector3.ZERO) -> void:
	owner_fighter = p_owner
	ability = p_ability
	knock_dir = p_knock_dir


func _ready() -> void:
	collision_layer = LAYER_ATTACK
	collision_mask = MASK_FIGHTERS
	monitorable = false
	body_entered.connect(_on_body_entered)


func disable() -> void:
	set_deferred("monitoring", false)


func _on_body_entered(body: Node3D) -> void:
	if not multiplayer.is_server():
		return
	if not (body is Fighter) or body == owner_fighter:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _hit.has(body) and (rehit_interval <= 0.0 or now - float(_hit[body]) < rehit_interval):
		return
	_hit[body] = now
	var victim := body as Fighter
	victim.apply_hit(build_info(owner_fighter, ability, victim, global_position, knock_dir, extra, damage_mult, pull))


## Multi-hit volumes (rehit_interval > 0): re-check bodies that stay inside.
func _physics_process(_dt: float) -> void:
	if rehit_interval <= 0.0 or not monitoring or not multiplayer.is_server():
		return
	for b in get_overlapping_bodies():
		_on_body_entered(b)
