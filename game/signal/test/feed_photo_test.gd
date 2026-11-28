extends Node
## Shows the reference photo through the analog feed, to tune the look on real footage.
## Any reference photo dropped at <repo>/docs/reference/ref_forest.png (not in git: copyrighted).
var PHOTO := ProjectSettings.globalize_path("res://").path_join("../docs/reference/ref_forest.png").simplify_path()


func _ready() -> void:
	var feed: Control = (load("res://signal/feed.tscn") as PackedScene).instantiate()
	add_child(feed)
	feed.forced_signal = 1.0
	var img := Image.load_from_file(PHOTO)
	if img == null:
		push_error("cannot load " + PHOTO)
		return
	var tr := TextureRect.new()
	tr.texture = ImageTexture.create_from_image(img)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp: SubViewport = feed.get_node("Viewport")
	vp.add_child(tr)
	vp.move_child(tr, 0)
