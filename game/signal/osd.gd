extends Control
## Camera overlays drawn on the feed's low-res OSD canvas (mixed in by the shader after the lens).
## Styles: "fpv" (Betaflight-style analog OSD), "bodycam", "dashcam", "none".
## Reads telemetry from the rig when available; shows demo values otherwise.

var feed: Node  # provides signal_quality, rig, geo_origin, geo_valid
var style := "fpv"
var _font: SystemFont
const SIZE := 22
const SMALL := 17
const OUTLINE := 5
const M_PER_DEG_LAT := 110540.0
const M_PER_DEG_LON_EQ := 111320.0


func _ready() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Consolas", "Lucida Console", "Courier New", "monospace"])
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE  # crisp 1-bit glyphs like a MAX7456
	_font.hinting = TextServer.HINTING_LIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_d: float) -> void:
	queue_redraw()


func _txt(pos: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, fsize := SIZE, col := Color(0.96, 0.96, 0.92)) -> void:
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		p.x -= w
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		p.x -= w * 0.5
	draw_string_outline(_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, OUTLINE, Color(0, 0, 0, 0.85))
	draw_string(_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw() -> void:
	if style == "none":
		return
	var sz := size
	if sz.x < 10.0:
		sz = Vector2(960, 540)
	var sig: float = 1.0
	var rig: Node = null
	if feed:
		sig = feed.get("signal_quality")
		rig = feed.get("rig")
	var tel := {}
	if rig and is_instance_valid(rig) and rig.has_method("get_telemetry"):
		tel = rig.get_telemetry()
	var blink := int(Time.get_ticks_msec() / 350.0) % 2 == 0
	match style:
		"bodycam":
			_draw_bodycam(sz, tel, rig, blink)
		"dashcam":
			_draw_dashcam(sz, tel, rig, blink)
		_:
			_draw_fpv(sz, tel, sig, blink)
	# Rig warnings from the physics kit (e.g. "CRASH"), centred above the middle.
	var warn: String = tel.get("warning", "")
	if not warn.is_empty() and blink:
		_txt(Vector2(sz.x * 0.5, sz.y * 0.38), warn, HORIZONTAL_ALIGNMENT_CENTER)


# ---------------------------------------------------------------- styles

func _draw_fpv(sz: Vector2, tel: Dictionary, sig: float, blink: bool) -> void:
	var mx := sz.x * 0.07
	var my := sz.y * 0.08
	var alt: float = tel.get("alt_m", 12.0)
	var spd: float = tel.get("speed_ms", 0.0)
	var thr: float = tel.get("throttle", 0.0)
	var ft: float = tel.get("flight_time_s", Time.get_ticks_msec() / 1000.0)
	var bat: float = tel.get("battery_v", 15.8)
	# top-left: link quality
	_txt(Vector2(mx, my + SIZE), "RSSI %02d" % int(round(sig * 99.0)))
	# left / right middle: speed and altitude, mirrored
	_txt(Vector2(mx, sz.y * 0.5 + SIZE * 0.35), "%3.0f KMH" % (spd * 3.6))
	_txt(Vector2(sz.x - mx, sz.y * 0.5 + SIZE * 0.35), "ALT %4.1fM" % alt, HORIZONTAL_ALIGNMENT_RIGHT)
	# bottom: battery, throttle, timer
	var by := sz.y - my
	var low_bat := bat < 14.0
	if not low_bat or blink:
		_txt(Vector2(mx, by), "%4.1fV" % bat)
	_txt(Vector2(sz.x * 0.5, by), "THR %3d%%" % int(thr * 100.0), HORIZONTAL_ALIGNMENT_CENTER)
	_txt(Vector2(sz.x - mx, by), "%02d:%02d" % [int(ft) / 60, int(ft) % 60], HORIZONTAL_ALIGNMENT_RIGHT)
	# crosshair
	var c := sz * 0.5
	var col := Color(0.96, 0.96, 0.92)
	var segs := [[Vector2(-10, 0), Vector2(-3, 0)], [Vector2(3, 0), Vector2(10, 0)], [Vector2(0, -10), Vector2(0, -3)], [Vector2(0, 3), Vector2(0, 10)]]
	for seg in segs:
		draw_line(c + seg[0], c + seg[1], Color(0, 0, 0, 0.85), 4.0)
		draw_line(c + seg[0], c + seg[1], col, 2.0)
	# warnings, blinking
	if sig < 0.35 and blink:
		_txt(Vector2(sz.x * 0.5, sz.y * 0.72), "LOW SIGNAL", HORIZONTAL_ALIGNMENT_CENTER)
	if low_bat and blink:
		_txt(Vector2(sz.x * 0.5, sz.y * 0.72 + SIZE * 1.4), "LOW BATTERY", HORIZONTAL_ALIGNMENT_CENTER)


func _draw_bodycam(sz: Vector2, tel: Dictionary, rig: Node, blink: bool) -> void:
	var mx := sz.x * 0.035
	var my := sz.y * 0.06
	# Body cameras stamp date/time and the unit id in a corner, small and plain.
	_txt(Vector2(sz.x - mx, my), _timestamp("-", "T", true), HORIZONTAL_ALIGNMENT_RIGHT, SMALL)
	_txt(Vector2(sz.x - mx, my + SMALL * 1.3), "UNIT BC-0417", HORIZONTAL_ALIGNMENT_RIGHT, SMALL)
	if blink:
		_txt(Vector2(mx, my), "● REC", HORIZONTAL_ALIGNMENT_LEFT, SMALL, Color(1.0, 0.25, 0.2))
	var gps := _gps_text(rig)
	if not gps.is_empty():
		_txt(Vector2(mx, sz.y - my), gps, HORIZONTAL_ALIGNMENT_LEFT, SMALL)


func _draw_dashcam(sz: Vector2, tel: Dictionary, rig: Node, blink: bool) -> void:
	var mx := sz.x * 0.03
	var by := sz.y - sz.y * 0.045
	var spd: float = tel.get("speed_ms", 0.0)
	# Dashcams burn a single info strip along the bottom.
	draw_rect(Rect2(0, by - SMALL * 1.1, sz.x, SMALL * 1.6), Color(0, 0, 0, 0.35))
	_txt(Vector2(mx, by), _timestamp("/", " ", false), HORIZONTAL_ALIGNMENT_LEFT, SMALL)
	_txt(Vector2(sz.x * 0.5, by), "%3d KM/H" % int(round(spd * 3.6)), HORIZONTAL_ALIGNMENT_CENTER, SMALL)
	var gps := _gps_text(rig)
	if not gps.is_empty():
		_txt(Vector2(sz.x - mx, by), gps, HORIZONTAL_ALIGNMENT_RIGHT, SMALL)
	if blink:
		_txt(Vector2(mx, sz.y * 0.07), "● REC", HORIZONTAL_ALIGNMENT_LEFT, SMALL, Color(1.0, 0.25, 0.2))


# ---------------------------------------------------------------- helpers

func _timestamp(date_sep: String, mid: String, with_zone: bool) -> String:
	var d := Time.get_datetime_dict_from_system()
	var s := "%04d%s%02d%s%02d%s%02d:%02d:%02d" % [d.year, date_sep, d.month, date_sep, d.day, mid, d.hour, d.minute, d.second]
	if with_zone:
		var bias: int = Time.get_time_zone_from_system().get("bias", 0)
		s += " %s%02d%02d" % ["+" if bias >= 0 else "-", absi(bias) / 60, absi(bias) % 60]
	return s


## Real latitude/longitude of the rig when the level is a real city (feed.geo_origin = centre lat/lon).
func _gps_text(rig: Node) -> String:
	if feed == null or not feed.get("geo_valid") or rig == null or not (rig is Node3D):
		return ""
	var o: Vector2 = feed.get("geo_origin")
	var p := (rig as Node3D).global_position
	var lat := o.x - p.z / M_PER_DEG_LAT
	var lon := o.y + p.x / (M_PER_DEG_LON_EQ * cos(deg_to_rad(o.x)))
	return "%s%.5f %s%.5f" % ["N" if lat >= 0.0 else "S", absf(lat), "E" if lon >= 0.0 else "W", absf(lon)]
