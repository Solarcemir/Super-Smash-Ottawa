class_name BreakableField
extends Node3D
## Street furniture that breaks. The cheap MultiMesh stays as the visual; each instance also gets a
## StaticBody3D (simple cylinder, layer world_static, group "breakable") so walkers and drones
## collide with it normally. When the car reports a hit with enough closing speed (see
## break_hit) the instance is hidden, its collider removed, and a RigidBody3D debris piece
## topples from the base, pushed by the car's momentum. Below the threshold the pole is solid.
##
##   var f := BreakableField.attach(tile_node, "lamp", multimesh_instance, transforms)
## Both the field and the multimesh instance must share the same parent transform.

## threshold = closing speed (m/s) needed to break, mass in kg, r/h = collision cylinder.
const KINDS := {
	"lamp": {"threshold": 5.0, "mass": 150.0, "r": 0.12, "h": 7.2},
	"sign": {"threshold": 4.0, "mass": 40.0, "r": 0.05, "h": 2.6},
	"traffic_light": {"threshold": 7.0, "mass": 250.0, "r": 0.1, "h": 5.2},
	"street_tree": {"threshold": 9.0, "mass": 300.0, "r": 0.16, "h": 5.0},
}
const MAX_DEBRIS := 60

static var _debris: Array[RigidBody3D] = []
static var _shapes: Dictionary = {}

var kind := "lamp"
var mmi: MultiMeshInstance3D
var last_debris: RigidBody3D
var broken_count := 0
var _bodies: Array[StaticBody3D] = []
var _xf: Array[Transform3D] = []
var _broken := PackedByteArray()


static func attach(parent: Node, kind_: String, mesh_inst: MultiMeshInstance3D, xforms: Array[Transform3D]) -> BreakableField:
	if mesh_inst == null or xforms.is_empty() or not KINDS.has(kind_):
		return null
	var f := BreakableField.new()
	f.name = "Breakable_" + kind_
	parent.add_child(f)
	f.setup(kind_, mesh_inst, xforms)
	return f


## Convenience for tests: builds the MultiMeshInstance3D too.
static func make(parent: Node, kind_: String, mesh: Mesh, mat: Material, xforms: Array[Transform3D]) -> BreakableField:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	parent.add_child(mi)
	return attach(parent, kind_, mi, xforms)


func setup(kind_: String, mesh_inst: MultiMeshInstance3D, xforms: Array[Transform3D]) -> void:
	kind = kind_
	mmi = mesh_inst
	_xf = xforms
	_broken.resize(xforms.size())
	var shape := _shape_for(kind)
	var h: float = KINDS[kind]["h"]
	for i in xforms.size():
		var b := StaticBody3D.new()
		b.collision_layer = PhysicsLayers.WORLD_STATIC
		b.collision_mask = 0
		b.transform = Transform3D(xforms[i].basis.orthonormalized(), xforms[i].origin)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position.y = h * 0.5
		b.add_child(cs)
		b.add_to_group("breakable")
		b.set_meta("bf", self)
		b.set_meta("bi", i)
		add_child(b)
		_bodies.append(b)


static func _shape_for(k: String) -> CylinderShape3D:
	if not _shapes.has(k):
		var s := CylinderShape3D.new()
		s.radius = KINDS[k]["r"]
		s.height = KINDS[k]["h"]
		_shapes[k] = s
	return _shapes[k] as CylinderShape3D


func count() -> int:
	return _xf.size()


func is_broken(i: int) -> bool:
	return _broken[i] != 0


func body(i: int) -> StaticBody3D:
	return _bodies[i]


## Called by the car with the collider it is about to hit. Returns the debris mass (0 = nothing broke).
static func break_hit(collider: Object, closing: float, vel: Vector3) -> float:
	if collider == null or not collider.has_meta("bf"):
		return 0.0
	var f := collider.get_meta("bf") as BreakableField
	if f == null or not is_instance_valid(f):
		return 0.0
	if closing < float(KINDS[f.kind]["threshold"]):
		return 0.0
	return f.break_instance(collider.get_meta("bi") as int, vel)


func break_instance(i: int, vel: Vector3) -> float:
	if _broken[i] != 0:
		return 0.0
	_broken[i] = 1
	broken_count += 1
	var b := _bodies[i]
	b.collision_layer = 0              # immediate: the car must not hit it this step
	b.remove_from_group("breakable")
	b.queue_free()
	var xf := _xf[i]
	mmi.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), xf.origin))
	var cfg: Dictionary = KINDS[kind]
	last_debris = _spawn_debris(xf, vel, cfg)
	return float(cfg["mass"])


func _spawn_debris(xf: Transform3D, vel: Vector3, cfg: Dictionary) -> RigidBody3D:
	var h: float = cfg["h"]
	var rb := RigidBody3D.new()
	rb.mass = cfg["mass"]
	rb.collision_layer = 0                  # not on the dynamic layer until the car has passed (masks are symmetric)
	var full_mask := PhysicsLayers.PROP_MASK
	rb.collision_mask = PhysicsLayers.WORLD_STATIC
	rb.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.1
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = cfg["r"]
	sh.height = h
	cs.shape = sh
	cs.position.y = h * 0.5
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mmi.multimesh.mesh
	mi.material_override = mmi.material_override
	mi.transform = Transform3D(Basis.from_scale(xf.basis.get_scale()), Vector3.ZERO)
	rb.add_child(mi)
	add_child(rb)
	rb.global_transform = global_transform * Transform3D(xf.basis.orthonormalized(), xf.origin)
	rb.reset_physics_interpolation()
	# Topple about the base: spin about the horizontal axis perpendicular to the push, with the
	# centre of mass moving so the base starts (nearly) still, plus a share of the car's momentum.
	var dir := Vector3(vel.x, 0.0, vel.z)
	var speed := dir.length()
	if speed > 0.1:
		dir /= speed
		var axis := Vector3.UP.cross(dir)
		var w := clampf(speed * 0.25, 1.2, 4.0)
		rb.angular_velocity = axis * w
		rb.linear_velocity = (axis * w).cross(Vector3.UP * h * 0.5) + dir * speed * 0.3
	# Re-enable collisions with vehicles once the car has passed.
	get_tree().create_timer(0.6).timeout.connect(func() -> void:
		if is_instance_valid(rb):
			rb.collision_layer = PhysicsLayers.WORLD_DYNAMIC
			rb.collision_mask = full_mask)
	_debris.append(rb)
	_cap_debris()
	return rb


## Keep at most MAX_DEBRIS live pieces: the oldest ones freeze in place.
static func _cap_debris() -> void:
	var live: Array[RigidBody3D] = []
	for d in _debris:
		if is_instance_valid(d):
			live.append(d)
	while live.size() > MAX_DEBRIS:
		var old := live.pop_front() as RigidBody3D
		old.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		old.freeze = true
	if live.size() > MAX_DEBRIS:
		live = live.slice(live.size() - MAX_DEBRIS)
	_debris = live


static func live_debris() -> int:
	var n := 0
	for d in _debris:
		if is_instance_valid(d) and not d.freeze:
			n += 1
	return n
