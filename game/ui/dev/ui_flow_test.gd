extends SceneTree
## T0.2 acceptance test: Boot -> Main menu -> Host -> Lobby -> Character select -> Lock in -> Start,
## driven ONLY by simulated gamepad buttons (proves the flow works on a controller), with a screenshot
## of every screen. Uses the Net stub. Run:
##   xvfb-run -a bash tools/godot.sh raw --resolution 1920x1080 -s res://ui/dev/ui_flow_test.gd
##   (720p check: ... --resolution 1280x720 -s res://ui/dev/ui_flow_test.gd -- --prefix=ui720_)
## Screenshots land in shots/ui_*.png. Prints PASS/FAIL lines and exits 0 when all pass.

var _fails := 0
var _prefix := "ui_"   # override with: -- --prefix=ui720_  (e.g. for a --resolution 1280x720 run)


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--prefix="):
			_prefix = a.trim_prefix("--prefix=")
	_run.call_deferred()
	# Watchdog: a script error stops the coroutine, so never hang the caller.
	create_timer(300.0).timeout.connect(func() -> void:
		print("[ui] FAIL timed out (script error above?)")
		quit(1))


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../shots"))
	change_scene_to_file(UiKit.BOOT)
	await _frames(40)
	_check(current_scene.name == "Boot", "boot warning shown first")
	await _shot("ui_1_boot")
	await _wait(1.1)
	_pad(JOY_BUTTON_A)
	await _frames(30)
	_check(current_scene.name == "MainMenu", "any button leaves the warning")
	await _frames(20)
	await _shot("ui_2_main_menu")
	var focused := root.gui_get_focus_owner()
	_check(focused is Button and (focused as Button).text == "Host game", "Host focused by default (controller)")
	_pad(JOY_BUTTON_A)                   # Host
	await _frames(30)
	_check(current_scene.name == "Lobby", "host -> lobby")
	await _wait(3.2)                     # stub elf joins, picks Frosty, readies
	await _shot("ui_3_lobby")
	var net: Node = UiKit.net()
	_check(net.is_inside_tree(), "Net (or stub) created from a screen's _ready is inside the tree")
	_check(net.players.size() == 2, "stub second player joined (%d players)" % net.players.size())
	_pad(JOY_BUTTON_A)                   # Choose fighter
	await _frames(30)
	_check(current_scene.name == "CharacterSelect", "lobby -> character select")
	await _frames(10)
	_pad(JOY_BUTTON_DPAD_RIGHT)          # Santa -> Grumch
	_pad(JOY_BUTTON_DPAD_RIGHT)          # -> Tung Tung
	await _frames(15)
	var card := root.gui_get_focus_owner() as CharacterCard
	_check(card != null and card.char_id == "tungtung", "d-pad moves across the grid (%s)" % (card.char_id if card else "none"))
	_pad(JOY_BUTTON_A)                   # pick -> focus jumps to Lock in
	await _frames(10)
	await _shot("ui_4_character_select")
	_pad(JOY_BUTTON_A)                   # Lock in -> focus to Start
	await _frames(15)
	var me: Dictionary = net.players.get(net.my_peer_id(), {})
	_check(me.get("character_id", "") == "tungtung" and me.get("ready", false), "picked + locked in Tung Tung")
	var start := root.gui_get_focus_owner() as Button
	_check(start != null and start.text == "Start match" and not start.disabled, "host can start when all ready")
	await _shot("ui_5_ready")
	_pad(JOY_BUTTON_A)                   # Start match
	await _frames(20)
	_check(ResourceLoader.exists(UiKit.SESSION) or current_scene.name == "CharacterSelect",
		"start -> session (or notice until T0.1 lands)")
	await _shot("ui_6_start")
	UiKit.last_results = {"scores": [
		{"peer_id": 1, "name": "Player", "character_id": "tungtung", "kos": 6, "falls": 1},
		{"peer_id": 7, "name": "Elf (stub)", "character_id": "frosty", "kos": 4, "falls": 3}]}
	change_scene_to_file(UiKit.RESULTS)
	await _frames(40)
	_check(current_scene.name == "Results", "results screen")
	await _shot("ui_7_results")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_pad(JOY_BUTTON_A)                   # Main menu
	await _frames(30)
	_check(current_scene.name == "MainMenu", "results -> main menu")
	print("[ui] %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)


func _pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		Input.flush_buffered_events()


func _check(ok: bool, what: String) -> void:
	print("[ui] %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path("res://../shots/%s%s.png" % [_prefix, name.trim_prefix("ui_")]))


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s).timeout
