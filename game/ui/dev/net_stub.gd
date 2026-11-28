extends Node
## Local stand-in for the Net autoload (T0.3) so the UI flow works before networking exists.
## UiKit.net() returns the real /root/Net when it is registered, otherwise this.
## Same public API the UI relies on; the extra methods below are the UI's proposal for T0.3:
##   set_player_name(name), set_character(id), set_ready(bool), start_session() [host only],
##   get_join_code(), is_host(), my_peer_id(), signal connection_failed(reason).
## When hosting, a fake "Elf" player joins after a moment, picks a fighter and readies up,
## so the whole Menu -> Host -> Select -> Start path can be clicked through by one person.

signal player_joined(peer_id: int)
signal player_left(peer_id: int)
signal players_changed
signal session_started
signal connection_failed(reason: String)

var players: Dictionary = {}   # {peer_id: {name, character_id, ready}}
var _me := 0
var _host := false
var _name := "Player"
var _code := ""


func host(port := 7777) -> Error:
	leave()
	_host = true
	_me = 1
	_code = "STUB-%04d" % (port % 10000)
	players[1] = {"name": _name, "character_id": "", "ready": false}
	players_changed.emit()
	get_tree().create_timer(1.2).timeout.connect(_fake_join)
	return OK


func join(address: String, port := 7777) -> Error:
	leave()
	if address.strip_edges().is_empty():
		connection_failed.emit.call_deferred("Enter a join code or IP address")
		return ERR_INVALID_PARAMETER
	_host = false
	_me = 2
	_code = address
	players[1] = {"name": "Host (stub)", "character_id": "santa", "ready": true}
	players[2] = {"name": _name, "character_id": "", "ready": false}
	player_joined.emit.call_deferred(2)
	players_changed.emit.call_deferred()
	return OK


func leave() -> void:
	players.clear()
	_me = 0
	_host = false
	players_changed.emit()


func set_player_name(n: String) -> void:
	_name = n if not n.strip_edges().is_empty() else "Player"
	if players.has(_me):
		(players[_me] as Dictionary)["name"] = _name
		players_changed.emit()


func set_character(id: String) -> void:
	if players.has(_me):
		(players[_me] as Dictionary)["character_id"] = id
		players_changed.emit()


func set_ready(r: bool) -> void:
	if players.has(_me):
		(players[_me] as Dictionary)["ready"] = r
		players_changed.emit()
		# In the stub the "host" starts as soon as a joining client readies.
		if r and not _host:
			get_tree().create_timer(1.0).timeout.connect(func() -> void: session_started.emit())


func start_session() -> void:
	if _host:
		session_started.emit()


func all_ready() -> bool:
	if players.is_empty():
		return false
	for p: Dictionary in players.values():
		if not p["ready"] or str(p["character_id"]).is_empty():
			return false
	return true


func get_join_code() -> String:
	return _code


func is_host() -> bool:
	return _host


func my_peer_id() -> int:
	return _me


func _fake_join() -> void:
	if not _host or players.has(7):
		return
	players[7] = {"name": "Elf (stub)", "character_id": "", "ready": false}
	player_joined.emit(7)
	players_changed.emit()
	get_tree().create_timer(1.5).timeout.connect(func() -> void:
		if players.has(7):
			(players[7] as Dictionary)["character_id"] = "frosty"
			(players[7] as Dictionary)["ready"] = true
			players_changed.emit())
