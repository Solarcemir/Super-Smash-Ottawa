class_name PropSpawner
extends Node3D
## Places physical props. Child of any level node:
##   var s := PropSpawner.new(); level.add_child(s)
##   s.spawn("crate", Transform3D(Basis(), pos))
##   s.scatter("traffic_cone", points)        # e.g. points sampled along sidewalks
## Props are RigidBody3D on layer world_dynamic. scatter() starts them asleep (placed on the
## ground, costs nothing until something hits them).

const SCENES := {
	"traffic_cone": preload("res://physics/props/traffic_cone.tscn"),
	"trash_bin": preload("res://physics/props/trash_bin.tscn"),
	"crate": preload("res://physics/props/crate.tscn"),
	"barrier": preload("res://physics/props/barrier.tscn"),
}

var rng := RandomNumberGenerator.new()


static func kinds() -> Array:
	return SCENES.keys()


func spawn(kind: String, xform: Transform3D, asleep: bool = false) -> RigidBody3D:
	var scene := SCENES.get(kind) as PackedScene
	if scene == null:
		push_warning("[PropSpawner] unknown kind: %s" % kind)
		return null
	var rb := scene.instantiate() as RigidBody3D
	add_child(rb)
	rb.global_transform = xform
	rb.reset_physics_interpolation()
	if asleep:
		rb.sleeping = true
	return rb


## One prop of `kind` at each point (random yaw, tiny lift so it does not start inside the ground).
func scatter(kind: String, points: PackedVector3Array, asleep: bool = true) -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for p in points:
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3.UP * 0.01)
		var rb := spawn(kind, xf, asleep)
		if rb:
			out.append(rb)
	return out
