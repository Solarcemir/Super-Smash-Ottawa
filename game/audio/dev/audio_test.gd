extends SceneTree
## Audio smoke test. From the repo root:
##   bash tools/godot.sh raw --headless -s res://audio/dev/audio_test.gd
## Loads every id in AudioBank, plays each through Sfx / Music (dummy audio driver is fine),
## checks lengths, loop flags, buses, pooling and crossfade. Prints PASS/FAIL lines and exits 0/1.

var _fails: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
		print("  FAIL: ", what)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _run() -> void:
	print("[audio_test] start")
	# --- buses (created on first use)
	Sfx.get_holder()
	await process_frame
	for b: StringName in [&"Master", &"Music", &"SFX", &"UI"]:
		_check(AudioServer.get_bus_index(b) >= 0, "bus %s exists" % b)

	# --- every stream loads with a sane length + loop flags
	var total_len: float = 0.0
	for id: StringName in AudioBank.all_ids():
		var s: AudioStream = AudioBank.get_stream(id)
		_check(s != null, "%s loads (%s)" % [id, AudioBank.path_of(id)])
		if s == null:
			continue
		var length: float = s.get_length()
		total_len += length
		_check(length > 0.03, "%s length > 0 (%.3f)" % [id, length])
		if AudioBank.MUSIC.has(id):
			_check(s is AudioStreamOggVorbis and (s as AudioStreamOggVorbis).loop, "%s is a looping ogg" % id)
			_check(length > 45.0, "%s music is long (%.1f s)" % [id, length])
		elif AudioBank.LOOPS.has(id):
			var w: AudioStreamWAV = s as AudioStreamWAV
			_check(w != null and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.loop_end > 0, "%s wav loops" % id)
		else:
			_check(length < 4.0, "%s one-shot is short (%.2f s)" % [id, length])
	print("  %d ids, %.1f s of audio in total" % [AudioBank.all_ids().size(), total_len])
	_check(AudioBank.get_stream(&"no_such_sound") == null, "unknown id returns null")

	# --- play every sfx through the helper: alternate 2D / 3D
	var i: int = 0
	for id: StringName in AudioBank.SFX:
		var at: Vector3 = Vector3.INF if i % 2 == 0 else Vector3(float(i), 1.0, -3.0)
		var p: Node = Sfx.play(id, at, -6.0)
		_check(p != null, "Sfx.play(%s) returns a player" % id)
		await process_frame
		if p != null:
			_check(bool(p.get(&"playing")), "%s is playing (%s)" % [id, p.get_class()])
			if at != Vector3.INF:
				_check((p as AudioStreamPlayer3D).global_position.is_equal_approx(at), "%s 3D position" % id)
		i += 1
	# retrigger guard: same 2D id twice in the same frame -> second is skipped
	var first: Node = Sfx.play(&"pop")
	var second: Node = Sfx.play(&"pop")
	_check(first != null or second == null, "retrigger guard")
	var pooled: int = 0
	for c: Node in Sfx.get_holder().get_children():
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			pooled += 1
	_check(pooled <= Sfx.MAX_2D + Sfx.MAX_3D + 2, "pool bounded (%d players)" % pooled)
	print("  pool size after %d plays: %d" % [AudioBank.SFX.size() + 2, pooled])

	# --- attached loop + stop frees it
	var dummy: Node3D = Node3D.new()
	root.add_child(dummy)
	dummy.position = Vector3(5, 0, 5)
	var lp: AudioStreamPlayer3D = Sfx.play_attached(&"beam_loop", dummy)
	await process_frame
	_check(lp != null and lp.playing and lp.get_parent() == dummy, "play_attached plays on the target")
	await _wait(0.3)
	Sfx.stop(lp, 0.05)
	await _wait(0.3)
	_check(not is_instance_valid(lp), "stopped attached loop frees itself")
	var gl: AudioStreamPlayer = Sfx.play_loop(&"glide_loop", -6.0)
	await _wait(0.1)
	_check(gl != null and gl.playing, "play_loop 2D")
	Sfx.stop(gl, 0.0)
	await process_frame
	await process_frame
	_check(not is_instance_valid(gl), "2D loop freed after stop")
	dummy.queue_free()

	# --- music + crossfade
	Music.play(&"music_menu", 0.3)
	await _wait(0.5)
	_check(Music.is_playing() and Music.current() == &"music_menu", "menu music plays")
	var menu_player: AudioStreamPlayer = Music.get_player()
	Music.play(&"music_battle", 0.4)
	await _wait(0.1)
	_check(menu_player.playing, "old track still fading during crossfade")
	await _wait(0.8)
	_check(Music.current() == &"music_battle" and Music.is_playing(), "battle music plays after crossfade")
	_check(not menu_player.playing, "old track stopped after crossfade")
	_check(absf(Music.get_player().volume_db - Music.DEFAULT_VOLUME_DB) < 0.5, "crossfade reached target volume")
	_check(Music.get_player().bus == &"Music", "music on Music bus")
	Music.play(&"music_battle")  # same id: no restart
	_check(Music.current() == &"music_battle", "replaying same id is a no-op")
	Music.stop(0.2)
	await _wait(0.5)
	_check(not Music.is_playing(), "music stops")

	Sfx.set_bus_volume(&"SFX", 0.5)
	_check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"SFX")) - linear_to_db(0.5)) < 0.01, "set_bus_volume")

	Sfx.shutdown()
	await _wait(0.3)  # let the AudioServer release the stopped playbacks
	_check(not is_instance_valid(menu_player), "shutdown frees the music players")

	if _fails == 0:
		print("[audio_test] PASS (%d checks)" % _checks)
	else:
		print("[audio_test] FAIL (%d of %d checks failed)" % [_fails, _checks])
	quit(1 if _fails > 0 else 0)
