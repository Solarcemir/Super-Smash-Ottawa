class_name Nuke
extends RefCounted
## The nuke: every fighter earns one per 2 KOs (session grants it, Fighter.NUKE_SLOT, key G).
## Its AbilityDef is shared and built in code; the effect is nuke_fx.tscn.

const KILLS_TO_EARN := 2
static var _ab: AbilityDef


static func ability() -> AbilityDef:
	if _ab == null:
		_ab = AbilityDef.new()
		_ab.id = &"nuke"
		_ab.display_name = "NUKE"
		_ab.slot = AbilityDef.Slot.ULTIMATE
		_ab.cooldown = 1.0
		_ab.cast_time = 0.2
		_ab.damage = 5000.0   # KOs anyone it touches
		_ab.knockback = 45.0
		_ab.effect_scene = load("res://fighters/core/nuke/nuke_fx.tscn") as PackedScene
		_ab.description = "Earned with 2 KOs. Drops a nuclear bomb on the aim point: everyone around is KO'd."
	return _ab
