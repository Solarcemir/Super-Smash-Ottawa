extends RigidBody3D
## A physical street prop built from primitives. `kind` picks the look, mass and collision shape.
## Origin sits at the BASE of the prop so spawning at a ground point rests it on the ground.
## Simple convex shapes + sleeping keep hundreds of them nearly free.

@export var kind := "crate"

const SPECS := {
	"traffic_cone": {"mass": 3.0},
	"trash_bin": {"mass": 14.0},
	"crate": {"mass": 18.0},
	"barrier": {"mass": 25.0},
}


func _ready() -> void:
	collision_layer = PhysicsLayers.WORLD_DYNAMIC
	collision_mask = PhysicsLayers.PROP_MASK
	can_sleep = true
	mass = float((SPECS.get(kind, {"mass": 10.0}) as Dictionary)["mass"])
	linear_damp = 0.05
	angular_damp = 0.6
	var pm := PhysicsMaterial.new()
	pm.friction = 0.7
	pm.bounce = 0.12
	physics_material_override = pm
	match kind:
		"traffic_cone": _build_cone()
		"trash_bin": _build_bin()
		"barrier": _build_barrier()
		_: _build_crate()


func _mat(c: Color, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = 120.0            # hundreds of props in a city: cull far ones
	add_child(mi)


func _box(size: Vector3, mat: Material, pos: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	_add_mesh(bm, mat, pos)


func _cyl(r_top: float, r_bottom: float, h: float, mat: Material, pos: Vector3, seg: int = 16) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = h
	cm.radial_segments = seg
	_add_mesh(cm, mat, pos)


func _shape_box(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = pos
	add_child(cs)


func _shape_points(points: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var s := ConvexPolygonShape3D.new()
	s.points = points
	cs.shape = s
	add_child(cs)


func _build_cone() -> void:
	var orange := _mat(Color(0.95, 0.30, 0.04), 0.55)
	var white := _mat(Color(0.9, 0.9, 0.88), 0.5)
	var black := _mat(Color(0.03, 0.03, 0.03), 0.9)
	_box(Vector3(0.36, 0.03, 0.36), black, Vector3(0.0, 0.015, 0.0))
	_cyl(0.03, 0.14, 0.7, orange, Vector3(0.0, 0.38, 0.0))
	_cyl(0.0814, 0.0894, 0.1, white, Vector3(0.0, 0.38, 0.0))
	var pts := PackedVector3Array()
	for sx in [-0.18, 0.18]:
		for sz in [-0.18, 0.18]:
			pts.append(Vector3(sx, 0.0, sz))
			pts.append(Vector3(sx, 0.03, sz))
	for i in 8:
		var a := TAU * i / 8.0
		pts.append(Vector3(cos(a) * 0.14, 0.03, sin(a) * 0.14))
		pts.append(Vector3(cos(a) * 0.03, 0.73, sin(a) * 0.03))
	_shape_points(pts)


func _build_bin() -> void:
	var green := _mat(Color(0.05, 0.22, 0.10), 0.5)
	var lid := _mat(Color(0.04, 0.12, 0.06), 0.45)
	var tyre := _mat(Color(0.02, 0.02, 0.02), 0.9)
	_box(Vector3(0.58, 0.95, 0.72), green, Vector3(0.0, 0.52, 0.0))
	_box(Vector3(0.62, 0.07, 0.78), lid, Vector3(0.0, 1.03, 0.0))
	_cyl(0.09, 0.09, 0.06, tyre, Vector3(0.0, 0.09, 0.3), 12)
	_shape_box(Vector3(0.6, 1.07, 0.76), Vector3(0.0, 0.535, 0.0))


func _build_crate() -> void:
	var wood := _mat(Color(0.52, 0.36, 0.20), 0.85)
	var dark := _mat(Color(0.30, 0.20, 0.10), 0.9)
	_box(Vector3(0.6, 0.6, 0.6), wood, Vector3(0.0, 0.3, 0.0))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(Vector3(0.07, 0.62, 0.07), dark, Vector3(0.285 * sx, 0.3, 0.285 * sz))
	_shape_box(Vector3(0.6, 0.6, 0.6), Vector3(0.0, 0.3, 0.0))


func _build_barrier() -> void:
	var red := _mat(Color(0.75, 0.08, 0.05), 0.4)
	var white := _mat(Color(0.9, 0.9, 0.88), 0.4)
	_box(Vector3(1.2, 0.4, 0.4), red, Vector3(0.0, 0.2, 0.0))
	_box(Vector3(1.2, 0.4, 0.3), white, Vector3(0.0, 0.6, 0.0))
	_shape_box(Vector3(1.2, 0.8, 0.4), Vector3(0.0, 0.4, 0.0))
