class_name RigInput
extends RefCounted
## Input source shared by all rigs: real keyboard (Input.*) or a virtual dictionary used by
## tests and AI. Keys of the virtual dictionary (all optional):
##   move: Vector2   x = right(+), y = back(+) / forward(-)  (same convention as Input.get_vector)
##   up: float       drone climb(+)/descend(-)
##   jump, sprint, handbrake: bool
##   look: Vector2   yaw rate, pitch rate in rad/s (walker)
var virtual := false
var _v: Dictionary = {}


func set_virtual(d: Dictionary) -> void:
	virtual = true
	_v = d


func clear_virtual() -> void:
	virtual = false
	_v = {}


func move() -> Vector2:
	if virtual:
		return _v.get("move", Vector2.ZERO) as Vector2
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


func up() -> float:
	if virtual:
		return float(_v.get("up", 0.0))
	return Input.get_axis("move_down", "move_up")


func jump() -> bool:
	return bool(_v.get("jump", false)) if virtual else Input.is_action_pressed("jump")


func sprint() -> bool:
	return bool(_v.get("sprint", false)) if virtual else Input.is_action_pressed("sprint")


func handbrake() -> bool:
	return bool(_v.get("handbrake", false)) if virtual else Input.is_action_pressed("handbrake")


func look() -> Vector2:
	return _v.get("look", Vector2.ZERO) as Vector2 if virtual else Vector2.ZERO
