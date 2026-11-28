class_name Sfx
extends RefCounted
## Fire-and-forget sound effects. No autoload needed: players live under a holder node that is
## added to the SceneTree root on first use.
##
##   Sfx.play(&"hit_heavy")                          # 2D (non-positional)
##   Sfx.play(&"explosion", global_position)         # 3D at a world position
##   var p := Sfx.play_attached(&"beam_loop", self)  # 3D, follows a Node3D; loops until Sfx.stop(p)
##   Sfx.stop(p)
##
## One-shots use pooled players that return to the pool when finished. Loops and attached sounds
## get their own player that frees itself when stopped/finished. Buses: Master / Music / SFX / UI
## (created at runtime if the project has no bus layout; see game/audio/README.md).

const BUS_MUSIC := &"Music"
const BUS_SFX := &"SFX"
const BUS_UI := &"UI"
const LAYOUT_PATH := "res://audio/default_bus_layout.tres"
const MAX_2D := 24
const MAX_3D := 40
## Same id retriggered within this many ms (2D) is skipped, to avoid phasing/volume spikes.
const RETRIGGER_MS := 25

static var _holder: Node = null
static var _pool_2d: Array[AudioStreamPlayer] = []
static var _pool_3d: Array[AudioStreamPlayer3D] = []
static var _last_play: Dictionary = {}
static var _buses_ready: bool = false


## Plays `id`. With `at` == Vector3.INF the sound is 2D, otherwise 3D at that world position.
## Returns the player (or null if the id is unknown / skipped). Do not keep references to the
## returned player of a one-shot: it goes back to the pool when it finishes.
static func play(id: StringName, at: Vector3 = Vector3.INF, volume_db: float = 0.0,
		pitch_jitter: float = 0.08) -> Node:
	var stream: AudioStream = AudioBank.get_stream(id)
	if stream == null:
		return null
	var holder: Node = get_holder()
	var pitch: float = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	var bus: StringName = BUS_UI if AudioBank.is_ui(id) else BUS_SFX
	if at == Vector3.INF:
		var now: int = Time.get_ticks_msec()
		var last: int = int(_last_play.get(id, -100000))
		if now - last < RETRIGGER_MS and not AudioBank.is_loop(id):
			return null
		_last_play[id] = now
		var p2: AudioStreamPlayer = _get_2d(holder)
		p2.stream = stream
		p2.volume_db = volume_db
		p2.pitch_scale = pitch
		p2.bus = bus
		p2.set_meta(&"sfx_id", id)
		_start(p2)
		return p2
	var p3: AudioStreamPlayer3D = _get_3d(holder)
	p3.stream = stream
	p3.volume_db = volume_db
	p3.pitch_scale = pitch
	p3.bus = bus
	p3.position = at  # holder is a plain Node, so this is the world position
	p3.set_meta(&"sfx_id", id)
	_start(p3)
	return p3


## 3D sound parented to `target` (follows it). Frees itself when finished, when stopped, or when
## the target is freed. Use for loops on moving things (beam_loop, rocket_loop, glide_loop).
static func play_attached(id: StringName, target: Node3D, volume_db: float = 0.0,
		pitch_jitter: float = 0.0) -> AudioStreamPlayer3D:
	var stream: AudioStream = AudioBank.get_stream(id)
	if stream == null or target == null:
		return null
	_ensure_buses()
	var p: AudioStreamPlayer3D = _new_3d()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.bus = BUS_UI if AudioBank.is_ui(id) else BUS_SFX
	p.finished.connect(p.queue_free)
	if target.is_inside_tree():
		target.add_child(p)
		p.play()
	else:
		target.add_child.call_deferred(p)
		p.play.call_deferred()
	return p


## 2D loop (e.g. glide wind on the local player). Stop it with Sfx.stop().
static func play_loop(id: StringName, volume_db: float = 0.0) -> AudioStreamPlayer:
	var stream: AudioStream = AudioBank.get_stream(id)
	if stream == null:
		return null
	var holder: Node = get_holder()
	var p: AudioStreamPlayer = AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.bus = BUS_UI if AudioBank.is_ui(id) else BUS_SFX
	p.finished.connect(p.queue_free)
	holder.add_child(p)
	_start(p)
	return p


## Stops a player returned by play_attached / play_loop (or a one-shot) with a short fade.
static func stop(player: Node, fade: float = 0.08) -> void:
	if player == null or not is_instance_valid(player):
		return
	var pooled: bool = player.has_meta(&"sfx_pooled")
	if fade <= 0.0 or not player.is_inside_tree():
		_halt(player, pooled)
		return
	var tw: Tween = player.create_tween()
	tw.tween_property(player, "volume_db", -60.0, fade)
	tw.tween_callback(_halt.bind(player, pooled))


static func _halt(player: Node, pooled: bool) -> void:
	if not is_instance_valid(player):
		return
	player.call(&"stop")
	if not pooled:
		player.queue_free()


## Node that owns all pooled players and the music players. Created on demand.
static func get_holder() -> Node:
	if _holder != null and is_instance_valid(_holder):
		return _holder
	_ensure_buses()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_holder = Node.new()
	_holder.name = "AudioHolder"
	_holder.process_mode = Node.PROCESS_MODE_ALWAYS
	_pool_2d.clear()
	_pool_3d.clear()
	if tree != null:
		# Deferred: the root may be busy adding children when the first sound fires in _ready().
		tree.root.add_child.call_deferred(_holder)
	return _holder


static func _start(p: Node) -> void:
	if p.is_inside_tree():
		p.call(&"play")
	else:
		p.set_meta(&"pending", true)
		_deferred_play.call_deferred(p)


static func _deferred_play(p: Node) -> void:
	if not is_instance_valid(p):
		return
	p.remove_meta(&"pending")
	if p.is_inside_tree():
		p.call(&"play")


static func _get_2d(holder: Node) -> AudioStreamPlayer:
	for p: AudioStreamPlayer in _pool_2d:
		if not p.playing and not p.has_meta(&"pending"):
			return p
	if _pool_2d.size() < MAX_2D:
		var n: AudioStreamPlayer = AudioStreamPlayer.new()
		n.set_meta(&"sfx_pooled", true)
		holder.add_child(n)
		_pool_2d.append(n)
		return n
	return _oldest_2d()


static func _oldest_2d() -> AudioStreamPlayer:
	var best: AudioStreamPlayer = _pool_2d[0]
	for p: AudioStreamPlayer in _pool_2d:
		if p.get_playback_position() > best.get_playback_position():
			best = p
	best.stop()
	return best


static func _get_3d(holder: Node) -> AudioStreamPlayer3D:
	for p: AudioStreamPlayer3D in _pool_3d:
		if not p.playing and not p.has_meta(&"pending"):
			return p
	if _pool_3d.size() < MAX_3D:
		var n: AudioStreamPlayer3D = _new_3d()
		n.set_meta(&"sfx_pooled", true)
		holder.add_child(n)
		_pool_3d.append(n)
		return n
	var best: AudioStreamPlayer3D = _pool_3d[0]
	for p: AudioStreamPlayer3D in _pool_3d:
		if p.get_playback_position() > best.get_playback_position():
			best = p
	best.stop()
	return best


static func _new_3d() -> AudioStreamPlayer3D:
	var p: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	p.unit_size = 12.0
	p.max_distance = 140.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.panning_strength = 0.8
	return p


## Makes sure the Music / SFX / UI buses exist. If the project has no layout (only Master), the
## layout in game/audio/default_bus_layout.tres is applied; any bus still missing is created.
static func _ensure_buses() -> void:
	if _buses_ready:
		return
	_buses_ready = true
	if AudioServer.bus_count <= 1 and ResourceLoader.exists(LAYOUT_PATH):
		var layout: AudioBusLayout = load(LAYOUT_PATH) as AudioBusLayout
		if layout != null:
			AudioServer.set_bus_layout(layout)
	for bus_name: StringName in [BUS_MUSIC, BUS_SFX, BUS_UI]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")


## Bus volume helper for the settings menu (linear 0..1).
static func set_bus_volume(bus_name: StringName, linear: float) -> void:
	_ensure_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)


## Frees every audio node and cached stream (tests / clean shutdown). Safe to call any time.
static func shutdown() -> void:
	Music.stop(0.0)
	if _holder != null and is_instance_valid(_holder):
		for c: Node in _holder.get_children():
			if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
				c.call(&"stop")
		_holder.free()
	_holder = null
	_pool_2d.clear()
	_pool_3d.clear()
	_last_play.clear()
	AudioBank.clear_cache()
