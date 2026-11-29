class_name FighterAnimator
extends Node
## Plays the shared UAL1 animation library (res://fighters/core/anim/ual1.glb, CC0) on a fighter model
## from the fighter's state. Runs on every peer: remote copies use their replicated velocity.
## Per-character attack animations come from CharacterDef (anim_basic combo, anim_power, anim_ultimate).

const LIB_SCENE := "res://fighters/core/anim/ual1.glb"
const BLEND := 0.12

static var _lib: AnimationLibrary

var fighter: Fighter
var player: AnimationPlayer
var _current: StringName = &""
var _lock_until := 0.0
var _combo := 0
var _was_air := false


static func library() -> AnimationLibrary:
	if _lib == null:
		var root: Node = (load(LIB_SCENE) as PackedScene).instantiate()
		var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_lib = ap.get_animation_library(&"")
		root.free()
	return _lib


func setup(p_fighter: Fighter, model_root: Node3D) -> void:
	fighter = p_fighter
	player = AnimationPlayer.new()
	player.name = "Anim"
	model_root.add_child(player)
	player.root_node = NodePath("..")  # tracks are "Rig/Skeleton3D:<bone>" from the model root
	player.add_animation_library(&"", library())
	fighter.ability_cast.connect(_on_cast)
	fighter.damaged.connect(_on_damaged)
	_loop(&"Idle")


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _loop(anim: StringName, speed := 1.0) -> void:
	player.speed_scale = speed
	if _current != anim:
		_current = anim
		player.play(anim, BLEND)


func _once(anim: StringName, speed := 1.0, lock := -1.0) -> void:
	if not player.has_animation(anim):
		return
	_current = anim
	player.speed_scale = speed
	player.play(anim, 0.06)
	player.seek(0.0, true)
	var length := player.get_animation(anim).length / maxf(speed, 0.01)
	_lock_until = _now() + (length if lock < 0.0 else lock)


func _on_cast(slot: int) -> void:
	var d := fighter.def
	match slot:
		AbilityDef.Slot.BASIC:
			var combo: Array[StringName] = d.anim_basic
			if combo.is_empty():
				combo = [&"Punch_Jab"]
			_once(combo[_combo % combo.size()], 1.6, 0.35)
			_combo += 1
		AbilityDef.Slot.POWER:
			_once(d.anim_power, 1.2, 0.5)
		AbilityDef.Slot.ULTIMATE:
			_once(d.anim_ultimate, 1.0, 0.9)


func _on_damaged(_amount: float, _info: HitInfo) -> void:
	if _now() < _lock_until and _current == fighter.def.anim_ultimate:
		return  # ultimates aren't interrupted
	_once(&"Hit_Chest", 1.0, 0.3)


func _process(_dt: float) -> void:
	if fighter == null:
		return
	if fighter.ko:
		if _current != &"Death01":
			_once(&"Death01", 1.0, 99.0)
		return
	if _current == &"Death01":
		_lock_until = 0.0  # respawned
	if _now() < _lock_until:
		return
	if VehicleKit.is_mount(fighter.vehicle):
		_loop(&"Crouch_Idle")  # riding a dinosaur
		return
	var authority := fighter.is_local()
	var v := fighter.velocity if authority else fighter.net_vel
	var horiz := Vector2(v.x, v.z).length()
	var on_floor := fighter.is_on_floor() if authority else absf(v.y) < 0.6
	if horiz > Fighter.DASH_SPEED * 0.8:
		_loop(&"Roll", 1.8)
	elif not on_floor:
		_loop(&"Jump_Start" if v.y > 4.0 else &"Jump", 1.0)
	elif _was_air:
		_once(&"Jump_Land", 2.2, 0.18)
	elif horiz > fighter.def.move_speed * 1.1:
		_loop(&"Sprint", horiz / 9.0)
	elif horiz > 0.6:
		_loop(&"Jog_Fwd", clampf(horiz / 4.0, 0.6, 2.2))
	else:
		_loop(&"Idle")
	_was_air = not on_floor
