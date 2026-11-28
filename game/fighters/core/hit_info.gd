class_name HitInfo
extends RefCounted
## One hit, built by a Hitbox (host only) and applied with Fighter.apply_hit().

var attacker_peer := 0
var attacker_name := ""   ## attacker Fighter node name (unique per fighter, incl. NPCs) — KO credit
var ability_id: StringName
var damage := 0.0
var knockback := Vector3.ZERO  ## direction * strength; the victim scales it by its percent and weight
var stun := 0.0


func to_dict() -> Dictionary:
	return {"a": attacker_peer, "n": attacker_name, "id": ability_id, "d": damage, "k": knockback, "s": stun}


static func from_dict(d: Dictionary) -> HitInfo:
	var h := HitInfo.new()
	h.attacker_peer = int(d.get("a", 0))
	h.attacker_name = str(d.get("n", ""))
	h.ability_id = StringName(str(d.get("id", "")))
	h.damage = float(d.get("d", 0.0))
	var k: Variant = d.get("k", Vector3.ZERO)
	h.knockback = k if k is Vector3 else Vector3.ZERO
	h.stun = float(d.get("s", 0.0))
	return h
