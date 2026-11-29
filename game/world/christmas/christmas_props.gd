class_name ChristmasProps
extends RefCounted
## Giant absurd Christmas props around the play area (Parliament Hill by default): presents (solid, you can
## jump on the big ones), striped candy canes, shiny ornaments, snowmen, lollipops, gingerbread men.
## Smooth meshes + PBR (glossy candy, metallic ornaments). Deterministic seed: every peer places the same props
## (each peer simulates its own fighter against them). ChristmasProps.scatter(world, center) from the session.

const COUNT := 260
const RADIUS := 170.0
const RIBBON := [Color(1, 0.82, 0.2), Color(0.95, 0.95, 0.95), Color(0.85, 0.1, 0.15), Color(0.2, 0.7, 0.3)]
const PAPER := [Color(0.85, 0.08, 0.12), Color(0.12, 0.55, 0.25), Color(0.15, 0.3, 0.85), Color(0.75, 0.2, 0.75),
	Color(1.0, 0.75, 0.15), Color(0.95, 0.95, 0.97), Color(0.1, 0.6, 0.7)]

static var _stripe: ShaderMaterial


static func scatter(world: Node3D, center: Vector3, seed_value := 1225) -> Node3D:
	var root := Node3D.new()
	root.name = "ChristmasProps"
	world.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var space := world.get_world_3d().direct_space_state
	var placed := 0
	var tries := 0
	while placed < COUNT and tries < COUNT * 6:
		tries += 1
		var a := rng.randf() * TAU
		var r := lerpf(18.0, RADIUS, sqrt(rng.randf()))
		var p := center + Vector3(cos(a) * r, 0.0, sin(a) * r)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 200.0, p + Vector3.DOWN * 200.0, 1))
		if hit.is_empty():
			continue
		var g: Vector3 = hit.position
		var n: Vector3 = hit.normal
		if n.y < 0.85:
			continue  # walls, steep slopes
		var yaw := rng.randf() * TAU
		var kind := rng.randf()
		var node: Node3D
		if kind < 0.42:
			node = _present(rng, rng.randf_range(0.8, 3.6) if rng.randf() < 0.8 else rng.randf_range(4.0, 7.0))
		elif kind < 0.6:
			node = _candy_cane(rng.randf_range(3.0, 7.5))
		elif kind < 0.74:
			node = _ornament(rng, rng.randf_range(1.0, 2.6))
		elif kind < 0.84:
			node = _snowman(rng.randf_range(2.0, 4.5))
		elif kind < 0.93:
			node = _lollipop(rng, rng.randf_range(2.5, 5.0))
		else:
			node = _gingerbread(rng.randf_range(2.5, 5.0))
		root.add_child(node)
		node.global_transform = Transform3D(Basis(Vector3.UP, yaw), g)
		placed += 1
	print("[christmas] %d giant props around %s" % [placed, center.snapped(Vector3.ONE)])
	return root


static func _mat(col: Color, rough := 0.5, metal := 0.0, clear := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if clear > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clear
	return m


static func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _solid(parent: Node3D, shape: Shape3D, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)
	parent.add_child(body)


static func _present(rng: RandomNumberGenerator, s: float) -> Node3D:
	var n := Node3D.new()
	var size := Vector3(s * rng.randf_range(0.8, 1.2), s * rng.randf_range(0.7, 1.1), s * rng.randf_range(0.8, 1.2))
	var paper := _mat(PAPER[rng.randi() % PAPER.size()], 0.35, 0.0, 0.4)
	var rib := _mat(RIBBON[rng.randi() % RIBBON.size()], 0.25, 0.3, 0.6)
	var box := BoxMesh.new()
	box.size = size
	_mesh(n, box, paper, Vector3(0, size.y * 0.5, 0))
	var bx := BoxMesh.new()
	bx.size = Vector3(size.x + 0.04, size.y + 0.04, s * 0.14)
	_mesh(n, bx, rib, Vector3(0, size.y * 0.5, 0))
	var bz := BoxMesh.new()
	bz.size = Vector3(s * 0.14, size.y + 0.04, size.z + 0.04)
	_mesh(n, bz, rib, Vector3(0, size.y * 0.5, 0))
	var loop := TorusMesh.new()  # the bow: two tilted loops
	loop.inner_radius = s * 0.1
	loop.outer_radius = s * 0.22
	for side in [-1.0, 1.0]:
		_mesh(n, loop, rib, Vector3(side * s * 0.16, size.y + s * 0.12, 0), Vector3(0, 0, PI * 0.5 + side * 0.5))
	var shape := BoxShape3D.new()
	shape.size = size
	_solid(n, shape, Vector3(0, size.y * 0.5, 0))
	return n


static func _stripes() -> ShaderMaterial:
	if _stripe == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
uniform vec4 a : source_color = vec4(0.9, 0.05, 0.1, 1.0);
uniform vec4 b : source_color = vec4(0.98, 0.98, 0.98, 1.0);
uniform float bands = 9.0;
void fragment() {
	float s = step(0.5, fract(UV.y * bands + UV.x * 2.0));
	ALBEDO = mix(a.rgb, b.rgb, s);
	ROUGHNESS = 0.18;
	SPECULAR = 0.7;
	CLEARCOAT = 0.8;
}"""
		_stripe = ShaderMaterial.new()
		_stripe.shader = sh
	return _stripe


static func _candy_cane(h: float) -> Node3D:
	var n := Node3D.new()
	var r := h * 0.06
	var stick := CylinderMesh.new()
	stick.top_radius = r
	stick.bottom_radius = r
	stick.height = h
	stick.radial_segments = 24
	_mesh(n, stick, _stripes(), Vector3(0, h * 0.5, 0))
	var hook_r := h * 0.16  # the crook: 7 short segments around a half circle
	var seg := CylinderMesh.new()
	seg.top_radius = r
	seg.bottom_radius = r
	seg.height = hook_r * 0.5
	seg.radial_segments = 20
	for i in 7:
		var t := PI * (i + 0.5) / 7.0
		var p := Vector3(hook_r - cos(t) * hook_r, h + sin(t) * hook_r, 0)
		_mesh(n, seg, _stripes(), p, Vector3(0, 0, -t + PI * 0.5 - PI * 0.5))
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	_solid(n, shape, Vector3(0, h * 0.5, 0))
	return n


static func _ornament(rng: RandomNumberGenerator, rad: float) -> Node3D:
	var n := Node3D.new()
	var sph := SphereMesh.new()
	sph.radius = rad
	sph.height = rad * 2.0
	sph.radial_segments = 40
	sph.rings = 20
	_mesh(n, sph, _mat(PAPER[rng.randi() % PAPER.size()], 0.08, 0.9, 1.0), Vector3(0, rad, 0))
	var cap := CylinderMesh.new()
	cap.top_radius = rad * 0.22
	cap.bottom_radius = rad * 0.26
	cap.height = rad * 0.3
	_mesh(n, cap, _mat(Color(0.85, 0.7, 0.3), 0.2, 1.0), Vector3(0, rad * 2.05, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = rad * 0.08
	ring.outer_radius = rad * 0.16
	_mesh(n, ring, _mat(Color(0.85, 0.7, 0.3), 0.2, 1.0), Vector3(0, rad * 2.3, 0), Vector3(PI * 0.5, 0, 0))
	var shape := SphereShape3D.new()
	shape.radius = rad
	_solid(n, shape, Vector3(0, rad, 0))
	return n


static func _snowman(h: float) -> Node3D:
	var n := Node3D.new()
	var snow := _mat(Color(0.93, 0.95, 1.0), 0.85)
	var coal := _mat(Color(0.05, 0.05, 0.06), 0.4)
	var radii: Array[float] = [h * 0.22, h * 0.16, h * 0.11]
	var y := 0.0
	for i in 3:
		var rr: float = radii[i]
		var sph := SphereMesh.new()
		sph.radius = rr
		sph.height = rr * 2.0
		_mesh(n, sph, snow, Vector3(0, y + rr * 0.9, 0))
		y += rr * 1.7
	var head_y: float = y - radii[2] * 0.75
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = h * 0.025
	nose.height = h * 0.12
	_mesh(n, nose, _mat(Color(1, 0.45, 0.08), 0.5), Vector3(0, head_y, -radii[2] - h * 0.04), Vector3(-PI * 0.5, 0, 0))
	var hat := CylinderMesh.new()
	hat.top_radius = h * 0.08
	hat.bottom_radius = h * 0.08
	hat.height = h * 0.14
	_mesh(n, hat, coal, Vector3(0, y + h * 0.03, 0))
	var brim := CylinderMesh.new()
	brim.top_radius = h * 0.13
	brim.bottom_radius = h * 0.13
	brim.height = h * 0.015
	_mesh(n, brim, coal, Vector3(0, y - h * 0.04, 0))
	var shape := CapsuleShape3D.new()
	shape.radius = radii[0]
	shape.height = maxf(h * 0.9, radii[0] * 2.0)
	_solid(n, shape, Vector3(0, h * 0.45, 0))
	return n


static func _lollipop(rng: RandomNumberGenerator, h: float) -> Node3D:
	var n := Node3D.new()
	var stick := CylinderMesh.new()
	stick.top_radius = h * 0.025
	stick.bottom_radius = h * 0.025
	stick.height = h
	_mesh(n, stick, _mat(Color(0.97, 0.97, 0.95), 0.4), Vector3(0, h * 0.5, 0))
	var disc := CylinderMesh.new()
	disc.top_radius = h * 0.24
	disc.bottom_radius = h * 0.24
	disc.height = h * 0.06
	disc.radial_segments = 40
	var sw := _stripes().duplicate() as ShaderMaterial
	sw.set_shader_parameter("a", PAPER[rng.randi() % PAPER.size()])
	sw.set_shader_parameter("bands", 4.0)
	_mesh(n, disc, sw, Vector3(0, h + h * 0.2, 0), Vector3(PI * 0.5, 0, 0))
	return n


static func _gingerbread(h: float) -> Node3D:
	var n := Node3D.new()
	var dough := _mat(Color(0.62, 0.36, 0.17), 0.75)
	var icing := _mat(Color(0.98, 0.98, 0.98), 0.3, 0.0, 0.5)
	var t := h * 0.12
	var parts := [[Vector3(0, h * 0.82, 0), Vector3(h * 0.17, h * 0.17, t * 0.5)], [Vector3(0, h * 0.5, 0), Vector3(h * 0.2, h * 0.26, t * 0.5)],
		[Vector3(-h * 0.24, h * 0.56, 0), Vector3(h * 0.16, h * 0.07, t * 0.45)], [Vector3(h * 0.24, h * 0.56, 0), Vector3(h * 0.16, h * 0.07, t * 0.45)],
		[Vector3(-h * 0.1, h * 0.17, 0), Vector3(h * 0.08, h * 0.17, t * 0.45)], [Vector3(h * 0.1, h * 0.17, 0), Vector3(h * 0.08, h * 0.17, t * 0.45)]]
	for part: Array in parts:
		var sph := SphereMesh.new()
		sph.radius = 1.0
		sph.height = 2.0
		_mesh(n, sph, dough, part[0], Vector3.ZERO, part[1])
	for i in 3:
		var b := SphereMesh.new()
		b.radius = h * 0.025
		b.height = h * 0.05
		_mesh(n, b, _mat(Color(0.9, 0.1, 0.15), 0.3, 0.0, 0.6), Vector3(0, h * (0.58 - i * 0.09), -t * 0.5))
	for side in [-1.0, 1.0]:
		var e := SphereMesh.new()
		e.radius = h * 0.022
		e.height = h * 0.044
		_mesh(n, e, icing, Vector3(side * h * 0.06, h * 0.86, -t * 0.5))
	var shape := BoxShape3D.new()
	shape.size = Vector3(h * 0.4, h * 0.95, t)
	_solid(n, shape, Vector3(0, h * 0.48, 0))
	return n
