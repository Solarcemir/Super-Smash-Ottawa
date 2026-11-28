class_name Toon
extends RefCounted
## Replaces the flat glTF materials of a fighter model with the anime toon shader + outline.
## Materials named "eye*" / "glow*" (charkit convention) become unshaded/emissive and skip the outline.

const TOON := preload("res://fighters/core/toon.gdshader")
const OUTLINE := preload("res://fighters/core/outline.gdshader")

static var _cache: Dictionary = {}  ## material name + colour -> ShaderMaterial (shared between fighters)


static func apply(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			mi.set_surface_override_material(s, _toon_for(src))


static func _toon_for(src: Material) -> Material:
	var color := Color(0.8, 0.8, 0.8)
	var mat_name := ""
	if src:
		mat_name = src.resource_name.to_lower()
		if src is BaseMaterial3D:
			color = (src as BaseMaterial3D).albedo_color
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
