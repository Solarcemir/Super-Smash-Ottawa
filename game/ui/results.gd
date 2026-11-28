extends Control
## Results: ranking by KOs (then fewest falls) from UiKit.last_results, Rematch / Main menu.
## The session (modes/sandbox_mode.gd) fills UiKit.last_results then calls UiKit.go(UiKit.RESULTS).

var _net: Node


func _ready() -> void:
	UiKit.setup_screen(self)
	_net = UiKit.net()
	UiKit.add_backdrop(self)
	var v := UiKit.column(self, 1000)

	var scores: Array = UiKit.last_results.get("scores", [])
	if scores.is_empty():
		scores = _sample()
	scores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("kos", 0)) != int(b.get("kos", 0)):
			return int(a.get("kos", 0)) > int(b.get("kos", 0))
		return int(a.get("falls", 0)) < int(b.get("falls", 0)))

	var winner: Dictionary = scores[0]
	var wi: Dictionary = UiKit.character(str(winner.get("character_id", "")))
	var card := CharacterCard.new()
	card.show_character(str(winner.get("character_id", "")))
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(220, 245)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(card)
	var t := UiKit.title("%s WINS!" % str(winner.get("name", "?")).to_upper(), 84)
	v.add_child(t)
	var sub := UiKit.label("as %s" % wi.get("name", "?"), 28, _bright(wi.get("c1", UiKit.ICE)))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)

	var panel := PanelContainer.new()
	var list := VBoxContainer.new()
	panel.add_child(list)
	var head := HBoxContainer.new()
	for h: String in ["#", "Player", "Fighter", "KOs", "Falls"]:
		var l := UiKit.label(h, 18, Color(1, 1, 1, 0.5))
		l.custom_minimum_size.x = 90 if h in ["#", "KOs", "Falls"] else (240 if h == "Player" else 340)
		head.add_child(l)
	list.add_child(head)
	var place := 1
	for s: Dictionary in scores:
		var info: Dictionary = UiKit.character(str(s.get("character_id", "")))
		var row := HBoxContainer.new()
		var medal: Color = [UiKit.GOLD, Color(0.8, 0.85, 0.9), Color(0.85, 0.55, 0.3)][place - 1] if place <= 3 else Color.WHITE
		for cell: Array in [[str(place), 90, medal], [str(s.get("name", "?")), 240, Color.WHITE],
				[str(info.get("name", "?")), 340, _bright(info.get("c1", Color.WHITE))],
				[str(s.get("kos", 0)), 90, Color.WHITE], [str(s.get("falls", 0)), 90, Color(1, 1, 1, 0.7)]]:
			var l := UiKit.label(cell[0], 26, cell[2])
			l.custom_minimum_size.x = cell[1]
			row.add_child(l)
		list.add_child(row)
		place += 1
	v.add_child(panel)

	var btns := HBoxContainer.new()
	var again := UiKit.button("Rematch", _rematch, 300)
	var menu := UiKit.button("Main menu", _menu, 300)
	for b: Button in [again, menu]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btns.add_child(b)
	v.add_child(btns)
	UiKit.hint_bar(self, "A / Enter  select")
	UiKit.fade_in(self)
	again.grab_focus.call_deferred()


## Fighter colour made light enough to read on the dark panel.
static func _bright(c: Color) -> Color:
	var out := c.lightened(0.35)
	if out.get_luminance() < 0.55:
		out = out.lightened(0.55 - out.get_luminance())
	return out


func _rematch() -> void:
	_net.set_ready(false)
	UiKit.go(UiKit.CHARACTER_SELECT)


func _menu() -> void:
	_net.leave()
	UiKit.go(UiKit.MAIN_MENU)


## Shown when the screen is opened directly (no match played yet).
func _sample() -> Array:
	return [
		{"peer_id": 1, "name": "Player", "character_id": "santa", "kos": 7, "falls": 2},
		{"peer_id": 7, "name": "Elf", "character_id": "frosty", "kos": 5, "falls": 4},
		{"peer_id": 9, "name": "NPC", "character_id": "tungtung", "kos": 2, "falls": 6},
	]
