class_name Vfx
extends RefCounted
## Shared helpers and resource cache for the game/vfx effects (see game/vfx/README.md).
## Materials, meshes and particle process materials are built once per process and shared by every
## spawned effect; per-spawn colour goes through `instance uniform tint`, so spawning allocates nodes
## only (no new materials, no shader recompiles).

enum Shape { GLOW, STAR, STREAK, RING, FIRE, GLINT, SHARD }
enum Bill { NONE, CAMERA, VELOCITY }

const SH_ADD: Shader = preload("res://vfx/shaders/vfx_particle_add.gdshader")
const SH_MIX: Shader = preload("res://vfx/shaders/vfx_particle_mix.gdshader")
const SH_RING: Shader = preload("res://vfx/shaders/vfx_ring.gdshader")
const SH_BEAM: Shader = preload("res://vfx/shaders/vfx_beam.gdshader")
const SH_TRAIL: Shader = preload("res://vfx/shaders/vfx_trail.gdshader")
const SH_AURA: Shader = preload("res://vfx/shaders/vfx_aura.gdshader")

## Global quality knob: multiplies every particle count (settings menu / performance pass).
static var particle_density: float = 1.0
## Global brightness multiplier for the photosensitivity option (0.5 = calmer flashes).
static var flash_scale: float = 1.0

static var _cache: Dictionary = {}


## Additive two-tone sprite material (vfx_particle_add.gdshader), cached by its parameters.
static func add_mat(shape: Shape, billboard: Bill, energy: float, core_white: float = 0.85, erode: float = 0.0, star_points: float = 8.0) -> ShaderMaterial:
	var key: String = "add|%d|%d|%.2f|%.2f|%.2f|%.1f" % [shape, billboard, energy, core_white, erode, star_points]
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = SH_ADD
	m.set_shader_parameter("shape", int(shape))
	m.set_shader_parameter("billboard", int(billboard))
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("core_white", core_white)
	m.set_shader_parameter("erode", erode)
	m.set_shader_parameter("star_points", star_points)
	_cache[key] = m
	return m


## Alpha-blended cel-lit puff material (smoke, dust, snow).
static func mix_mat(shape: int, brightness: float, shadow: Color, erode: float = 0.6) -> ShaderMaterial:
	var key: String = "mix|%d|%.2f|%s|%.2f" % [shape, brightness, shadow.to_html(), erode]
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = SH_MIX
	m.set_shader_parameter("shape", shape)
	m.set_shader_parameter("brightness", brightness)
	m.set_shader_parameter("shadow_color", shadow)
	m.set_shader_parameter("erode", erode)
	_cache[key] = m
	return m


## Shockwave ring material (vfx_ring.gdshader).
static func ring_mat(billboard: bool, thickness: float, distortion: float, energy: float, breakup: float = 0.45) -> ShaderMaterial:
	var key: String = "ring|%s|%.3f|%.3f|%.2f|%.2f" % [billboard, thickness, distortion, energy, breakup]
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = SH_RING
	m.set_shader_parameter("billboard", billboard)
	m.set_shader_parameter("thickness", thickness)
	m.set_shader_parameter("distortion", distortion)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("breakup", breakup)
	_cache[key] = m
	return m


static func shader_mat(key: String, shader: Shader, params: Dictionary) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var m := ShaderMaterial.new()
	m.shader = shader
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	_cache[key] = m
	return m


static func quad(w: float, h: float) -> QuadMesh:
	var key: String = "quad|%.3f|%.3f" % [w, h]
	if _cache.has(key):
		return _cache[key] as QuadMesh
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	_cache[key] = q
	return q


## Flat quad lying on the XZ plane (UV radius 1 = edge), for ground rings and glows.
static func plane(size: float) -> PlaneMesh:
	var key: String = "plane|%.3f" % size
	if _cache.has(key):
		return _cache[key] as PlaneMesh
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	_cache[key] = q
	return q


static func curve(points: PackedVector2Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.width = 64
	t.curve = c
	return t


static func ramp(colors: PackedColorArray, offsets: PackedFloat32Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var t := GradientTexture1D.new()
	t.width = 64
	t.gradient = g
	return t


## Returns `pm` scaled in space by `s` (velocities, sizes, emission volume, gravity). Cached per
## 0.1 step of scale, so repeated spawns at the same scale never allocate.
static func scaled(pm: ParticleProcessMaterial, s: float) -> ParticleProcessMaterial:
	var q: float = snappedf(clampf(s, 0.1, 20.0), 0.1)
	if absf(q - 1.0) < 0.05:
		return pm
	var key: String = "pm|%d|%.1f" % [pm.get_instance_id(), q]
	if _cache.has(key):
		return _cache[key] as ParticleProcessMaterial
	var d := pm.duplicate() as ParticleProcessMaterial
	d.initial_velocity_min *= q
	d.initial_velocity_max *= q
	d.radial_velocity_min *= q
	d.radial_velocity_max *= q
	d.gravity *= q
	d.damping_min *= q
	d.damping_max *= q
	d.scale_min *= q
	d.scale_max *= q
	d.emission_sphere_radius *= q
	d.emission_box_extents *= q
	d.emission_ring_radius *= q
	d.emission_ring_inner_radius *= q
	d.emission_ring_height *= q
	_cache[key] = d
	return d


## Adds a GPUParticles3D under `parent` using shared resources. One-shot bursts by default.
static func particles(parent: Node3D, pm: ParticleProcessMaterial, mesh: Mesh, mat: Material, amount: int,
		lifetime: float, tint: Color, s: float = 1.0, explosiveness: float = 1.0, one_shot: bool = true,
		local_coords: bool = false) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.process_material = scaled(pm, s)
	gp.draw_pass_1 = mesh
	gp.material_override = mat
	gp.amount = maxi(1, roundi(float(amount) * particle_density))
	gp.lifetime = lifetime
	gp.one_shot = one_shot
	gp.explosiveness = explosiveness
	gp.randomness = 0.3
	gp.local_coords = local_coords
	gp.fixed_fps = 0
	gp.interpolate = false
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var e: float = 10.0 * maxf(s, 0.5)
	gp.visibility_aabb = AABB(Vector3(-e, -e, -e), Vector3(e, e, e) * 2.0)
	parent.add_child(gp)
	gp.set_instance_shader_parameter("tint", tint)
	gp.emitting = true
	return gp


## Adds a MeshInstance3D quad/plane with a shared material; animate it with instance uniforms.
static func sprite(parent: Node3D, mesh: Mesh, mat: Material, tint: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.set_instance_shader_parameter("tint", tint)
	return mi


## Short-lived coloured light flash (no shadows). Returns it so the caller can fade `light_energy`.
static func flash_light(parent: Node3D, color: Color, energy: float, light_range: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy * flash_scale
	l.omni_range = light_range
	l.omni_attenuation = 1.5
	l.shadow_enabled = false
	l.light_specular = 0.3
	parent.add_child(l)
	return l


## Saturates / brightens a character colour for HDR use (keeps the hue, pushes chroma).
static func vivid(c: Color, sat_boost: float = 0.15) -> Color:
	var out := Color.from_hsv(c.h, clampf(c.s + sat_boost, 0.0, 1.0), maxf(c.v, 0.85), c.a)
	return out


## Ease-out curve used for expanding rings and flashes.
static func ease_out(t: float, power: float = 3.0) -> float:
	return 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), power)
