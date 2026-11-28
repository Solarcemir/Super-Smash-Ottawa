class_name Hitbox
extends Area3D
## Attack volume (physics layer 7) that detects fighter bodies (layer 3 player, 5 npc).
## Only the host applies hits; clients just see the visuals. Each fighter is hit once per Hitbox.

const LAYER_ATTACK := 1 << 6
const MASK_FIGHTERS := (1 << 2) | (1 << 4)

var owner_fighter: Fighter
var ability: AbilityDef
var knock_dir := Vector3.ZERO
var _hit: Dictionary = {}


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
	if not (body is Fighter) or body == owner_fighter or _hit.has(body):
		return
	_hit[body] = true
	var victim := body as Fighter
	var info := HitInfo.new()
	info.attacker_peer = owner_fighter.peer_id if owner_fighter else 0
	info.attacker_name = String(owner_fighter.name) if owner_fighter else ""
	if ability:
		info.ability_id = ability.id
		info.damage = ability.damage
		info.stun = ability.stun
	var dir := knock_dir
	if dir.length() < 0.01:
		dir = victim.global_position - global_position
		dir.y = 0.0
		dir = dir.normalized() + Vector3.UP * 0.35
	info.knockback = dir.normalized() * (ability.knockback if ability else 10.0)
	victim.apply_hit(info)
