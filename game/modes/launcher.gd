extends Node
## Entry scene. Goes to the UI flow (res://ui/boot.tscn, Part B) once it exists, otherwise straight
## into a session. Old Riven sandbox args (--sandbox, --level=, --rig=) open core/main.tscn instead.
## Session quick-test args (--host, --join=, --session, --character=) skip the UI.

const UI_ENTRY := "res://ui/boot.tscn"
const SESSION := "res://modes/session.tscn"
const SANDBOX := "res://core/main.tscn"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var target := SESSION
	for a in args:
		if a == "--sandbox" or a.begins_with("--level=") or a.begins_with("--rig="):
			target = SANDBOX
	var quick := false
	for a in args:
		if a == "--session" or a == "--host" or a.begins_with("--join=") or a.begins_with("--character="):
			quick = true
	if target == SESSION and not quick and ResourceLoader.exists(UI_ENTRY):
		target = UI_ENTRY
	get_tree().change_scene_to_file.call_deferred(target)
