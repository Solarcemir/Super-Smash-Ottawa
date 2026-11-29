class_name DinoKit
extends Node3D
## Christmas dinosaurs you can ride (VehicleKit kinds "trex", "ptero", "bronto"): smooth procedural bodies
## (ellipsoids, capsules, cones), Christmas gear (Santa hats, scarves, string lights, a decorated tree and
## presents on the brontosaurus), and procedural animation driven by the rider's velocity: legs swing,
## tail sways, neck bobs, wings flap. Built by VehicleKit.build(kind); the node animates itself.

var kind := ""
var _legs: Array[Node3D] = []
var _tail: Node3D
var _neck: Node3D
var _wings: Array[Node3D] = []
var _t := 0.0
var _last_pos := Vector3.ZERO


static func make(p_kind: String) -> DinoKit:
	var d := DinoKit.new()
	d.kind = p_kind
	d.name = "VehicleMesh"
	match p_kind:
		"trex":
			d._build_trex()
		"ptero":
			d._build_ptero()
		"bronto":
			d._build_bronto()
	return d


func _process(dt: float) -> void:
	var speed := 0.0
	if dt > 0.0:
		speed = Vector2(global_position.x - _last_pos.x, global_position.z - _last_pos.z).length() / dt
	_last_pos = global_position
	var gait := clampf(speed / 8.0, 0.0, 1.6)
	_t += dt * (2.0 + gait * 4.0)
	for i in _legs.size():
		var ph := _t + (PI if i % 2 == 1 else 0.0) + (PI * 0.5 if i >= 2 else 0.0)
		_legs[i].rotation.x = sin(ph) * 0.55 * minf(gait, 1.0)
	if _tail:
		_tail.rotation.y = sin(_t * 0.6) * (0.25 + 0.1 * gait)
	if _neck:
		_neck.rotation.x = sin(_t * 1.2) * 0.06 * (1.0 + gait)
	for i in _wings.size():
		_wings[i].rotation.z = (1.0 if i == 0 else -1.0) * sin(_t * 2.2) * 0.6


# ---------------------------------------------------------------- building blocks

static func _skin(col: Color, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.rim_enabled = true
	m.rim = 0.2
	return m


func _blob(parent: Node3D, pos: Vector3, radii: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 32
	s.rings = 16
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = radii
	parent.add_child(mi)
	return mi


func _cone(parent: Node3D, pos: Vector3, r0: float, r1: float, h: float, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = 24
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _santa_hat(parent: Node3D, pos: Vector3, s: float, tilt := Vector3(0.4, 0, 0.3)) -> void:
	var red := _skin(Color(0.85, 0.06, 0.1), 0.6)
	var fur := _skin(Color(0.97, 0.97, 0.97), 0.95)
	var h := _pivot(parent, pos)
	h.rotation = tilt
	_cone(h, Vector3(0, s * 0.55, 0), s * 0.5, 0.02, s * 1.1, red)
	var trim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = s * 0.42
	tor.outer_radius = s * 0.6
	trim.mesh = tor
	trim.material_override = fur
	h.add_child(trim)
	_blob(h, Vector3(0, s * 1.12, 0), Vector3.ONE * s * 0.16, fur)


func _lights(parent: Node3D, from: Vector3, to: Vector3, n: int, droop := 0.4) -> void:
	var cols := [Color(1, 0.2, 0.2), Color(0.2, 1, 0.3), Color(0.3, 0.5, 1), Color(1, 0.85, 0.2), Color(1, 0.4, 0.9)]
	for i in n:
		var t := float(i) / float(maxi(n - 1, 1))
		var p := from.lerp(to, t) + Vector3.DOWN * droop * sin(t * PI)
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i % cols.size()]
		m.emission_enabled = true
		m.emission = cols[i % cols.size()]
		m.emission_energy_multiplier = 3.0
		_blob(parent, p, Vector3.ONE * 0.12, m)


# ---------------------------------------------------------------- the three dinosaurs (they face -Z)

func _build_trex() -> void:
	var skin := _skin(Color(0.3, 0.45, 0.22))
	var belly := _skin(Color(0.75, 0.7, 0.5))
	var root := _pivot(self, Vector3(0, 0, 0))
	_blob(root, Vector3(0, 3.4, 0.3), Vector3(1.4, 1.5, 2.4), skin, Vector3(-0.25, 0, 0))   # body
	_blob(root, Vector3(0, 3.0, -0.9), Vector3(1.0, 1.1, 1.0), belly)                          # chest
	_neck = _pivot(root, Vector3(0, 4.4, -1.6))
	_blob(_neck, Vector3(0, 0.6, -0.6), Vector3(0.75, 0.9, 0.9), skin, Vector3(0.6, 0, 0))    # neck
	_blob(_neck, Vector3(0, 1.3, -1.6), Vector3(0.85, 0.8, 1.4), skin)                         # head
	_blob(_neck, Vector3(0, 0.85, -1.75), Vector3(0.75, 0.3, 1.2), belly)                      # jaw
	for s in [-1.0, 1.0]:  # eyes + teeth
		_blob(_neck, Vector3(s * 0.55, 1.6, -2.1), Vector3.ONE * 0.13, _skin(Color(1, 0.85, 0.1), 0.2))
		for k in 4:
			_cone(_neck, Vector3(s * 0.45, 1.0, -2.6 + k * 0.3), 0.07, 0.0, 0.3, _skin(Color(0.98, 0.98, 0.95), 0.3), Vector3(PI, 0, 0))
	_santa_hat(_neck, Vector3(0, 2.05, -1.4), 0.7)
	var scarf := MeshInstance3D.new()  # red scarf around the neck
	var tor := TorusMesh.new()
	tor.inner_radius = 0.7
	tor.outer_radius = 1.0
	scarf.mesh = tor
	scarf.material_override = _skin(Color(0.85, 0.1, 0.12), 0.8)
	scarf.position = Vector3(0, 0.35, -0.4)
	scarf.rotation = Vector3(0.9, 0, 0)
	_neck.add_child(scarf)
	_tail = _pivot(root, Vector3(0, 3.5, 2.4))
	_cone(_tail, Vector3(0, 0, 2.2), 1.0, 0.15, 4.6, skin, Vector3(PI * 0.5 + 0.15, 0, 0))
	_lights(_tail, Vector3(0, 0.9, 0.0), Vector3(0, 0.3, 4.2), 8, 0.1)
	for s in [-1.0, 1.0]:
		var leg := _pivot(root, Vector3(s * 0.9, 3.0, 0.5))
		_blob(leg, Vector3(0, -0.9, 0), Vector3(0.6, 1.2, 0.75), skin)
		_cone(leg, Vector3(0, -2.2, 0.15), 0.35, 0.28, 1.6, skin)
		_blob(leg, Vector3(0, -3.0, -0.3), Vector3(0.45, 0.2, 0.75), skin)
		_legs.append(leg)
		_blob(root, Vector3(s * 0.8, 3.3, -1.5), Vector3(0.15, 0.45, 0.15), skin, Vector3(0.8, 0, 0))  # tiny arms


func _build_ptero() -> void:
	var skin := _skin(Color(0.55, 0.35, 0.25))
	var wing := _skin(Color(0.6, 0.25, 0.2), 0.8)
	wing.cull_mode = BaseMaterial3D.CULL_DISABLED
	var root := _pivot(self, Vector3(0, 1.6, 0))
	_blob(root, Vector3(0, 0, 0), Vector3(0.7, 0.6, 1.6), skin)
	_neck = _pivot(root, Vector3(0, 0.3, -1.3))
	_blob(_neck, Vector3(0, 0.4, -0.5), Vector3(0.35, 0.35, 0.8), skin, Vector3(0.5, 0, 0))
	_blob(_neck, Vector3(0, 0.75, -1.2), Vector3(0.4, 0.4, 0.6), skin)
	_cone(_neck, Vector3(0, 0.7, -2.1), 0.22, 0.0, 1.6, _skin(Color(0.95, 0.75, 0.3), 0.4), Vector3(-PI * 0.5, 0, 0))  # beak
	_cone(_neck, Vector3(0, 1.1, -0.6), 0.2, 0.0, 1.3, skin, Vector3(PI * 0.5 + 0.4, 0, 0))   # crest
	_santa_hat(_neck, Vector3(0, 1.2, -1.15), 0.45)
	for s in [-1.0, 1.0]:
		var w := _pivot(root, Vector3(s * 0.6, 0.2, -0.2))
		var membrane := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(4.5, 0.08, 2.6)
		membrane.mesh = pm
		membrane.material_override = wing
		membrane.position = Vector3(s * 2.3, 0, 0.3)
		membrane.rotation = Vector3(0, 0, 0)
		w.add_child(membrane)
		_lights(w, Vector3(s * 0.3, 0.1, -0.5), Vector3(s * 4.4, 0.1, 0.2), 6, 0.0)
		_wings.append(w)
	_tail = _pivot(root, Vector3(0, 0, 1.5))
	_cone(_tail, Vector3(0, 0, 1.0), 0.25, 0.03, 2.0, skin, Vector3(PI * 0.5, 0, 0))


func _build_bronto() -> void:
	var skin := _skin(Color(0.32, 0.45, 0.3))
	var belly := _skin(Color(0.7, 0.68, 0.52))
	var root := _pivot(self, Vector3(0, 0, 0))
	_blob(root, Vector3(0, 7.0, 0.5), Vector3(3.6, 3.0, 6.0), skin)     # huge body
	_blob(root, Vector3(0, 5.6, 0.5), Vector3(3.0, 1.6, 5.0), belly)
	_neck = _pivot(root, Vector3(0, 8.5, -5.0))
	_cone(_neck, Vector3(0, 4.0, -1.8), 1.6, 0.7, 9.5, skin, Vector3(0.4, 0, 0))   # long neck
	_blob(_neck, Vector3(0, 8.6, -4.0), Vector3(1.0, 0.9, 1.6), skin)              # small head
	for s in [-1.0, 1.0]:
		_blob(_neck, Vector3(s * 0.75, 8.9, -4.6), Vector3.ONE * 0.2, _skin(Color(0.1, 0.1, 0.12), 0.2))
	_santa_hat(_neck, Vector3(0, 9.4, -3.8), 1.0)
	_lights(_neck, Vector3(0, 0.9, 0), Vector3(0, 8.3, -3.4), 14, 0.0)
	_tail = _pivot(root, Vector3(0, 7.0, 6.2))
	_cone(_tail, Vector3(0, -0.8, 5.0), 2.0, 0.2, 10.5, skin, Vector3(PI * 0.5 + 0.2, 0, 0))
	for xz in [Vector2(-2.3, -3.2), Vector2(2.3, -3.2), Vector2(-2.3, 3.6), Vector2(2.3, 3.6)]:
		var leg := _pivot(root, Vector3(xz.x, 6.0, xz.y))
		_cone(leg, Vector3(0, -3.0, 0), 1.1, 1.2, 6.0, skin)
		_blob(leg, Vector3(0, -6.0, 0), Vector3(1.3, 0.4, 1.4), skin)
		_legs.append(leg)
	# On its back: a decorated Christmas tree and a pile of presents.
	var tree := _pivot(root, Vector3(0, 9.8, 1.2))
	var green := _skin(Color(0.1, 0.42, 0.2), 0.8)
	for k in 3:
		_cone(tree, Vector3(0, 1.2 + k * 1.3, 0), 2.2 - k * 0.6, 0.15, 2.0, green)
	var star := _skin(Color(1, 0.85, 0.2), 0.2)
	star.emission_enabled = true
	star.emission = Color(1, 0.8, 0.2)
	star.emission_energy_multiplier = 4.0
	_blob(tree, Vector3(0, 5.0, 0), Vector3.ONE * 0.35, star)
	_lights(tree, Vector3(-1.9, 1.0, 0), Vector3(1.9, 3.6, 0), 10, -0.3)
	for k in 5:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * (0.9 + 0.15 * k)
		box.mesh = bm
		box.material_override = _skin([Color(0.85, 0.08, 0.12), Color(0.12, 0.55, 0.25), Color(0.15, 0.3, 0.85), Color(1, 0.75, 0.15), Color(0.75, 0.2, 0.75)][k], 0.35)
		box.position = Vector3(-1.6 + 0.8 * k, 10.1, 3.8 - 0.4 * (k % 2))
		box.rotation.y = k * 0.6
		root.add_child(box)
