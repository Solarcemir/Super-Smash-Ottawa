class_name PlayerController
extends Node
## Local player input -> Fighter.set_virtual_input() every physics tick (docs/ARCHITECTURE.md).
## Attack keys only count while the mouse is captured, so clicking into the window doesn't attack.

var fighter: Fighter
var camera: ActionCamera
var enabled := true


func _physics_process(_dt: float) -> void:
	if fighter == null or not is_instance_valid(fighter):
		return
	if not enabled:
		fighter.set_virtual_input({})
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var aim := camera.get_aim_point() if camera else fighter.global_position - fighter.global_basis.z * 30.0
	fighter.set_virtual_input({
		"move": Input.get_vector("move_left", "move_right", "move_forward", "move_back"),
		"look_yaw": camera.yaw if camera else fighter.rotation.y,
		"look_pitch": camera.pitch if camera else 0.0,
		"jump": Input.is_action_pressed("jump"),
		"dash": Input.is_action_pressed("dash"),
		"basic": captured and Input.is_action_pressed("basic"),
		"power": captured and Input.is_action_pressed("power"),
		"ultimate": captured and Input.is_action_pressed("ultimate"),
		"skill4": captured and Input.is_action_pressed("skill4"),
		"skill5": captured and Input.is_action_pressed("skill5"),
		"nuke": captured and Input.is_action_pressed("nuke"),
		"interact": Input.is_action_pressed("interact"),  # E: get in / out of a vehicle
		"aim_point": aim,
	})
