extends SceneTree
## Prints the node tree, skeleton and animation track paths of imported fighter glTFs.
## Run: bash tools/godot.sh raw --headless --script res://fighters/core/test/inspect_models.gd


func _init() -> void:
	for path in ["res://fighters/core/anim/ual1.glb", "res://fighters/roster/frosty/model.glb"]:
		print("=== ", path)
		var root: Node = (load(path) as PackedScene).instantiate()
		_dump(root, 0)
		var ap := root.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			print("  AnimationPlayer at ", root.get_path_to(ap), " root_node=", ap.root_node, " libs=", ap.get_animation_library_list())
			var lib := ap.get_animation_library(&"")
			var names := lib.get_animation_list()
			print("  ", names.size(), " anims; first track: ", lib.get_animation(names[0]).track_get_path(0), " loop(Idle_Loop)=", lib.get_animation(&"Idle_Loop").loop_mode if lib.has_animation(&"Idle_Loop") else -1)
		var sk := root.find_child("Skeleton3D", true, false) as Skeleton3D
		if sk:
			print("  Skeleton3D at ", root.get_path_to(sk), " bones=", sk.get_bone_count(), " bone0=", sk.get_bone_name(0))
		root.free()
	quit()


func _dump(n: Node, depth: int) -> void:
	if depth > 3:
		return
	var extra := ""
	if n is MeshInstance3D:
		extra = " surfaces=%d" % (n as MeshInstance3D).mesh.get_surface_count()
	print("  ".repeat(depth + 1), n.name, " (", n.get_class(), ")", extra)
	var shown := 0
	for c in n.get_children():
		if shown >= 6:
			print("  ".repeat(depth + 2), "...")
			break
		_dump(c, depth + 1)
		shown += 1
