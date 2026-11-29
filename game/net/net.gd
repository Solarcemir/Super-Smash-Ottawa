extends Node
## Net autoload (T0.3): multiplayer session over ENet (docs/ARCHITECTURE.md "Multiplayer model").
## UI (Part B) uses: host(), join(), leave(), set_character(), set_ready(), start_session(), players,
## lan_code / internet_code, and the signals below. The session scene calls report_loaded().
## The host owns the players list and broadcasts it. Join codes encode ip:port (see encode_code()).

signal player_joined(peer_id: int)
signal player_left(peer_id: int)
signal players_changed
signal connected                       ## client: connected and registered
signal connection_failed(reason: String)
signal session_started                 ## everyone: switching to the session scene
signal peer_loaded(peer_id: int)       ## host only: a peer finished loading the session scene
signal codes_changed                   ## lan_code / internet_code updated (UPnP finished)

const DEFAULT_PORT := 7777
const MAX_PLAYERS := 8
const SESSION_SCENE := "res://modes/session.tscn"
const UPNP_DESC := "SuperSmashOttawa"
## Bump when any @rpc signature changes: peers with a different protocol are refused with a clear message
## (otherwise Godot only logs "rpc node checksum failed" and the game desyncs).
const PROTOCOL := 8
const NAME_MAX := 20

var players: Dictionary = {}           ## peer_id -> {"name": String, "character_id": String, "ready": bool}
var local_name := "Player"
var local_character := "santa"
var local_ready := false
var lan_code := ""
var internet_code := ""
## Security: OFF by default — hosting opens no port on the router (LAN / VPN play only). --upnp turns it on.
var use_upnp := false
## Host-only match options set in the character select (session reads them when spawning NPCs).
var match_settings := {"npc_ids": [], "npc_team": {}, "npc_random": 4, "carney": true, "match_time": 300, "teams": false}
var local_team := -1  ## team mode: 0 red (left) / 1 blue (right); -1 = let the host balance

var _port := DEFAULT_PORT
var _upnp: UPNP
var _upnp_thread: Thread


func _ready() -> void:
	if "--upnp" in OS.get_cmdline_user_args():
		use_upnp = true
	if "--no-upnp" in OS.get_cmdline_user_args():
		use_upnp = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(func() -> void: _fail("could not reach the host"))
	multiplayer.server_disconnected.connect(func() -> void:
		_fail("the host left")
		leave())  # back to offline so the game keeps running cleanly


func is_online() -> bool:
	if not multiplayer.has_multiplayer_peer() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return false
	return multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return is_online() and multiplayer.is_server()


func character_of(peer_id: int) -> String:
	var p: Dictionary = players.get(peer_id, {})
	return str(p.get("character_id", local_character))


# ---------------------------------------------------------------- host / join / leave

func host(port := DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		_fail("can't open port %d (%s)" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	_port = port
	players = {1: _local_info()}
	lan_code = encode_code(_lan_ip(), port)
	internet_code = ""
	players_changed.emit()
	codes_changed.emit()
	if use_upnp:
		_upnp_thread = Thread.new()
		_upnp_thread.start(_upnp_open.bind(port))
	return OK


## address: an IPv4/hostname or a join code from encode_code().
func join(address: String, port := DEFAULT_PORT) -> Error:
	leave()
	var target := address.strip_edges()
	var decoded := decode_code(target)
	if not decoded.is_empty():
		target = decoded.ip
		port = decoded.port
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target, port)
	if err != OK:
		_fail("can't connect to %s:%d (%s)" % [target, port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func leave() -> void:
	if _upnp:
		_upnp.delete_port_mapping(_port, "UDP")
		_upnp = null
	if multiplayer.has_multiplayer_peer() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()  # also cancels a pending connection attempt
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	local_loaded = false
	players.clear()
	players_changed.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if _upnp:
			_upnp.delete_port_mapping(_port, "UDP")
			_upnp = null


# ---------------------------------------------------------------- lobby

func set_character(char_id: String) -> void:
	local_character = char_id
	_push_local_info()


## Team mode: pick red (0, left) or blue (1, right). The host validates and syncs it with the player list.
func set_team(t: int) -> void:
	local_team = clampi(t, -1, 1)
	if is_online() and not is_host():
		_req_team.rpc_id(1, local_team)
	else:
		_push_local_info()
		players_changed.emit()


@rpc("any_peer", "reliable")
func _req_team(t: int) -> void:
	if not multiplayer.is_server():
		return
	var pid := multiplayer.get_remote_sender_id()
	if players.has(pid) and t >= -1 and t <= 1:
		(players[pid] as Dictionary)["team"] = t
		_sync_players.rpc(players)
		players_changed.emit()


## Host: send the match settings (mode, duration, NPC picks) to everyone so their screens show them.
func push_settings() -> void:
	if is_host():
		_rpc_settings.rpc(match_settings)


@rpc("authority", "call_remote", "reliable")
func _rpc_settings(ms: Dictionary) -> void:
	match_settings = ms
	players_changed.emit()


func team_of(peer_id: int) -> int:
	var p: Dictionary = players.get(peer_id, {})
	return int(p.get("team", local_team if peer_id == my_peer_id() else -1))


func set_ready(ready_state: bool) -> void:
	local_ready = ready_state
	_push_local_info()


func set_player_name(n: String) -> void:
	local_name = n
	_push_local_info()


## Host only: everyone loads the session scene.
func start_session() -> void:
	if is_host():
		_start.rpc()
	elif not is_online():
		session_started.emit()
		get_tree().change_scene_to_file.call_deferred(SESSION_SCENE)


## Called by the session scene when it is ready to receive fighters.
func report_loaded() -> void:
	local_loaded = true
	if not is_online() or is_host():
		if is_host():
			players[1] = _local_info()
			_sync_players.rpc(players)
		peer_loaded.emit(1)
	else:
		_loaded.rpc_id(1)


## UI compatibility (ui/ uses these; same API as ui/dev/net_stub.gd).
func my_peer_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1


func get_join_code() -> String:
	return internet_code if not internet_code.is_empty() else lan_code


func all_ready() -> bool:
	if players.is_empty():
		return false
	for pid in players:
		if not bool((players[pid] as Dictionary).get("ready", false)):
			return false
	return true


## Peers that finished loading the session (fighters only stream state to these).
func is_loaded(peer_id: int) -> bool:
	var p: Dictionary = players.get(peer_id, {})
	return bool(p.get("loaded", false))


var local_loaded := false


func _local_info() -> Dictionary:
	return {"name": local_name, "character_id": local_character, "ready": local_ready, "loaded": local_loaded, "team": local_team}


func _push_local_info() -> void:
	if not is_online():
		return
	if is_host():
		players[1] = _local_info()
		_sync_players.rpc(players)
		players_changed.emit()
	else:
		_register.rpc_id(1, local_name, local_character, local_ready, PROTOCOL)


# ---------------------------------------------------------------- RPCs

@rpc("any_peer", "reliable")
func _register(n: String, char_id: String, ready_state: bool, protocol: int) -> void:
	if not multiplayer.is_server():
		return
	var pid := multiplayer.get_remote_sender_id()
	if protocol != PROTOCOL:
		_refuse(pid, "different game version (host %d, you %d): both need the same build / git pull" % [PROTOCOL, protocol])
		return
	n = _clean_name(n)
	if not valid_character(char_id):
		char_id = "santa"
	var is_new := not players.has(pid)
	var was_loaded := is_loaded(pid)
	var old_team := int((players.get(pid, {}) as Dictionary).get("team", -1))
	players[pid] = {"name": n, "character_id": char_id, "ready": ready_state, "loaded": was_loaded, "team": old_team}
	_sync_players.rpc(players)
	players_changed.emit()
	if is_new:
		player_joined.emit(pid)


@rpc("authority", "call_remote", "reliable")
func _sync_players(p: Dictionary) -> void:
	var was_new := players.is_empty()
	players = p
	players_changed.emit()
	if was_new:
		connected.emit()


@rpc("authority", "call_local", "reliable")
func _start() -> void:
	session_started.emit()
	get_tree().change_scene_to_file.call_deferred(SESSION_SCENE)


@rpc("any_peer", "reliable")
func _loaded() -> void:
	if not multiplayer.is_server():
		return
	var pid := multiplayer.get_remote_sender_id()
	if players.has(pid):
		(players[pid] as Dictionary)["loaded"] = true
		_sync_players.rpc(players)
		players_changed.emit()
	peer_loaded.emit(pid)


# ---------------------------------------------------------------- multiplayer signals

func _on_peer_connected(_pid: int) -> void:
	pass  # wait for _register (it carries name + character)


func _on_peer_disconnected(pid: int) -> void:
	if players.erase(pid):
		if multiplayer.is_server():
			_sync_players.rpc(players)
		players_changed.emit()
		player_left.emit(pid)


func _on_connected_to_server() -> void:
	_register.rpc_id(1, local_name, local_character, local_ready, PROTOCOL)


## Host: tell a peer why, then drop it.
func _refuse(pid: int, reason: String) -> void:
	push_warning("[Net] refused peer %d: %s" % [pid, reason])
	_refused.rpc_id(pid, reason)
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if multiplayer.has_multiplayer_peer() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(pid))


@rpc("authority", "reliable")
func _refused(reason: String) -> void:
	_fail("host refused: " + reason)
	leave()


## Only real roster folders (no paths): a peer can't make the host load arbitrary resources.
static func valid_character(id: String) -> bool:
	if id.is_empty() or id.length() > 24 or not id.is_valid_identifier():
		return false
	return ResourceLoader.exists("res://fighters/roster/%s/character.tres" % id)


static func _clean_name(n: String) -> String:
	var out := ""
	for ch in n.strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			out += ch
	out = out.substr(0, NAME_MAX).strip_edges()
	return out if not out.is_empty() else "Player"


func _fail(reason: String) -> void:
	push_warning("[Net] " + reason)
	connection_failed.emit(reason)


# ---------------------------------------------------------------- join codes + UPnP

const _ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"  ## Crockford base32 (no I L O U)


## ip:port -> "XXXXX-XXXXX" (10 chars, 50 bits; 48 used).
static func encode_code(ip: String, port: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var v := 0
	for p in parts:
		v = (v << 8) | (int(p) & 0xFF)
	v = (v << 16) | (port & 0xFFFF)
	var s := ""
	for i in 10:
		s = _ALPHABET[v & 31] + s
		v >>= 5
	return s.substr(0, 5) + "-" + s.substr(5)


## "XXXXX-XXXXX" -> {"ip": String, "port": int}, or {} if it isn't a code.
static func decode_code(code: String) -> Dictionary:
	var s := code.to_upper().replace("-", "").replace(" ", "")
	if s.length() != 10:
		return {}
	var v := 0
	for ch in s:
		var idx := _ALPHABET.find(ch)
		if idx < 0:
			return {}
		v = (v << 5) | idx
	var port := v & 0xFFFF
	v >>= 16
	var ip := "%d.%d.%d.%d" % [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF]
	return {"ip": ip, "port": port}


func _lan_ip() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			return a
	return "127.0.0.1"


## Runs in a thread: discovery blocks for ~2 s.
func _upnp_open(port: int) -> void:
	var upnp := UPNP.new()
	var ok := upnp.discover(2000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS
	if ok:
		var gw := upnp.get_gateway()
		ok = gw != null and gw.is_valid_gateway() \
			and upnp.add_port_mapping(port, port, UPNP_DESC, "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
	var public_ip := upnp.query_external_address() if ok else ""
	call_deferred("_upnp_done", upnp if ok else null, public_ip, port)


## Main thread: store the mapping (removed on leave/exit) and publish the internet join code.
func _upnp_done(upnp: UPNP, public_ip: String, port: int) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if upnp == null or public_ip.is_empty():
		push_warning("[Net] UPnP unavailable: friends outside the LAN need port %d forwarded (UDP) or a VPN like Tailscale" % port)
		return
	_upnp = upnp
	internet_code = encode_code(public_ip, port)
	codes_changed.emit()
