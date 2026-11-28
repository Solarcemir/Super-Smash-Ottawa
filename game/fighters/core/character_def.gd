class_name CharacterDef
extends Resource
## A playable/NPC character (docs/ARCHITECTURE.md, docs/ROSTER.md). Lives in
## res://fighters/roster/<id>/character.tres.

@export var id: StringName = &"default"
@export var display_name: String = "Fighter"
@export var portrait: Texture2D
@export var model_scene: PackedScene     ## humanoid rig on the shared skeleton; null = placeholder capsule
@export var aura_color := Color(0.3, 0.8, 1.0)
@export var max_hp := 1000.0
@export var weight := 1.0                ## knockback resistance
@export var move_speed := 8.0
@export var jump_velocity := 36.0        ## with Fighter.GRAVITY 30 -> ~21 m: rooftop to rooftop
@export var air_jumps := 1
@export var web_swing := false  ## Spider-Elf passive: in the air with no air jumps left, Space webs the facade ahead and zips to it
@export var abilities: Array[AbilityDef] = []  ## exactly 3: [BASIC, POWER, ULTIMATE]; empty = placeholders

@export_group("Model and animation")
@export var model_yaw := 180.0           ## charkit models face +Z after export; the fighter faces -Z
@export var model_scale := 1.0
## Animations from the shared library (fighters/core/anim/ual1.glb) played for each slot.
@export var anim_basic: Array[StringName] = [&"Punch_Jab", &"Punch_Cross"]  ## combo, cycles
@export var anim_power: StringName = &"Spell_Simple_Shoot"
@export var anim_ultimate: StringName = &"Sword_Attack"


const ROSTER_DIR := "res://fighters/roster/%s/character.tres"


## Loads a roster character by id, or a default capsule fighter when it doesn't exist yet.
static func load_by_id(char_id: StringName) -> CharacterDef:
	var path := ROSTER_DIR % String(char_id)
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is CharacterDef:
			var cd := res as CharacterDef
			if cd.abilities.is_empty():
				cd.abilities = placeholder_abilities()  # model first, abilities later
			return cd
	var d := CharacterDef.new()
	d.id = char_id
	d.display_name = String(char_id).capitalize()
	# Distinct placeholder colour per id so players can tell capsules apart before models exist.
	d.aura_color = Color.from_hsv(float(posmod(hash(String(char_id)), 360)) / 360.0, 0.75, 1.0)
	d.abilities = placeholder_abilities()
	return d


## Basic jab / power blow / ultimate burst, all using fighters/core/placeholder_strike.tscn.
static func placeholder_abilities() -> Array[AbilityDef]:
	var strike: PackedScene = load("res://fighters/core/placeholder_strike.tscn")
	var specs := [
		[&"placeholder_basic", "Jab", AbilityDef.Slot.BASIC, 0.45, 0.05, 60.0, 9.0],
		[&"placeholder_power", "Heavy Blow", AbilityDef.Slot.POWER, 6.0, 0.25, 150.0, 22.0],
		[&"placeholder_ultimate", "Big Burst", AbilityDef.Slot.ULTIMATE, 30.0, 0.5, 300.0, 45.0],
	]
	var out: Array[AbilityDef] = []
	for s in specs:
		var ab := AbilityDef.new()
		ab.id = s[0]
		ab.display_name = s[1]
		ab.slot = s[2]
		ab.cooldown = s[3]
		ab.cast_time = s[4]
		ab.damage = s[5]
		ab.knockback = s[6]
		ab.effect_scene = strike
		out.append(ab)
	return out
