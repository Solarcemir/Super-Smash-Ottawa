class_name Fx
extends RefCounted
## Splashy VFX building blocks for abilities (both parts use these; richer scenes can live in vfx/).
## Everything is procedural (no textures to import) and emissive, so the scene glow makes it bloom.
## All helpers spawn under `parent` (usually the world root: `caster.get_parent()`) at world positions
## and free themselves. Cheap: a few GPU particle systems and meshes per call.

static var _soft: GradientTexture2D
static var _mats: Dictionary = {}


## Soft round sprite for particles.
## Jam tuning (2026-11-28): every ability effect is bigger and splashier (particles, rings, explosions).
const SPLASH := 1.35


static func soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.35, Color(1, 1, 1, 0.8))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


## Additive unshaded glow material (cached per colour/energy).
static func glow_material(color: Color, energy := 2.0, billboard := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%s" % [color.to_html(), energy, billboard]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	m.vertex_color_use_as_albedo = billboard
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.albedo_texture = soft_texture()
	_mats[key] = m
	return m


## Lit, saturated material for solid ability props (walls, toys, gifts) — glow_material() is for light/energy.
static func solid_material(color: Color, emission := 0.12) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.45
	m.metallic_specular = 0.6
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func _free_after(n: Node, t: float) -> void:
	n.get_tree().create_timer(t).timeout.connect(n.queue_free)


## One-shot particle burst. spread 180 = sphere; dir = main direction.
static func burst(parent: Node, pos: Vector3, color: Color, amount := 40, speed := 8.0, size := 0.35,
		life := 0.6, gravity := -6.0, spread := 180.0, dir := Vector3.UP) -> GPUParticles3D:
	var p := _particles(color, int(amount * SPLASH), speed * 1.2, size * 1.25, life * 1.15, gravity, spread, dir)
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	_free_after(p, life + 0.5)
	return p


static func _particles(color: Color, amount: int, speed: float, size: float, life: float, gravity: float,
		spread: float, dir: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, gravity, 0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_min = size * 0.5
	pm.scale_max = size
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 1.0))
	ramp.set_color(1, Color(color.r * 0.6, color.g * 0.6, color.b * 0.6, 0.0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var sc := Curve.new()
	sc.add_point(Vector2(0, 1))
	sc.add_point(Vector2(1, 0.2))
	var st := CurveTexture.new()
	st.curve = sc
	pm.scale_curve = st
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = glow_material(Color.WHITE, 1.5, true)  # moderate: additive white on snow blows out fast
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Continuous emitter attached to a node (trail of a projectile, aura around a fighter). Freed with it.
static func trail(node: Node3D, color: Color, amount := 30, size := 0.25, life := 0.5, spread := 25.0) -> GPUParticles3D:
	var p := _particles(color, int(amount * 1.3), 1.5, size * 1.3, life * 1.2, 0.0, spread, Vector3.UP)
	p.one_shot = false
	p.explosiveness = 0.0
	node.add_child(p)
	p.position = Vector3.ZERO
	p.emitting = true
	return p


## Brief point-light flash.
static func flash(parent: Node, pos: Vector3, color: Color, energy := 8.0, radius := 12.0, time := 0.35) -> void:
	energy *= 1.2
	radius *= 1.3
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = radius
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time).set_ease(Tween.EASE_OUT)
	_free_after(l, time + 0.1)


## Expanding glowing shockwave ring on the ground (or tilted with `basis`).
static func ring(parent: Node, pos: Vector3, color: Color, radius_end := 8.0, time := 0.45, thickness := 0.25,
		basis := Basis()) -> void:
	radius_end *= SPLASH
	thickness *= 1.3
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 1.0 - thickness
	t.outer_radius = 1.0
	t.rings = 32
	t.ring_segments = 6
	mi.mesh = t
	mi.material_override = glow_material(color, 3.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = Transform3D(basis, pos)
	mi.scale = Vector3(0.3, 0.15, 0.3)
	var mat := (mi.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	mi.material_override = mat
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(radius_end, 0.4, radius_end), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, time)
	_free_after(mi, time + 0.1)


## Glowing sphere (orb, explosion core, dome). Returns it so callers can animate/attach it.
static func orb(parent: Node, pos: Vector3, color: Color, radius := 0.5, energy := 2.5, alpha := 0.9) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 24
	s.rings = 12
	mi.mesh = s
	var m := glow_material(Color(color.r, color.g, color.b, alpha), energy).duplicate() as StandardMaterial3D
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos
	return mi


## Explosion: core orb that pops and fades + burst + ring + light + shake.
static func explosion(parent: Node, pos: Vector3, color: Color, radius := 3.0, secondary := Color.WHITE) -> void:
	radius *= SPLASH
	var core := orb(parent, pos, color, radius * 0.35, 3.5)
	var m := core.material_override as StandardMaterial3D
	var tw := core.create_tween()
	tw.tween_property(core, "scale", Vector3.ONE * 2.6, 0.3).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.35)
	_free_after(core, 0.45)
	burst(parent, pos, color, 70, radius * 5.0, 0.6, 0.8, -8.0)
	burst(parent, pos, secondary, 30, radius * 3.0, 0.3, 0.5, -2.0)
	ring(parent, pos + Vector3.UP * 0.1, color, radius * 2.2, 0.5)
	flash(parent, pos + Vector3.UP, color, 10.0, radius * 6.0, 0.5)
	shake(parent, pos, 0.5, radius * 8.0)


## Straight beam between two points (laser, web line, nose beam).
static func beam(parent: Node, from: Vector3, to: Vector3, color: Color, width := 0.15, time := 0.2,
		energy := 3.0) -> MeshInstance3D:
	width *= 1.4
	energy *= 1.15
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = width
	c.bottom_radius = width
	c.height = 1.0
	c.radial_segments = 10
	c.rings = 1
	mi.mesh = c
	mi.material_override = glow_material(color, energy).duplicate()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	set_beam(mi, from, to)
	if time > 0.0:
		var m := mi.material_override as StandardMaterial3D
		var tw := mi.create_tween()
		tw.tween_property(m, "albedo_color:a", 0.0, time)
		_free_after(mi, time + 0.05)
	return mi


static func set_beam(mi: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var d := to - from
	var len := maxf(d.length(), 0.01)
	var y := d / len
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.global_transform = Transform3D(Basis(x, y * len, z), (from + to) * 0.5)


## Floating text that pops, rises and fades ("HOME RUN!", "-0.25%", "NAUGHTY").
static func text_pop(parent: Node, pos: Vector3, text: String, color: Color, size := 96, time := 1.1) -> void:
	size = int(size * 1.2)
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 18
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.006
	parent.add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.3
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * 1.15, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector3.ONE, 0.1)
	tw.parallel().tween_property(l, "global_position", pos + Vector3.UP * 1.5, time)
	tw.parallel().tween_property(l, "modulate:a", 0.0, time * 0.5).set_delay(time * 0.5)
	_free_after(l, time + 0.2)


## Camera shake for every local action camera near pos (falls off with distance).
static func shake(node: Node, pos: Vector3, strength := 0.3, radius := 30.0) -> void:
	for c in node.get_tree().get_nodes_in_group("action_camera"):
		var cam := c as ActionCamera
		if cam and cam.target:
			var d := cam.target.global_position.distance_to(pos)
			if d < radius:
				cam.add_trauma(strength * (1.0 - d / radius))


## Hit spark used on every landed hit (Fighter calls it): colour of the attacker, size by damage.
static func hit_spark(parent: Node, pos: Vector3, color: Color, damage: float) -> void:
	var k := clampf(damage / 150.0, 0.4, 2.5)
	burst(parent, pos, color, int(18 * k) + 10, 9.0 * k, 0.35 * k, 0.35, -4.0)
	burst(parent, pos, Color(1, 1, 0.9), 8, 12.0 * k, 0.18 * k, 0.2, 0.0)
	flash(parent, pos, color, 4.0 * k, 6.0 * k, 0.15)
	if damage >= 120.0:
		ring(parent, pos, color, 2.5 * k, 0.3, 0.2, Basis(Vector3.RIGHT, PI * 0.5))


## One-shot 3D sound at a fixed world position, in the same world as the fighters (the camera feed
## renders in its own World3D, so the audio/ pool in the root world would not be heard there).
static func sound(parent: Node, id: StringName, pos: Vector3, volume_db := 0.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var anchor := Node3D.new()
	parent.add_child(anchor)
	anchor.global_position = pos
	var p := Sfx.play_attached(id, anchor, volume_db, 0.08)
	if p == null:
		anchor.queue_free()
	else:
		p.finished.connect(anchor.queue_free)


## Compiles every effect's shaders up front (the first use of each would otherwise hitch mid-fight):
## spawns one of each at `pos` — put it just under the ground in front of the camera — and lets them die.
static func prewarm(parent: Node, pos: Vector3) -> void:
	var c := Color(1.0, 0.5, 0.2)
	burst(parent, pos, c, 8, 6.0, 0.3, 0.3, 0.0)
	burst(parent, pos, c, 8, 6.0, 0.3, 0.3, -9.0, 180.0)
	burst(parent, pos, c, 8, 6.0, 0.3, 0.3, 0.0, 40.0, Vector3.FORWARD)
	ring(parent, pos, c, 2.0, 0.3)
	ring(parent, pos, c, 2.0, 0.3, 0.2, Basis(Vector3.RIGHT, PI * 0.5))
	beam(parent, pos, pos + Vector3.FORWARD, c, 0.1, 0.3, 3.0)
	explosion(parent, pos, c, 2.0, Color.WHITE)
	flash(parent, pos, c, 2.0, 3.0, 0.2)
	hit_spark(parent, pos, c, 50.0)
	text_pop(parent, pos, "!", c, 40, 0.3)
	var o := orb(parent, pos, c, 0.3, 2.0)
	_free_after(o, 0.4)
	var dark := orb(parent, pos, Color(0.05, 0.04, 0.03, 0.8), 0.5, 0.0, 0.8)
	_free_after(dark, 0.4)
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = pos
	trail(holder, c, 10, 0.2, 0.3)
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.material_override = solid_material(c, 0.2)
	holder.add_child(box)
	_free_after(holder, 0.5)
