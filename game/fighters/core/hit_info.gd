class_name HitInfo
extends RefCounted
## One hit, built by a Hitbox (host only) and applied with Fighter.apply_hit().

var attacker_peer := 0
var attacker_name := ""   ## attacker Fighter node name (unique per fighter, incl. NPCs) — KO credit
var ability_id: StringName
var damage := 0.0
var knockback := Vector3.ZERO  ## direction * strength; the victim scales it by its percent and weight
var stun := 0.0
## Optional effects applied to the victim on every peer:
##   {"status": {"slow": 4.0, "freeze": 2.0, "stuck": 3.0, "mark": 6.0, "blind": 1.0, "zap": 4.0}}
##   {"steal_power": true}  (Grinch: puts the victim's power on cooldown, attacker borrows it once)
var extra: Dictionary = {}


func to_dict() -> Dictionary:
	return {"a": attacker_peer, "n": attacker_name, "id": ability_id, "d": damage, "k": knockback, "s": stun, "x": extra}


static func from_dict(d: Dictionary) -> HitInfo:
	var h := HitInfo.new()
	h.attacker_peer = int(d.get("a", 0))
	h.attacker_name = str(d.get("n", ""))
	h.ability_id = StringName(str(d.get("id", "")))
	h.damage = float(d.get("d", 0.0))
	var k: Variant = d.get("k", Vector3.ZERO)
	h.knockback = k if k is Vector3 else Vector3.ZERO
	h.stun = float(d.get("s", 0.0))
	var x: Variant = d.get("x", {})
	h.extra = x if x is Dictionary else {}
	return h
