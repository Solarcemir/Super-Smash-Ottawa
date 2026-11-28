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
@export var abilities: Array[AbilityDef] = []  ## exactly 3: [BASIC, POWER, ULTIMATE]


const ROSTER_DIR := "res://fighters/roster/%s/character.tres"


## Loads a roster character by id, or a default capsule fighter when it doesn't exist yet.
static func load_by_id(char_id: StringName) -> CharacterDef:
	var path := ROSTER_DIR % String(char_id)
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is CharacterDef:
			return res
	var d := CharacterDef.new()
	d.id = char_id
	d.display_name = String(char_id).capitalize()
	# Distinct placeholder colour per id so players can tell capsules apart before models exist.
	d.aura_color = Color.from_hsv(float(posmod(hash(String(char_id)), 360)) / 360.0, 0.75, 1.0)
	return d
