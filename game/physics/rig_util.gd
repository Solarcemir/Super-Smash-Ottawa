class_name RigUtil
extends RefCounted
## Small helpers shared by the rigs (drone, walker, car).


## Push a RigidBody3D that a character slid into. `vel_into` = rig speed into the surface (m/s),
## `normal` = collision normal pointing from the body toward the rig. Mass is capped so a person
## cannot shove a 2-tonne object, but light props fly.
static func push_body(rb: RigidBody3D, normal: Vector3, vel_into: float, pos: Vector3, strength: float, max_mass: float = 120.0) -> void:
	var rel := vel_into - rb.linear_velocity.dot(-normal)
	if rel <= 0.05:
		return
	var m := minf(rb.mass, max_mass)
	rb.apply_impulse(-normal * rel * m * strength, pos - rb.global_position)


## Height above the first thing hit below `node` (or world y when nothing is there).
static func agl(node: Node3D, mask: int = PhysicsLayers.GROUND_MASK, exclude: Array[RID] = []) -> float:
	var q := PhysicsRayQueryParameters3D.create(node.global_position, node.global_position + Vector3.DOWN * 300.0, mask)
	q.exclude = exclude
	var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return node.global_position.y
	return node.global_position.y - (hit.position as Vector3).y


## Ground point below a position on a path (path is usually 1.5-4 m above ground); null when none.
static func ground_below(node: Node3D, p: Vector3, start_up: float = 0.5) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * start_up, p + Vector3.DOWN * 400.0, PhysicsLayers.WORLD_STATIC)
	var hit := node.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if not hit.is_empty() else null


## World position and yaw (heading, radians, -Z forward) at distance `d` along a Path3D.
static func path_pose(path: Path3D, d: float, look_ahead: float = 3.0) -> Dictionary:
	var length := path.curve.get_baked_length()
	d = clampf(d, 0.0, length)
	var p := path.to_global(path.curve.sample_baked(d, true))
	var a := path.to_global(path.curve.sample_baked(minf(d + look_ahead, length), true))
	var dir := a - p
	var yaw := atan2(-dir.x, -dir.z) if Vector2(dir.x, dir.z).length() > 0.01 else 0.0
	return {"pos": p, "yaw": yaw}
