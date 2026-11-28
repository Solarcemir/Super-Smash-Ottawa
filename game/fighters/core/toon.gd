class_name Toon
extends RefCounted
## Turns the flat glTF materials of a fighter model (charkit colours) into the game's character look.
## Default "realistic" (2026-11-28): PBR per material kind — skin with subsurface scattering, fabric with a
## fine weave normal, glossy leather/hair, metallic gold, wet eyes — no outline, so fighters sit in the
## realistic Ottawa light. "anime" (--char-style=anime): the original toon shader + inverted-hull outline.
## Materials named "eye*" / "glow*" (charkit convention) stay readable/emissive in both styles.

const TOON := preload("res://fighters/core/toon.gdshader")
const OUTLINE := preload("res://fighters/core/outline.gdshader")

static var style := ""                ## "realistic" | "anime"; read from the command line on first use
static var _cache: Dictionary = {}    ## material name + colour -> Material (shared between fighters)
static var _weave: NoiseTexture2D
static var _grain: NoiseTexture2D


static func apply(root: Node) -> void:
	if style == "":
		style = "realistic"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--char-style="):
				style = a.substr(13)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			mi.set_surface_override_material(s, _anime_for(src) if style == "anime" else _pbr_for(src))


static func _src_info(src: Material) -> Array:
	var color := Color(0.8, 0.8, 0.8)
	var rough := 0.6
	var mat_name := ""
	if src:
		mat_name = src.resource_name.to_lower()
		if src is BaseMaterial3D:
			color = (src as BaseMaterial3D).albedo_color
			rough = (src as BaseMaterial3D).roughness
	return [mat_name, color, rough]


static func _is_skin(c: Color) -> bool:
	return c.r > 0.8 and c.g > 0.55 and c.g < 0.88 and c.b > 0.4 and c.b < 0.78 and c.r > c.g and c.g > c.b


static func _noise(cellular: bool, freq: float, bump: float) -> NoiseTexture2D:
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.as_normal_map = true
	t.bump_strength = bump
	t.noise = fn
	return t


static func _pbr_for(src: Material) -> Material:
	var info := _src_info(src)
	var mat_name: String = info[0]
	var color: Color = info[1]
	var rough: float = info[2]
	var key := "pbr|%s|%s" % [mat_name, color.to_html()]
	if _cache.has(key):
		return _cache[key]
	if _weave == null:
		_weave = _noise(false, 0.35, 3.0)    # fabric weave / skin micro-detail
		_grain = _noise(true, 0.06, 6.0)     # wood grain, snow clumps
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.82
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.uv1_triplanar = true                  # charkit parts have no tuned UVs: project in object space
	m.uv1_scale = Vector3.ONE * 6.0
	m.detail_enabled = false
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.6
	if mat_name.begins_with("eye"):
		m.roughness = 0.08 if not mat_name.contains("iris") else 0.25
		m.clearcoat_enabled = true
		m.clearcoat = 0.8
		m.rim = 0.0
		if mat_name.contains("shine"):
			m.emission_enabled = true
			m.emission = Color(1, 1, 1)
			m.emission_energy_multiplier = 1.2
	elif mat_name.begins_with("glow"):
		var gold := color.r > 0.85 and color.g > 0.6 and color.b < 0.45
		if gold:
			m.metallic = 1.0
			m.roughness = 0.28
			m.albedo_color = color.lerp(Color(1.0, 0.8, 0.4), 0.3)
		else:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 1.6
			m.roughness = 0.4
	elif _is_skin(color):
		m.albedo_color = color.darkened(0.05)
		m.roughness = 0.52
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = 0.45
		m.subsurf_scatter_skin_mode = true
		m.normal_enabled = true
		m.normal_texture = _weave
		m.normal_scale = 0.12
		m.rim = 0.25
	elif mat_name.contains("hair") or mat_name.contains("swoop") or mat_name.contains("brow") or mat_name.contains("tuft"):
		m.roughness = 0.42
		m.anisotropy_enabled = true
		m.anisotropy = 0.6
		m.normal_enabled = true
		m.normal_texture = _weave
		m.normal_scale = 0.6
		m.uv1_scale = Vector3(30.0, 2.0, 30.0)
	elif rough < 0.3:  # leather jackets, belts, shoes, glasses
		m.roughness = 0.24
		m.clearcoat_enabled = true
		m.clearcoat = 0.35
		m.normal_enabled = true
		m.normal_texture = _weave
		m.normal_scale = 0.15
	elif mat_name.contains("wood") or mat_name.contains("bat") or mat_name.contains("tung") or mat_name.contains("stick"):
		m.roughness = 0.78
		m.normal_enabled = true
		m.normal_texture = _grain
		m.normal_scale = 0.8
		m.uv1_scale = Vector3(2.0, 10.0, 2.0)
	elif mat_name.contains("snow") or mat_name.contains("fur"):
		m.roughness = 0.9  # matte packed snow; screen-space SSS left dark blotches on the big snowballs
		m.albedo_color = color.darkened(0.12)  # snow albedo near 1.0 blows out in the golden sun
		m.rim = 0.08
	else:  # cloth: suits, coats, tees, denim
		m.roughness = clampf(rough + 0.25, 0.7, 0.92)
		m.normal_enabled = true
		m.normal_texture = _weave
		m.normal_scale = 0.35
		m.uv1_scale = Vector3.ONE * 14.0
		m.rim = 0.3  # fabric sheen
	_cache[key] = m
	return m


static func _anime_for(src: Material) -> Material:
	var info := _src_info(src)
	var mat_name: String = info[0]
	var color: Color = info[1]
	var key := "%s|%s" % [mat_name, color.to_html()]
	if _cache.has(key):
		return _cache[key]
	var special := mat_name.begins_with("eye") or mat_name.begins_with("glow")
	var m := ShaderMaterial.new()
	m.shader = TOON
	m.set_shader_parameter("albedo", color)
	if special:
		# Eyes stay crisp and readable in any light.
		m.set_shader_parameter("emission_strength", 0.85)
		m.set_shader_parameter("shade_level", 1.0)
		m.set_shader_parameter("rim_strength", 0.0)
	else:
		var ol := ShaderMaterial.new()
		ol.shader = OUTLINE
		ol.set_shader_parameter("outline_color", Color(color.r * 0.2, color.g * 0.18, color.b * 0.22))
		m.next_pass = ol
	_cache[key] = m
	return m
