class_name AbilityDef
extends Resource
## One ability of a fighter (docs/ARCHITECTURE.md). Each CharacterDef has exactly 3: BASIC, POWER, ULTIMATE.

enum Slot { BASIC, POWER, ULTIMATE }

@export var id: StringName
@export var display_name: String
@export var slot: Slot = Slot.BASIC
@export var icon: Texture2D
@export var cooldown := 1.0      ## seconds
@export var cast_time := 0.2     ## wind-up before the effect starts
@export var damage := 50.0
@export var knockback := 10.0
@export var stun := 0.0
@export var effect_scene: PackedScene  ## root script extends AbilityEffect
@export_multiline var description: String
