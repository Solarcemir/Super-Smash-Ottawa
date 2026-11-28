class_name Music
extends RefCounted
## Looping background music with crossfades, on the "Music" bus.
##
##   Music.play(&"music_menu")          # crossfade (default 1.2 s) from whatever is playing
##   Music.play(&"music_battle", 0.5)
##   Music.stop(2.0)                    # fade out

const DEFAULT_VOLUME_DB := -4.0

static var _a: AudioStreamPlayer = null
static var _b: AudioStreamPlayer = null
static var _current: StringName = &""
static var _tween: Tween = null


static func current() -> StringName:
	return _current


static func play(id: StringName, fade: float = 1.2, volume_db: float = DEFAULT_VOLUME_DB) -> void:
	if id == _current and _a != null and is_instance_valid(_a) and (_a.playing or _a.has_meta(&"pending")):
		return
	var stream: AudioStream = AudioBank.get_stream(id)
	if stream == null:
		return
	_ensure_players()
	# _a is the active player; swap so the old one fades out on _b.
	var old: AudioStreamPlayer = _a
	_a = _b
	_b = old
	_current = id
	_a.stream = stream
	_a.volume_db = -60.0 if fade > 0.0 else volume_db
	_play(_a)
	_kill_tween()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if fade <= 0.0 or tree == null:
		_a.volume_db = volume_db
		_b.stop()
		return
	_tween = tree.create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_a, "volume_db", volume_db, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if _b.playing:
		_tween.tween_property(_b, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(_b.stop)


static func stop(fade: float = 1.0) -> void:
	_current = &""
	if _a == null or not is_instance_valid(_a):
		return
	_kill_tween()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if fade <= 0.0 or tree == null:
		_a.stop()
		_b.stop()
		return
	_tween = tree.create_tween()
	_tween.tween_property(_a, "volume_db", -60.0, fade)
	_tween.tween_callback(_a.stop)


static func is_playing() -> bool:
	return _a != null and is_instance_valid(_a) and _a.playing


## The active music player (for tests / debugging).
static func get_player() -> AudioStreamPlayer:
	return _a


static func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null


static func _ensure_players() -> void:
	if _a != null and is_instance_valid(_a) and _b != null and is_instance_valid(_b):
		return
	var holder: Node = Sfx.get_holder()
	_a = AudioStreamPlayer.new()
	_b = AudioStreamPlayer.new()
	for p: AudioStreamPlayer in [_a, _b]:
		p.bus = Sfx.BUS_MUSIC
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		holder.add_child(p)


static func _play(p: AudioStreamPlayer) -> void:
	if p.is_inside_tree():
		p.play()
	else:
		p.set_meta(&"pending", true)
		_deferred_play.call_deferred(p)


static func _deferred_play(p: AudioStreamPlayer) -> void:
	if not is_instance_valid(p):
		return
	p.remove_meta(&"pending")
	if p.is_inside_tree() and p == _a:
		p.play()
