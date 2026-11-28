extends SceneTree
func _init() -> void:
	var root: Node = (load("res://fighters/core/anim/ual1.glb") as PackedScene).instantiate()
	var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var lib := ap.get_animation_library(&"")
	var out := PackedStringArray()
	for n in lib.get_animation_list():
		var a := lib.get_animation(n)
		out.append("%s(%.2fs,loop=%d)" % [n, a.length, a.loop_mode])
	print(", ".join(out))
	root.free()
	quit()
