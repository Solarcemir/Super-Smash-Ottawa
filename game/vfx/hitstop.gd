class_name Hitstop
extends RefCounted
## Hit-pause ("hitstop") for impact feel: 60-90 ms freeze. Local visual only, multiplayer-safe.
##
##   Hitstop.freeze([attacker, victim], 75)   # per-node: pauses animations + particles under them
##   Hitstop.hit(attacker, victim, 0.0..1.0)  # same, duration scaled 60..90 ms by hit strength
##   Hitstop.freeze_global(80)                # Engine.time_scale dip: ONLY when offline
##
## Per-node freeze never touches physics, input, timers or networking: the fighters keep simulating
## and syncing, only what the player sees (AnimationPlayer / AnimationTree / GPUParticles3D, and any
## node implementing `set_hitstop(frozen: bool)`) holds still. freeze_global() is a no-op while a
## real multiplayer peer is active (time_scale would desync the local simulation), so it is safe to
## call from shared code.

static var enabled: bool = true
const MIN_MS := 60
const MAX_MS := 90

static var _global_until: int = 0
static var _global_prev_scale: float = 1.0


static func hit(attacker: Node, victim: Node, strength: float = 0.5) -> void:
	var ms: int = roundi(lerpf(float(MIN_MS), float(MAX_MS), clampf(strength, 0.0, 1.0)))
	var nodes: Array[Node] = []
	if is_instance_valid(attacker):
		nodes.append(attacker)
	if is_instance_valid(victim):
		nodes.append(victim)
	freeze(nodes, ms)


static func freeze(nodes: Array[Node], duration_ms: int = 75) -> void:
	if not enabled or duration_ms <= 0:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var until: int = Time.get_ticks_msec() + duration_ms
	for root: Node in nodes:
		if not is_instance_valid(root):
			continue
		_freeze_node(root, until)
		for n: Node in root.find_children("*", "AnimationMixer", true, false):
			_freeze_node(n, until)
		for n: Node in root.find_children("*", "GPUParticles3D", true, false):
			_freeze_node(n, until)
	tree.create_timer(float(duration_ms) / 1000.0 + 0.001, true, false, true).timeout.connect(
			_release.bind(nodes.duplicate()))


static func freeze_global(duration_ms: int = 75) -> void:
	if not enabled or duration_ms <= 0 or is_online():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var now: int = Time.get_ticks_msec()
	if now >= _global_until:
		_global_prev_scale = Engine.time_scale
	_global_until = maxi(_global_until, now + duration_ms)
	Engine.time_scale = 0.03
	tree.create_timer(float(duration_ms) / 1000.0 + 0.001, true, false, true).timeout.connect(_release_global)


## True while a real (non-offline) multiplayer peer is connected or hosting.
static func is_online() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var peer: MultiplayerPeer = tree.root.multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer)


static func _freeze_node(n: Node, until: int) -> void:
	var prev_until: int = int(n.get_meta(&"_hitstop_until", 0))
	n.set_meta(&"_hitstop_until", maxi(prev_until, until))
	if prev_until > Time.get_ticks_msec():
		return  # already frozen; just extended
	if n.has_method("set_hitstop"):
		n.call("set_hitstop", true)
	if n is AnimationMixer:
		var m := n as AnimationMixer
		n.set_meta(&"_hitstop_prev", int(m.callback_mode_process))
		m.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	elif n is GPUParticles3D:
		var p := n as GPUParticles3D
		n.set_meta(&"_hitstop_prev", p.speed_scale)
		p.speed_scale = 0.0


static func _release(nodes: Array[Node]) -> void:
	var now: int = Time.get_ticks_msec()
	for root: Node in nodes:
		if not is_instance_valid(root):
			continue
		_release_node(root, now)
		for n: Node in root.find_children("*", "AnimationMixer", true, false):
			_release_node(n, now)
		for n: Node in root.find_children("*", "GPUParticles3D", true, false):
			_release_node(n, now)


static func _release_node(n: Node, now: int) -> void:
	if not n.has_meta(&"_hitstop_until"):
		return
	if int(n.get_meta(&"_hitstop_until", 0)) > now + 2:
		return  # extended by a later hit; its timer releases it
	n.remove_meta(&"_hitstop_until")
	if n.has_method("set_hitstop"):
		n.call("set_hitstop", false)
	if n.has_meta(&"_hitstop_prev"):
		var prev: Variant = n.get_meta(&"_hitstop_prev")
		n.remove_meta(&"_hitstop_prev")
		if n is AnimationMixer:
			(n as AnimationMixer).callback_mode_process = int(prev) as AnimationMixer.AnimationCallbackModeProcess
		elif n is GPUParticles3D:
			(n as GPUParticles3D).speed_scale = float(prev)


static func _release_global() -> void:
	if Time.get_ticks_msec() + 2 < _global_until:
		return
	Engine.time_scale = _global_prev_scale
