class_name CityStyles
extends RefCounted
## Per-building identity, generic for any city. Sources, in priority order:
##   1. game/cities/<city>/landmarks.json  (hand tuned, by OSM id or name_match)
##   2. OSM tags stored in city.json by fetch_city.py: tg {wc, rc, wm, rm, rs, rh, nm, br, op, bt}
##   3. POIs inside the footprint: b["sg"] = [{n, k}]
## style(bi) returns {} for an ordinary building, or {wall: Color, roof: Color, shape: String, rh: float,
## sign: {text, color}, feats: Array, win: float}.

const MATERIAL_WALL := {"brick": Color(0.52, 0.27, 0.2), "stone": Color(0.68, 0.62, 0.52), "sandstone": Color(0.74, 0.6, 0.42),
	"limestone": Color(0.78, 0.74, 0.64), "concrete": Color(0.6, 0.6, 0.58), "glass": Color(0.3, 0.45, 0.55), "metal": Color(0.5, 0.52, 0.55),
	"steel": Color(0.5, 0.52, 0.55), "wood": Color(0.5, 0.36, 0.22), "plaster": Color(0.85, 0.8, 0.7), "stucco": Color(0.85, 0.8, 0.7),
	"granite": Color(0.5, 0.48, 0.47), "marble": Color(0.85, 0.84, 0.8), "cement_block": Color(0.62, 0.62, 0.6), "tiles": Color(0.6, 0.35, 0.28)}
const MATERIAL_ROOF := {"copper": Color(0.33, 0.56, 0.48), "slate": Color(0.28, 0.3, 0.34), "roof_tiles": Color(0.6, 0.28, 0.2), "tiles": Color(0.6, 0.28, 0.2),
	"metal": Color(0.45, 0.48, 0.5), "tin": Color(0.5, 0.52, 0.54), "concrete": Color(0.55, 0.55, 0.54), "glass": Color(0.35, 0.5, 0.58),
	"wood": Color(0.4, 0.3, 0.2), "tar_paper": Color(0.2, 0.2, 0.22), "asphalt": Color(0.2, 0.2, 0.22), "stone": Color(0.6, 0.57, 0.52), "grass": Color(0.3, 0.45, 0.2),
	"eternit": Color(0.5, 0.5, 0.5), "thatch": Color(0.55, 0.45, 0.25)}
## Brand colours (names only, no logo artwork). Matched as substrings of the name slug.
const BRANDS := {"shopify": Color("#95BF47"), "kpmg": Color("#00338D"), "university-of-ottawa": Color("#8F001A"), "universite-d-ottawa": Color("#8F001A"),
	"uottawa": Color("#8F001A"), "deloitte": Color("#86BC25"), "pwc": Color("#D04A02"), "ernst": Color("#FFE600"), "rbc": Color("#005DAA"),
	"scotiabank": Color("#EC111A"), "bmo": Color("#0079C1"), "cibc": Color("#C41F3E"), "telus": Color("#4B286D"), "bell": Color("#0066CC"),
	"rogers": Color("#DA291C"), "microsoft": Color("#00A4EF"), "google": Color("#4285F4"), "amazon": Color("#FF9900"), "ibm": Color("#1F70C1"), "starbucks": Color("#00704A"),
	"tim-hortons": Color("#C8102E"), "mcdonald": Color("#FFC72C"), "nokia": Color("#124191"),
	"government-of-canada": Color("#D52B1E"), "fairmont": Color("#7B1F2B"), "marriott": Color("#A4262C"), "hilton": Color("#104C97"),
	"sheraton": Color("#7A2A5E"), "westin": Color("#7A2A5E"), "holiday-inn": Color("#00753B"), "hyatt": Color("#A6192E")}
## facade override family (facade.gdshader hook): 0 stone, 1 brick, 2 concrete/plaster, 3 glass
const FAMILY := {"stone": 0, "sandstone": 0, "limestone": 0, "granite": 0, "marble": 0, "brick": 1, "concrete": 2, "plaster": 2, "stucco": 2,
	"cement_block": 2, "metal": 2, "steel": 2, "wood": 2, "tiles": 1, "glass": 3}
const FALLBACK_SIGN := Color(0.92, 0.92, 0.9)

var city: String
var d: CityData
var styles: Dictionary = {}          # building index -> style dict
var overrides: Dictionary = {}       # osm id (int) -> hand-tuned entry
var _name_overrides: Array = []


func _init(data: CityData, city_name: String) -> void:
	d = data
	city = city_name
	_load_overrides()
	for bi in d.buildings.size():
		var s := _resolve(bi)
		if not s.is_empty():
			styles[bi] = s
	# one name sign per named complex (OSM maps big buildings as many parts sharing a name): keep the largest part
	var best: Dictionary = {}
	for bi in styles:
		var st: Dictionary = styles[bi]
		if st.has("sign") and not st.has("sign2") and not st.has("hand_sign"):
			var key := slug(str(st["sign"]["text"]))
			if not best.has(key) or d.b_rect[bi].get_area() > d.b_rect[best[key]].get_area():
				best[key] = bi
	for bi in styles:
		var st: Dictionary = styles[bi]
		if st.has("sign") and not st.has("sign2") and not st.has("hand_sign") and best[slug(str(st["sign"]["text"]))] != bi:
			st.erase("sign")


static func slug(s: String) -> String:
	var out := ""
	for ch in s.to_lower().strip_edges():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif out != "" and not out.ends_with("-"):
			out += "-"
	return out.trim_suffix("-")


static func is_brand(text: String) -> bool:
	var sl := slug(text)
	for k in BRANDS:
		if sl.contains(k):
			return true
	return false


static func brand_color(text: String) -> Color:
	var sl := slug(text)
	for k in BRANDS:
		if sl.contains(k):
			return BRANDS[k]
	return FALLBACK_SIGN


func _load_overrides() -> void:
	var path := "res://cities/%s/landmarks.json" % city
	if not FileAccess.file_exists(path):
		return
	var arr: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if arr is Dictionary:
		arr = (arr as Dictionary).get("buildings", [])
	if arr is Array:
		for e in arr:
			if e is Dictionary:
				if e.has("id"):
					overrides[int(e["id"])] = e
				if e.has("name_match"):
					_name_overrides.append(e)


static func parse_color(v: Variant, fallback: Color) -> Color:
	if v is String:
		var s: String = (v as String).strip_edges().to_lower().replace(" ", "_")
		var c := Color.from_string(s, Color(-1, 0, 0))
		if c.r >= 0.0:
			return c
		if s.begins_with("light_"):
			return Color.from_string(s.trim_prefix("light_"), fallback).lightened(0.3)
		if s.begins_with("dark_"):
			return Color.from_string(s.trim_prefix("dark_"), fallback).darkened(0.3)
	return fallback


static func _rank_poi(k: String) -> int:
	if k in ["office", "university", "college", "townhall", "courthouse"]:
		return 3
	return 0


func _resolve(bi: int) -> Dictionary:
	var b: Dictionary = d.buildings[bi]
	var tg: Dictionary = b.get("tg", {})
	var ov: Dictionary = overrides.get(int(b["id"]), {})
	if ov.is_empty() and not _name_overrides.is_empty() and tg.has("nm"):
		for e in _name_overrides:
			if str(tg["nm"]).to_lower().contains(str(e["name_match"]).to_lower()):
				ov = e
				break
	var s := {}
	if tg.has("wc") or tg.has("wm"):
		var base: Color = MATERIAL_WALL.get(str(tg.get("wm", "")), Color(0.6, 0.6, 0.58))
		s["wall"] = parse_color(tg["wc"], base) if tg.has("wc") else base
		s["fam"] = FAMILY.get(str(tg.get("wm", "")), 2)
	if tg.has("rc") or tg.has("rm") or tg.has("rs") or tg.has("rh"):
		var base: Color = MATERIAL_ROOF.get(str(tg.get("rm", "")), Color(0.4, 0.4, 0.42))
		s["roof"] = parse_color(tg["rc"], base) if tg.has("rc") and str(tg.get("rm", "")) != "copper" else base
		s["shape"] = RoofBuilder.canon(str(tg.get("rs", "")))
		if tg.has("rh"):
			s["rh"] = float(tg["rh"])
	# signage: building name / brand, or a POI inside the footprint
	var sign_text := ""
	var sign_rank := 0
	if tg.has("nm") or tg.has("br"):
		var nm := str(tg.get("br", tg.get("nm", "")))
		var kind := str(tg.get("bt", ""))
		if float(b["h"]) >= 14.0 or is_brand(nm) or kind in ["university", "civic", "public", "government", "hotel", "office", "commercial"]:
			sign_text = str(tg.get("nm", nm))
			sign_rank = 2
	for p in b.get("sg", []):
		var pr := _rank_poi(str(p["k"]))
		if is_brand(str(p["n"])):
			pr = 4
		if pr > sign_rank:
			sign_text = str(p["n"])
			sign_rank = pr
	var brands: Array[String] = []
	for pass_i in 2:   # office-type brands (company, consulting, it...) first, then the rest (banks, chains)
		for p in b.get("sg", []):
			var office := str(p["k"]) in ["company", "consulting", "it", "office", "software", "government"]
			if is_brand(str(p["n"])) and brands.size() < 2 and office == (pass_i == 0) and not brands.has(str(p["n"])):
				brands.append(str(p["n"]))
	if brands.size() > 0:
		sign_text = brands[0]
	if sign_text != "" and float(b["h"]) >= 6.0 and d.b_rect[bi].get_area() > 60.0:
		s["sign"] = {"text": sign_text.substr(0, 44), "color": brand_color(sign_text)}
		if brands.size() > 1:
			s["sign2"] = {"text": brands[1].substr(0, 44), "color": brand_color(brands[1])}
	if not ov.is_empty():
		_apply_override(s, ov)
	if not s.is_empty() and not s.has("win"):
		s["win"] = 3.0
	return s


func _apply_override(s: Dictionary, ov: Dictionary) -> void:
	if ov.has("wall"):
		s["wall"] = parse_color(ov["wall"], Color(0.7, 0.65, 0.55))
	if ov.has("roof"):
		s["roof"] = parse_color(ov["roof"], Color(0.35, 0.55, 0.48))
	if ov.has("roof_shape"):
		s["shape"] = RoofBuilder.canon(str(ov["roof_shape"]))
	if ov.has("roof_h"):
		s["rh"] = float(ov["roof_h"])
	if ov.has("windows"):
		s["win"] = float(ov["windows"])
	if ov.has("sign"):
		var sg: Dictionary = ov["sign"]
		s["hand_sign"] = true
		if sg.is_empty():
			s.erase("sign")
		else:
			var txt := str(sg.get("text", ""))
			s["sign"] = {"text": txt, "color": parse_color(sg.get("color", ""), brand_color(txt)), "h": float(sg.get("h", 0.0)),
				"w": float(sg.get("w", 0.0)), "edge": int(sg.get("edge", -1))}
	if ov.has("portico"):
		s["portico"] = ov["portico"]
	if ov.has("features"):
		s["feats"] = ov["features"]
	s["hand"] = true


## Logo texture the user may drop in game/cities/<city>/brands/<slug>.png (never downloaded).
func logo_for(text: String) -> Texture2D:
	var sl := slug(text)
	for cand in [sl, sl.split("-")[0]]:
		var p := "res://cities/%s/brands/%s.png" % [city, cand]
		if cand != "" and ResourceLoader.exists(p):
			return load(p) as Texture2D
	return null
