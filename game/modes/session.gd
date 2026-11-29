extends Node
## Gameplay root (docs/ARCHITECTURE.md "Scene flow"): Feed camera layer + Ottawa + fighters.
## Offline: spawns the local player. Online: the host spawns one fighter per player when that peer
## reports the session loaded, and sends every existing fighter to late joiners. Each peer simulates its
## own fighter; remote copies follow the owner's ~30 Hz state (Fighter._net_state).
## Quick-test args: --character=<id>, --host, --join=<ip or code>, --no-upnp, --quality=, --look=

## For the HUD (Part B): scores = {fighter_node_name: {display, peer, npc, kos, deaths}}, synced by the host.
signal scores_changed
signal kill_feed(attacker_display: String, victim_display: String)

const RESPAWN_LANDMARKS: Array[String] = ["Centre Block", "Library of Parliament", "Fairmont Château Laurier",
	"Rideau Centre", "Tabaret Hall", "National Arts Centre", "Supreme Court of Canada"]
const FEED_SCENE := "res://signal/feed.tscn"
const LEVEL_SCENE := "res://world/city/city_level.tscn"
const FIGHTER_SCENE := preload("res://fighters/core/fighter.tscn")
const RESPAWN_DELAY := 3.0

var feed: Node
var world_root: Node3D
var level: Node3D
var fighters: Dictionary = {}          ## peer_id -> Fighter
var local_fighter: Fighter
var camera: ActionCamera
var controller: PlayerController
var bounds := Rect2()
var floor_y := -1.0e9
var scores: Dictionary = {}
var _spawns: Array[Transform3D] = []      ## start positions: a ring around the level's SpawnPoint
var _respawns: Array[Transform3D] = []    ## start ring + rooftops of landmarks


func _ready() -> void:
	var args := _user_args()
	feed = (load(FEED_SCENE) as PackedScene).instantiate()
	add_child(feed)
	Quality.apply(Quality.pick(str(args.get("quality", "auto"))), feed)
	feed.set_profile_name("brawl")
	world_root = feed.get_world_root()
	var vp := feed.get_node_or_null("Viewport") as SubViewport
	if vp:
		vp.audio_listener_enable_3d = true  # 3D sounds live in the feed's own World3D

	level = (load(LEVEL_SCENE) as PackedScene).instantiate()
	world_root.add_child(level)
	var dbg := level.find_child("DebugCamera", true, false)
	if dbg:
		dbg.queue_free()
	if level.has_method("get_attribution"):
		_show_attribution(str(level.get_attribution()))
	var b := MapBounds.build(level, world_root)
	bounds = b.rect
	floor_y = b.floor_y
	_spawns = _find_spawns()
	_respawns = _spawns.duplicate()
	_respawns.append_array(_landmark_roofs())

	camera = ActionCamera.new()
	camera.name = "ActionCamera"
	world_root.add_child(camera)
	controller = PlayerController.new()
	controller.name = "PlayerController"
	controller.camera = camera
	add_child(controller)
	_setup_hud_and_music(args)
	_skills_label = Label.new()  # skills 4/5 + nuke status (the HUD shows slots 1-3)
	_skills_label.add_theme_font_size_override("font_size", 22)
	_skills_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_skills_label.add_theme_constant_override("outline_size", 6)
	var sl := CanvasLayer.new()
	sl.layer = 40
	sl.add_child(_skills_label)
	add_child(sl)
	_skills_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 34)
	_skills_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var ol := CanvasLayer.new()  # enemy arrows + hit direction (modes/combat_overlay.gd)
	ol.layer = 35
	combat_overlay = CombatOverlay.new()
	combat_overlay.session = self
	ol.add_child(combat_overlay)
	add_child(ol)
	chat = ChatBox.new()
	chat.session = self
	add_child(chat)
	pause_menu = PauseMenu.new()
	pause_menu.session = self
	add_child(pause_menu)

	if args.has("character"):
		Net.local_character = str(args["character"])
	if args.has("host"):
		Net.host()
	elif args.has("join"):
		Net.join(str(args["join"]))
		await Net.connected
	Net.peer_loaded.connect(_on_peer_loaded)
	Net.player_left.connect(_on_player_left)
	Net.report_loaded()
	if args.has("dummy") and (not Net.is_online() or multiplayer.is_server()):
		_spawn_dummy(str(args["dummy"]))
	_spawn_vehicle_pads()  # every peer builds the same pads (deterministic); the host decides who rides
	ChristmasProps.scatter(world_root, _spawns[0].origin)  # giant presents, candy canes, ornaments... (same seed everywhere)
	if not Net.is_online() or multiplayer.is_server():
		_spawn_npcs(args)


## --dummy=<id>: host-owned target fighter standing 4 m in front of the spawn (test abilities/animations).
func _spawn_dummy(char_id: String) -> void:
	var f: Fighter = FIGHTER_SCENE.instantiate()
	f.name = "NPC_dummy"
	f.setup(CharacterDef.load_by_id(StringName(char_id)), 1, true)
	world_root.add_child(f)
	var base := _spawns[0]
	f.global_transform = Transform3D(base.basis.rotated(Vector3.UP, PI), base.origin - base.basis.z * 4.0)
	f.net_pos = f.global_position
	f.reset_physics_interpolation()
	fighters[-1] = f
	f.knocked_out.connect(_on_knocked_out.bind(f))
	f.damaged.connect(_on_damaged.bind(f))
	scores[String(f.name)] = {"display": f.def.display_name + " (dummy)", "peer": 1, "npc": true, "kos": 0, "deaths": 0}


## Host -> peers whose session finished loading (+ itself when `local`). A plain .rpc() also reaches
## peers still in the lobby / loading, which log "node not found".
func _to_loaded(method: StringName, args: Array, local := true) -> void:
	var targets: Array[int] = []  # decided before the local call (end-match clears the loaded flags)
	if Net.is_online():
		for pid in Net.players:
			if pid != 1 and Net.is_loaded(pid):
				targets.append(pid)
	if local:
		callv(method, args)
	for pid in targets:
		callv(&"rpc_id", [pid, method] + args)


func _user_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out


# ---------------------------------------------------------------- spawning (host decides)

func _on_peer_loaded(pid: int) -> void:
	if Net.is_online() and not multiplayer.is_server():
		return
	if Net.is_online() and pid != 1:
		for existing in fighters:
			if int(existing) == -1:
				continue  # the local test dummy is not replicated
			var f: Fighter = fighters[existing]
			if int(existing) <= CARNEY_KEY:
				_rpc_spawn_npc.rpc_id(pid, existing, String(f.def.id), f.global_transform)
			else:
				_rpc_spawn.rpc_id(pid, existing, String(f.def.id), f.global_transform)
			f.sync_health_to(pid)
			if f.vehicle != "":
				_rpc_vehicle.rpc_id(pid, String(f.name), f.vehicle_pad, true, f.global_transform)
			if f.team >= 0:
				_rpc_team.rpc_id(pid, String(f.name), f.team)
	_to_loaded(&"_rpc_spawn", [pid, Net.character_of(pid), _spawns[fighters.size() % _spawns.size()]])
	if fighters.has(pid):
		_host_assign_team(fighters[pid], Net.team_of(pid))
	if Net.is_online() and pid != 1:
		_sync_scores.rpc_id(pid, scores)


@rpc("authority", "call_local", "reliable")
func _rpc_spawn(pid: int, char_id: String, xf: Transform3D) -> void:
	if fighters.has(pid):
		return
	var f: Fighter = FIGHTER_SCENE.instantiate()
	f.name = "F_%d" % pid
	f.setup(CharacterDef.load_by_id(StringName(char_id)), pid)
	world_root.add_child(f)
	f.global_transform = xf
	f.net_pos = xf.origin
	f.reset_physics_interpolation()
	fighters[pid] = f
	f.knocked_out.connect(_on_knocked_out.bind(f))
	f.damaged.connect(_on_damaged.bind(f))
	f.ability_cast.connect(_on_cast.bind(f))
	f.respawn_delay = RESPAWN_DELAY
	if not scores.has(String(f.name)):
		scores[String(f.name)] = {"display": f.def.display_name, "peer": pid, "npc": f.is_npc, "kos": 0, "deaths": 0}
		scores_changed.emit()
	print("[session] spawned %s (%s) local=%s at %s" % [f.name, char_id, pid == multiplayer.get_unique_id(), xf.origin.snapped(Vector3.ONE * 0.1)])
	if pid == multiplayer.get_unique_id():
		local_fighter = f
		f.add_to_group("rig")  # lets tools/cli.gd place and screenshot it
		controller.fighter = f
		camera.target = f
		camera.yaw = xf.basis.get_euler().y
		feed.set_tracking(f, null)
		if hud and hud.has_method("bind_fighter"):
			hud.call("bind_fighter", f)
		# Shader warm-up under the ground in front of the camera: no first-ability hitch mid-fight.
		Fx.prewarm(world_root, xf.origin - xf.basis.z * 6.0 + Vector3.DOWN * 0.6)


func _on_player_left(pid: int) -> void:
	if fighters.has(pid):
		(fighters[pid] as Fighter).queue_free()
		fighters.erase(pid)


# ---------------------------------------------------------------- KO / out of bounds (host)

var _demo_t := 0.0
var _nuke_demo_t := 0.0
var _veh_demo_t := 0.0
var _say_t := 0.0
var _cover_t := 0.0
var _cover_done := false
var _cine_t := 0.0
var _said := false
var _report_t := 0.0


func _process(_dt: float) -> void:
	if _skills_label == null or local_fighter == null:
		return
	var parts := PackedStringArray()
	for i: int in [3, 4]:
		var ab := local_fighter.ability_for(i)
		if ab:
			var cd := local_fighter.cooldown_left(i)
			parts.append("[%s] %s %s" % ["F" if i == 3 else "C", ab.display_name, ("%.0fs" % cd) if cd > 0.0 else "READY"])
	if local_fighter.team >= 0:
		parts.insert(0, "TEAM %s" % ("RED" if local_fighter.team == 0 else "BLUE"))
	if local_fighter.nuke_cheat:
		parts.append("[G] NUKES: INFINITE (Merry Xmas!)")
	else:
		parts.append("[G] NUKE READY!" if local_fighter.nuke_ready else "[G] nuke: %d KOs" % Nuke.KILLS_TO_EARN)
	_skills_label.text = "     ".join(parts)
	_skills_label.modulate = Color(1.0, 0.5, 0.3) if (local_fighter.nuke_ready or local_fighter.nuke_cheat) else Color(1, 1, 1, 0.9)


func _physics_process(dt: float) -> void:
	_debug_tools(dt)
	if Net.is_online() and not multiplayer.is_server():
		return
	match_elapsed += dt
	_tick_clock(dt)
	for pid in fighters:
		var f: Fighter = fighters[pid]
		if f.ko:
			continue
		var p := f.global_position
		if p.y < floor_y or p.y > 600.0:
			f.force_ko()  # blast zone: counts as a KO, credited to whoever hit them last


## --demo-move: the local fighter walks in circles and jumps (netcode tests without a human).
## --net-report: every 2 s print where this peer sees every fighter.
func _debug_tools(dt: float) -> void:
	if local_fighter and "--demo-attack" in OS.get_cmdline_user_args():
		# Chase the nearest other fighter and use every ability when close (combat netcode test).
		controller.enabled = false
		var nearest: Fighter = null
		for pid in fighters:
			var o: Fighter = fighters[pid]
			if o != local_fighter and not o.ko and (nearest == null or o.global_position.distance_to(local_fighter.global_position) < nearest.global_position.distance_to(local_fighter.global_position)):
				nearest = o
		if nearest:
			var to := nearest.global_position - local_fighter.global_position
			var close := to.length() < 2.5
			local_fighter.set_virtual_input({"move": Vector2(0.0, -1.0) if not close else Vector2.ZERO,
				"look_yaw": atan2(-to.x, -to.z), "jump": to.y > 2.0, "aim_point": nearest.global_position,
				"basic": close, "power": close, "ultimate": close})
	elif local_fighter and "--demo-move" in OS.get_cmdline_user_args():
		_demo_t += dt
		controller.enabled = false
		local_fighter.set_virtual_input({"move": Vector2(0.0, -1.0), "look_yaw": _demo_t * 0.8,
			"jump": fmod(_demo_t, 2.0) < 0.1})
	var dv := _user_args().get("demo-vehicle", "") as String
	if local_fighter and dv != "":  # demo: ride a vehicle 3 s after spawn and shoot ahead
		_veh_demo_t += dt
		if _veh_demo_t > 3.0 and local_fighter.vehicle == "":
			for i in pads.size():
				if str(pads[i]["kind"]) == dv and str(pads[i]["rider"]) == "":
					local_fighter.global_position = (pads[i]["node"] as Node3D).global_position + Vector3(0, 1, 3)
					local_fighter.reset_physics_interpolation()
					request_vehicle_toggle(local_fighter)
					break
		elif local_fighter.vehicle != "":
			controller.enabled = false
			local_fighter.set_virtual_input({"jump": _veh_demo_t < 6.0, "move": Vector2(0, -1), "look_yaw": local_fighter.rotation.y,
				"basic": true, "power": true, "aim_point": local_fighter.global_position - local_fighter.global_basis.z * 50.0 + Vector3.DOWN * 8.0})
			camera.yaw = local_fighter.rotation.y
	if local_fighter and not _said and _user_args().has("say"):  # test: --say=<text> sends a chat line 2 s in
		_say_t += dt
		if _say_t > 2.0:
			_said = true
			send_chat(str(_user_args()["say"]))
	var cine := str(_user_args().get("cinematic", ""))
	if local_fighter and cine != "" and not _ended:  # test: --cinematic=win|lose plays the ending 3 s in
		_cine_t += dt
		if _cine_t > 3.0:
			_ended = true
			_rpc_end_match([], {"winner_team": -1, "winner_peers": [multiplayer.get_unique_id()] if cine == "win" else [],
				"winner_name": "TEAM GRINCH"})
	if local_fighter and "--cover" in OS.get_cmdline_user_args() and not _cover_done:  # cover / key art
		_cover_t += dt
		if _cover_t > 2.0:
			_cover_done = true
			_cover_shot()
	if local_fighter and "--demo-nuke" in OS.get_cmdline_user_args():  # demo/test: nuke 60 m ahead 3 s after spawn
		_nuke_demo_t += dt
		if _nuke_demo_t > 3.0 and _nuke_demo_t < 3.1:
			local_fighter.nuke_ready = true
			controller.enabled = false
		if _nuke_demo_t > 3.0:
			local_fighter.set_virtual_input({"nuke": local_fighter.nuke_ready,
				"aim_point": local_fighter.global_position - local_fighter.global_basis.z * 60.0})
	if "--net-report" in OS.get_cmdline_user_args():
		_report_t += dt
		if _report_t >= 2.0:
			_report_t = 0.0
			var parts: PackedStringArray = []
			for pid in fighters:
				var fr: Fighter = fighters[pid]
				parts.append("%s@%s hp=%d %%=%d" % [fr.name, fr.global_position.snapped(Vector3.ONE * 0.1), int(fr.hp), int(fr.percent)])
			var sc: PackedStringArray = []
			for k in scores:
				sc.append("%s %d/%d" % [k, int(scores[k]["kos"]), int(scores[k]["deaths"])])
			parts.append("scores[" + ", ".join(sc) + "]")
			print("[net-report] peer %d sees %s" % [multiplayer.get_unique_id(), ", ".join(parts)])


func _on_knocked_out(_by_peer: int, f: Fighter) -> void:
	if Net.is_online() and not multiplayer.is_server():
		return
	if f.vehicle != "" and f.vehicle_pad >= 0:  # wrecked: the vehicle goes back to its pad
		_to_loaded(&"_rpc_vehicle", [String(f.name), f.vehicle_pad, false, pads[f.vehicle_pad]["home"]])
	var victim := String(f.name)
	var credit := f.ko_credit_name()
	if scores.has(victim):
		scores[victim]["deaths"] = int(scores[victim]["deaths"]) + 1
	if credit != "" and credit != victim and scores.has(credit):
		scores[credit]["kos"] = int(scores[credit]["kos"]) + 1
		_nuke_streak[credit] = int(_nuke_streak.get(credit, 0)) + 1
		if int(_nuke_streak[credit]) >= Nuke.KILLS_TO_EARN:  # every 2 KOs earns a nuke (key G)
			var killer := world_root.get_node_or_null(NodePath(credit)) as Fighter
			if killer and not killer.nuke_ready:
				_nuke_streak[credit] = 0
				killer.set_nuke(true)
	_to_loaded(&"_sync_scores", [scores], false)
	scores_changed.emit()
	_to_loaded(&"_rpc_kill_feed", [_display(credit) if credit != "" else "", _display(victim), _color_of(credit), _color_of(victim)])
	await get_tree().create_timer(RESPAWN_DELAY).timeout
	if is_instance_valid(f):
		_respawn_now(f)


func _respawn_now(f: Fighter) -> void:
	var brain := f.get_node_or_null("Brain") as NpcBrain
	if brain and brain.home != Vector3.INF:
		f.respawn_at(Transform3D(Basis(), brain.home))  # Carney goes back to Parliament
		return
	f.respawn_at(_respawns[randi() % _respawns.size()])


# ---------------------------------------------------------------- NPC brawlers (host spawns; brains run on the host)

const NPC_POOL: Array[String] = ["santa", "grinch", "tungtung", "rudolph", "frosty", "spiderman", "cena", "trump", "kim", "jensen"]
const MAX_NPCS := 8
const CARNEY_KEY := -10   ## fighters keys: -1 = local test dummy, <= -10 = replicated NPCs


## --npcs=<n> (default 4) random brawlers, never a character a human picked; plus Carney guarding the
## Parliament lawn (--no-carney to skip).
func _spawn_npcs(args: Dictionary) -> void:
	var taken: Array[String] = [Net.local_character]
	for pid in Net.players:
		taken.append(Net.character_of(pid))
	var ms: Dictionary = Net.match_settings  # set by the host in the character select
	if bool(ms.get("carney", true)) and not args.has("no-carney"):
		var home := _parliament_lawn()
		if home != Vector3.INF:
			_spawn_npc(CARNEY_KEY, "carney", Transform3D(Basis(), home))
	var picks: Array[String] = []
	var random_count := int(ms.get("npc_random", 4))
	if args.has("npcs"):
		random_count = int(args["npcs"])
	else:
		for id: Variant in (ms.get("npc_ids", []) as Array):
			var sid := str(id)
			if NPC_POOL.has(sid) and not taken.has(sid) and not picks.has(sid):
				picks.append(sid)
	var pool: Array[String] = []
	for id in NPC_POOL:
		if not taken.has(id) and not picks.has(id):
			pool.append(id)
	pool.shuffle()
	for i in mini(random_count, pool.size()):
		picks.append(pool[i])
	var npc_team: Dictionary = ms.get("npc_team", {})
	for i in mini(picks.size(), MAX_NPCS):
		_spawn_npc(CARNEY_KEY - 1 - i, picks[i], _spawns[(i + 4) % _spawns.size()], int(npc_team.get(picks[i], -1)))


func _spawn_npc(key: int, char_id: String, xf: Transform3D, team_pick := -1) -> void:
	_rpc_spawn_npc(key, char_id, xf)
	for pid in Net.players:
		if pid != 1 and Net.is_loaded(pid):
			_rpc_spawn_npc.rpc_id(pid, key, char_id, xf)
	var f: Fighter = fighters.get(key)
	if f == null:
		return
	if char_id != "carney":  # Carney guards Parliament against everyone
		_host_assign_team(f, team_pick)
	var brain := NpcBrain.new()
	brain.name = "Brain"
	brain.fighter = f
	brain.bounds = bounds
	if char_id == "carney":
		brain.home = xf.origin
		brain.leash = 50.0
		brain.player_range = 25.0
		brain.hates = ["trump"]
	f.add_child(brain)


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_npc(key: int, char_id: String, xf: Transform3D) -> void:
	if fighters.has(key):
		return
	var f: Fighter = FIGHTER_SCENE.instantiate()
	f.name = "NPC_%d" % -key
	f.setup(CharacterDef.load_by_id(StringName(char_id)), 1, true)
	world_root.add_child(f)
	f.global_transform = xf
	f.net_pos = xf.origin
	f.reset_physics_interpolation()
	fighters[key] = f
	f.respawn_delay = RESPAWN_DELAY
	f.knocked_out.connect(_on_knocked_out.bind(f))
	f.damaged.connect(_on_damaged.bind(f))
	f.ability_cast.connect(_on_cast.bind(f))
	if not scores.has(String(f.name)):
		scores[String(f.name)] = {"display": f.def.display_name, "peer": 1, "npc": true, "kos": 0, "deaths": 0}
		scores_changed.emit()


# ---------------------------------------------------------------- teams (host balances; no friendly fire in Fighter.apply_hit)

## want: 0 / 1 = the team picked in the character select (players: left / right; NPCs: the host's pick);
## anything else = put it on the smaller team.
func _host_assign_team(f: Fighter, want := -1) -> void:
	if not bool(Net.match_settings.get("teams", false)) or f == null:
		return
	var t := want
	if t != 0 and t != 1:
		var counts := [0, 0]
		for k in fighters:
			var o: Fighter = fighters[k]
			if o != f and o.team >= 0:
				counts[o.team] += 1
		t = 0 if counts[0] <= counts[1] else 1
	_to_loaded(&"_rpc_team", [String(f.name), t])


@rpc("authority", "call_local", "reliable")
func _rpc_team(fighter_name: String, t: int) -> void:
	var f := world_root.get_node_or_null(NodePath(fighter_name)) as Fighter
	if f:
		f.team = t


# ---------------------------------------------------------------- chat + cheat codes (modes/chat_box.gd)

const CHEATS := {"merry xmas!": "nukes", "merry xmas": "nukes"}


## Local player typed a message: the host relays it (and checks cheat codes).
func send_chat(text: String) -> void:
	if not Net.is_online() or multiplayer.is_server():
		_host_chat(local_fighter, text)
	else:
		_req_chat.rpc_id(1, text)


@rpc("any_peer", "reliable")
func _req_chat(text: String) -> void:
	if multiplayer.is_server():
		_host_chat(fighters.get(multiplayer.get_remote_sender_id()), text)


func _host_chat(f: Fighter, text: String) -> void:
	var clean := ""
	for ch in text.strip_edges().substr(0, 120):
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			clean += ch
	if clean.is_empty():
		return
	var who := _display(String(f.name)) if f else "Player"
	if f and Net.is_online():
		who = str((Net.players.get(f.peer_id, {}) as Dictionary).get("name", who))
	var col := f.def.aura_color if f else Color.WHITE
	_to_loaded(&"_rpc_chat", [who, clean, col])
	var cheat: String = CHEATS.get(clean.to_lower(), "")
	if cheat == "nukes" and f and not f.nuke_cheat:
		f.set_nuke_cheat(true)
		_to_loaded(&"_rpc_cheat", [who, String(f.name)])


@rpc("authority", "call_local", "reliable")
func _rpc_chat(who: String, text: String, col: Color) -> void:
	if chat:
		chat.add_line(who, text, col)


@rpc("authority", "call_local", "reliable")
func _rpc_cheat(who: String, fighter_name: String) -> void:
	print("[session] cheat: infinite nukes for %s" % fighter_name)
	if chat:
		chat.add_line("", "CHEAT ACTIVATED: %s has INFINITE NUKES! (G, every second)" % who, Color(1.0, 0.35, 0.1))
	var f := world_root.get_node_or_null(NodePath(fighter_name)) as Fighter
	if f:
		Fx.text_pop(world_root, f.global_position + Vector3.UP * 4.0, "MERRY XMAS! INFINITE NUKES", Color(1.0, 0.3, 0.1), 160, 3.0)
		Fx.burst(world_root, f.global_position + Vector3.UP * 2.0, Color(1, 0.85, 0.2), 80, 12.0, 0.4, 1.0, -4.0)
	Sfx.play(&"ho_ho_ho")
	Sfx.play(&"trumpet_sting")


# ---------------------------------------------------------------- vehicles by Parliament (fighters/core/vehicles)

const PAD_LAYOUT := [["tank", Vector3(-14, 0, 22)], ["tank", Vector3(14, 0, 22)], ["heli", Vector3(-26, 0, 40)],
	["heli", Vector3(26, 0, 40)], ["plane", Vector3(-24, 0, 70)], ["plane", Vector3(24, 0, 70)],
	["trex", Vector3(-48, 0, 30)], ["trex", Vector3(48, 0, 30)], ["ptero", Vector3(-40, 0, 58)], ["ptero", Vector3(40, 0, 58)],
	["bronto", Vector3(0, 0, -8)]]
var pads: Array[Dictionary] = []   ## {node, kind, home: Transform3D, rider: fighter name or ""}


func _spawn_vehicle_pads() -> void:
	var lawn := _parliament_lawn()
	if lawn == Vector3.INF:
		lawn = _spawns[0].origin + Vector3(0, 0, -40)
	var space := world_root.get_world_3d().direct_space_state
	for i in PAD_LAYOUT.size():
		var kind: String = PAD_LAYOUT[i][0]
		var p: Vector3 = lawn + (PAD_LAYOUT[i][1] as Vector3)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 120.0, p + Vector3.DOWN * 120.0, 1))
		if hit:
			p = (hit.position as Vector3) + Vector3.UP * 0.05
		var node := Node3D.new()
		node.name = "VehiclePad_%d" % i
		node.add_child(VehicleKit.build(kind))
		var lbl := Label3D.new()
		lbl.text = "E: %s" % (VehicleKit.SPEC[kind] as Dictionary)["label"]
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 64
		lbl.outline_size = 12
		lbl.pixel_size = 0.01
		lbl.position = Vector3.UP * 4.2
		node.add_child(lbl)
		world_root.add_child(node)
		var home := Transform3D(Basis(Vector3.UP, PI if i % 2 == 0 else 0.0), p)
		node.global_transform = home
		pads.append({"node": node, "kind": kind, "home": home, "rider": ""})


## Nearest free pad within `radius` of `pos` (-1 if none).
func free_pad_near(pos: Vector3, radius: float) -> int:
	var best := -1
	var best_d := radius
	for i in pads.size():
		var d := (pads[i]["node"] as Node3D).global_position.distance_to(pos)
		if str(pads[i]["rider"]) == "" and d < best_d:
			best_d = d
			best = i
	return best


## Fighter pressed E (called on its owner's machine): ask the host to get in / out.
func request_vehicle_toggle(f: Fighter) -> void:
	if f.ko:
		return
	var pad := -1 if f.vehicle != "" else free_pad_near(f.global_position, 9.0)
	if f.vehicle == "" and pad < 0:
		return
	if not Net.is_online() or multiplayer.is_server():
		_host_vehicle(f, pad)
	else:
		_req_vehicle.rpc_id(1, pad)


@rpc("any_peer", "reliable")
func _req_vehicle(pad: int) -> void:
	if not multiplayer.is_server():
		return
	var f: Fighter = fighters.get(multiplayer.get_remote_sender_id())
	if f:
		_host_vehicle(f, pad)


## Host: validate, then everyone applies it.
func _host_vehicle(f: Fighter, pad: int) -> void:
	if f.ko:
		return
	if f.vehicle != "":
		_to_loaded(&"_rpc_vehicle", [String(f.name), f.vehicle_pad, false, f.global_transform])
	elif pad >= 0 and pad < pads.size() and str(pads[pad]["rider"]) == "" 			and (pads[pad]["node"] as Node3D).global_position.distance_to(f.global_position) < 10.0:
		_to_loaded(&"_rpc_vehicle", [String(f.name), pad, true, f.global_transform])


@rpc("authority", "call_local", "reliable")
func _rpc_vehicle(fighter_name: String, pad: int, entering: bool, xf: Transform3D) -> void:
	if pad < 0 or pad >= pads.size():
		return
	var f := world_root.get_node_or_null(NodePath(fighter_name)) as Fighter
	var node := pads[pad]["node"] as Node3D
	print("[session] %s %s the %s (pad %d)" % [fighter_name, "enters" if entering else "leaves", pads[pad]["kind"], pad])
	if entering:
		pads[pad]["rider"] = fighter_name
		node.visible = false
		if f:
			if f.is_local():
				f.global_position = node.global_position + Vector3.UP * 1.0
				f.reset_physics_interpolation()
			f.set_vehicle(str(pads[pad]["kind"]), pad)
		if f == local_fighter and camera:
			var kspec: Dictionary = VehicleKit.SPEC[str(pads[pad]["kind"])]
			camera.distance = float(kspec.get("cam", 12.0 if str(pads[pad]["kind"]) == "tank" else 15.0))
	else:
		pads[pad]["rider"] = ""
		var p := xf.origin
		var hit := world_root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(p + Vector3.UP * 2.0, p + Vector3.DOWN * 400.0, 1))
		if hit:
			p = (hit.position as Vector3) + Vector3.UP * 0.05
		node.global_transform = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y + PI), p)
		node.visible = true
		if f and f.vehicle != "":
			f.set_vehicle("", -1)
		if f == local_fighter and camera:
			camera.distance = 4.8


## The lawn in front of the Centre Block (+Z is south), on the ground.
func _parliament_lawn() -> Vector3:
	var holder := level.find_child("Landmarks", true, false)
	if holder == null:
		return Vector3.INF
	var m := holder.get_node_or_null(NodePath("Centre Block".validate_node_name())) as Node3D
	if m == null:
		return Vector3.INF
	var p := m.global_position + Vector3(0.0, 0.0, 80.0)
	var hit := world_root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(p + Vector3.UP * 250.0, p + Vector3.DOWN * 100.0, 1))
	if hit:
		return (hit.position as Vector3) + Vector3.UP * 0.3
	return Vector3.INF


func _display(fighter_name: String) -> String:
	var s: Dictionary = scores.get(fighter_name, {})
	return str(s.get("display", fighter_name))


@rpc("authority", "call_remote", "reliable")
func _sync_scores(s: Dictionary) -> void:
	scores = s
	scores_changed.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_kill_feed(attacker_display: String, victim_display: String, attacker_color: Color, victim_color: Color) -> void:
	kill_feed.emit(attacker_display, victim_display)
	if hud and hud.has_method("push_ko"):
		hud.call("push_ko", attacker_display, victim_display, attacker_color, victim_color)


func _color_of(fighter_name: String) -> Color:
	if fighter_name == "":
		return Color(0.8, 0.8, 0.8)
	var f := world_root.get_node_or_null(NodePath(fighter_name)) as Fighter
	return f.def.aura_color if f else Color(0.8, 0.8, 0.8)


# ---------------------------------------------------------------- HUD (ui/hud.tscn, Part B), music, match clock

var hud: Node
var combat_overlay: CombatOverlay
var chat: ChatBox
var match_elapsed := 0.0          ## host: seconds since the match started
var npc_riders: Dictionary = {}    ## host: team -> the one NPC allowed to ride vehicles
var _nuke_streak: Dictionary = {}  ## host: KOs since the last nuke, per fighter name
var _skills_label: Label
var pause_menu: PauseMenu
var match_seconds := 300.0     ## --match-time=<s>; 0 = endless sandbox
var _time_left := 0.0
var _clock_acc := 0.0
var _ended := false


func _setup_hud_and_music(args: Dictionary) -> void:
	if args.has("teams"):  # test / quick play: team mode without the menus
		Net.match_settings["teams"] = true
	match_seconds = float(args.get("match-time", str(Net.match_settings.get("match_time", 300))))
	_time_left = match_seconds
	if ResourceLoader.exists("res://ui/hud.tscn"):
		hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
		add_child(hud)
		scores_changed.connect(_push_scores_to_hud)
		if hud.has_method("set_match_time"):
			hud.call("set_match_time", match_seconds if match_seconds > 0.0 else 0.0, match_seconds > 0.0)
	Music.play(&"music_battle", 1.0)


func _push_scores_to_hud() -> void:
	if hud == null or not hud.has_method("set_score"):
		return
	for k in scores:
		var e: Dictionary = scores[k]
		if not bool(e.get("npc", false)):
			hud.call("set_score", int(e.get("peer", 0)), int(e.get("kos", 0)), int(e.get("deaths", 0)))


## Host: count the match down, sync the clock every second, end the match at 0.
func _tick_clock(dt: float) -> void:
	if match_seconds <= 0.0 or _ended:
		return
	_time_left -= dt
	_clock_acc += dt
	if _clock_acc >= 1.0:
		_clock_acc = 0.0
		_to_loaded(&"_rpc_clock", [maxf(_time_left, 0.0)])
	if _time_left <= 0.0:
		_ended = true
		var results: Array = []
		for k in scores:
			var e: Dictionary = scores[k]
			if bool(e.get("npc", false)):
				continue
			var pid := int(e.get("peer", 1))
			var pinfo: Dictionary = Net.players.get(pid, {})
			var f: Fighter = fighters.get(pid)
			results.append({"peer_id": pid, "name": str(pinfo.get("name", Net.local_name)),
				"character_id": String(f.def.id) if f else "", "kos": int(e.get("kos", 0)), "falls": int(e.get("deaths", 0))})
		_to_loaded(&"_rpc_end_match", [results, _outcome()])


@rpc("authority", "call_local", "unreliable_ordered")
func _rpc_clock(t: float) -> void:
	if hud and hud.has_method("set_match_time"):
		hud.call("set_match_time", t, true)


@rpc("authority", "call_local", "reliable")
func _rpc_end_match(results: Array, outcome: Dictionary) -> void:
	print("[session] match over: %s" % [results])
	UiKit.last_results = {"scores": results}
	# Freeze the arena and stop streaming state, so no packet arrives for a fighter that no longer exists.
	for pid in Net.players:
		(Net.players[pid] as Dictionary)["loaded"] = false
	Net.local_loaded = false
	controller.enabled = false
	for k in fighters:
		var f: Fighter = fighters[k]
		if is_instance_valid(f):
			f.set_physics_process(false)
	if local_fighter:
		Fx.text_pop(world_root, local_fighter.global_position + Vector3.UP * 3.0, "TIME!", Color(1.0, 0.85, 0.2), 180, 1.6)
	Sfx.play(&"crowd_cheer")
	Music.play(&"music_menu", 1.5)
	await get_tree().create_timer(1.6).timeout
	await _play_ending(outcome)  # ~15 s inside Parliament (modes/end_cinematic.gd); Esc skips
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var next := UiKit.RESULTS if ResourceLoader.exists(UiKit.RESULTS) else "res://modes/launcher.tscn"
	get_tree().change_scene_to_file(next)


## --cover: key art. All 11 fighters posed on Parliament Hill, Centre Block behind, title on top, no HUD.
func _cover_shot() -> void:
	controller.enabled = false
	for c in get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
	if local_fighter:
		local_fighter.visible = false
	for pd in pads:
		if str(pd["kind"]) != "trex" and str(pd["kind"]) != "ptero":
			(pd["node"] as Node3D).visible = false
	var lawn := _parliament_lawn()
	if lawn == Vector3.INF:
		lawn = _spawns[0].origin
	var props := world_root.get_node_or_null("ChristmasProps")
	if props:  # keep the stage and the camera's view clear
		for n in props.get_children():
			var pn := n as Node3D
			if pn and Vector2(pn.global_position.x - lawn.x, pn.global_position.z - lawn.z).length() < 26.0:
				pn.visible = false
	var ids: Array[String] = ["santa", "grinch", "tungtung", "rudolph", "frosty", "spiderman", "cena", "trump", "kim", "carney", "jensen"]
	var poses: Array[StringName] = [&"Punch_Cross", &"Dance", &"Sword_Attack", &"Spell_Simple_Shoot", &"Idle", &"Punch_Jab",
		&"Dance", &"Idle_Talking", &"Dance", &"Idle", &"Spell_Simple_Shoot"]
	var front: Array[int] = [0, 7, 8, 6, 2]
	var back: Array[int] = [1, 3, 4, 5, 9, 10]
	var space := world_root.get_world_3d().direct_space_state
	for row in 2:
		var idx: Array[int] = front if row == 0 else back
		for i in idx.size():
			var id: String = ids[idx[i]]
			var def := CharacterDef.load_by_id(StringName(id))
			if def.model_scene == null:
				continue
			var m := def.model_scene.instantiate() as Node3D
			world_root.add_child(m)
			var x := (i - (idx.size() - 1) * 0.5) * (2.7 if row == 0 else 2.6)
			var p := lawn + Vector3(x, 0, 3.0 - row * 3.2 - absf(x) * 0.12)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 30, 1))
			if hit:
				p = hit.position
			m.global_position = p
			m.rotation.y = -x * 0.06  # fan out towards the camera
			m.scale = Vector3.ONE * def.model_scale * Fighter.SIZE
			Toon.apply(m)
			var ap := AnimationPlayer.new()
			m.add_child(ap)
			ap.root_node = NodePath("..")
			ap.add_animation_library(&"", FighterAnimator.library())
			var pose: StringName = poses[idx[i]]
			ap.play(pose if ap.has_animation(pose) else &"Idle")
			ap.seek(randf() * 0.6, true)
			Fx.orb(world_root, p + Vector3.UP * 0.05, Color(def.aura_color, 0.25), 1.1, 1.5, 0.25).scale = Vector3(1.0, 0.05, 1.0)
	var cam := Camera3D.new()
	var wide_k := get_viewport().get_visible_rect().size.x / get_viewport().get_visible_rect().size.y
	cam.fov = 56.0 if wide_k >= 1.5 else 68.0  # the narrow itch cover needs a wider lens to fit everyone
	world_root.add_child(cam)
	cam.global_position = lawn + Vector3(0.0, 1.35, 8.6)
	cam.look_at(lawn + Vector3(0.0, 6.0, -40.0))
	cam.current = true
	var xmas := level.find_child("Christmas", true, false)  # presents around the big tree sit right in front of the lens
	if xmas:
		for n in xmas.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.global_position.distance_to(cam.global_position) < 14.0:
				mi.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var box := VBoxContainer.new()
	box.anchor_right = 1.0
	box.offset_top = 40
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.theme = UiKit.theme()  # the menu's heavy title font
	layer.add_child(box)
	var vs := get_viewport().get_visible_rect().size
	var narrow := vs.x / vs.y < 1.5  # itch.io cover (630x500): two lines
	var t := UiKit.title("SUPER SMASH\nOTTAWA" if narrow else "SUPER SMASH OTTAWA", int(vs.y * (0.135 if narrow else 0.122)))
	if narrow:
		t.add_theme_constant_override("line_spacing", -int(vs.y * 0.07))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var sub := UiKit.label("A CHRISTMAS BRAWL ON PARLIAMENT HILL", 38, Color(1, 0.97, 0.88))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_outline_color", Color(0.25, 0.02, 0.04))
	sub.add_theme_constant_override("outline_size", 12)
	box.add_child(sub)


## Host: who won. Teams: most KOs per team (a tie = everyone celebrates). Free for all: the top scorer(s).
func _outcome() -> Dictionary:
	var best := -1
	var best_name := "THE NPCs"
	for k in scores:
		var e: Dictionary = scores[k]
		if int(e.get("kos", 0)) > best:
			best = int(e.get("kos", 0))
			best_name = str(e.get("display", "?"))
	if bool(Net.match_settings.get("teams", false)):
		var tk := [0, 0]
		for k in scores:
			var f := world_root.get_node_or_null(NodePath(str(k))) as Fighter
			if f and f.team >= 0:
				tk[f.team] += int((scores[k] as Dictionary).get("kos", 0))
		return {"winner_team": -3 if tk[0] == tk[1] else (0 if tk[0] > tk[1] else 1), "team_kos": tk}
	var winners: Array = []
	for k in scores:
		var e: Dictionary = scores[k]
		if not bool(e.get("npc", false)) and int(e.get("kos", 0)) == best:
			winners.append(int(e.get("peer", 1)))
	return {"winner_team": -1, "winner_peers": winners, "winner_name": best_name}


## Every peer: play its own ending (win or lose) with its fighter and allies as the cast.
func _play_ending(outcome: Dictionary) -> void:
	var wt := int(outcome.get("winner_team", -1))
	var my_team := local_fighter.team if local_fighter else -1
	var win := false
	if wt == -3:
		win = true
	elif wt >= 0:
		win = my_team == wt
	else:
		win = (outcome.get("winner_peers", []) as Array).has(multiplayer.get_unique_id())
	var cast: Array[String] = []
	if local_fighter:
		cast.append(String(local_fighter.def.id))
		for k in fighters:
			var f: Fighter = fighters[k]
			if cast.size() < 4 and f != local_fighter and local_fighter.is_ally(f) and not cast.has(String(f.def.id)):
				cast.append(String(f.def.id))
	if cast.is_empty():
		cast.append("santa")
	var team_name := func(t: int) -> String: return "TEAM RED" if t == 0 else "TEAM BLUE"
	var title := ""
	if wt >= 0 or wt == -3:
		title = team_name.call(my_team) if win else team_name.call(1 - maxi(my_team, 0))
	else:
		title = (local_fighter.def.display_name.to_upper() if local_fighter else "YOU") if win else str(outcome.get("winner_name", "THE NPCs"))
	var cin := EndCinematic.new()
	add_child(cin)
	cin.play(self, win, cast, title)
	await cin.finished


## Impact feel on every peer: hitstop for the attacker, camera shake for whoever is involved locally.
func _on_damaged(amount: float, info: HitInfo, victim: Fighter) -> void:
	var attacker := world_root.get_node_or_null(NodePath(info.attacker_name)) as Fighter
	if victim == local_fighter and combat_overlay:
		combat_overlay.on_local_hit(attacker, amount)
	if amount >= 1.0:  # MMO-style floating damage numbers
		var big := amount >= 60.0
		Fx.text_pop(world_root, victim.global_position + Vector3(randf_range(-0.6, 0.6), 2.6, randf_range(-0.6, 0.6)),
			"-%d" % int(amount), Color(1.0, 0.35, 0.2) if big else Color(1.0, 0.9, 0.4), 70 if big else 50, 0.7)
	if attacker:
		attacker.add_hitstop(0.06)
	if camera == null:
		return
	if victim == local_fighter:
		camera.add_trauma(0.25 + clampf(amount / 400.0, 0.0, 0.5))
	elif attacker != null and attacker == local_fighter:
		camera.add_trauma(0.12)


func _on_cast(slot: int, f: Fighter) -> void:
	if f == local_fighter and camera and slot == AbilityDef.Slot.ULTIMATE:
		camera.push_in(0.35, 0.8)
		camera.add_trauma(0.3)


## Respawn points on the roofs of famous buildings (super jumps make roofs part of the arena).
func _landmark_roofs() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var holder := level.find_child("Landmarks", true, false)
	if holder == null:
		return out
	var space := world_root.get_world_3d().direct_space_state
	for lm_name in RESPAWN_LANDMARKS:
		var m := holder.get_node_or_null(NodePath(lm_name.validate_node_name())) as Node3D
		if m == null:
			continue
		var q := PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP * 250.0,
			m.global_position + Vector3.DOWN * 50.0, 1)
		var hit := space.intersect_ray(q)
		if hit:
			out.append(Transform3D(Basis(), (hit.position as Vector3) + Vector3.UP * 0.2))
	return out


## Spawn points: the level's SpawnPoint plus a ring around it, all dropped onto the ground.
func _find_spawns() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var sp := level.find_child("SpawnPoint", true, false) as Node3D
	var base := sp.global_transform if sp else Transform3D.IDENTITY
	var lawn := _parliament_lawn()
	if lawn != Vector3.INF:  # start on Parliament Hill, south of the lawn, looking north at the Centre Block
		base = Transform3D(Basis(), lawn + Vector3(0.0, 0.0, 45.0))
	var world := world_root.get_world_3d()
	for i in 8:
		var offset := Vector3(cos(i * TAU / 8.0), 0.0, sin(i * TAU / 8.0)) * (0.0 if i == 0 else 6.0)
		var p := base.origin + offset
		var g: Variant = MapBounds.ground_below(world, p)
		if g != null:
			p = (g as Vector3) + Vector3.UP * 0.1
		out.append(Transform3D(Basis(Vector3.UP, base.basis.get_euler().y), p))
	return out


# ---------------------------------------------------------------- input + UI

func _unhandled_input(event: InputEvent) -> void:
	if pause_menu and pause_menu.visible:
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if chat and chat.is_open():
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		pause_menu.toggle()  # Resume / Restart / Main menu / Quit
		get_viewport().set_input_as_handled()
		return
	if camera:
		camera.handle_input(event)


## OpenStreetMap (ODbL) requires visible credit.
func _show_attribution(text: String) -> void:
	if text.is_empty():
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 4)
	# Bottom centre: the HUD uses the bottom corners (player card, ability slots).
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 6)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	layer.add_child(label)
	add_child(layer)
