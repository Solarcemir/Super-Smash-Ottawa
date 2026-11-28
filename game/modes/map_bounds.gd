class_name MapBounds
extends RefCounted
## Playable area of a level = its terrain HeightMapShape3D. Builds invisible walls just inside the edge
## (physics layer 9 "boundary"; fighters, walker and car collide with it) and returns the area and the
## "fell out of the world" height. Same logic as core/main.gd for the old sandbox.

const BOUNDARY_BIT := 1 << 8
const MARGIN := 4.0


static func build(level: Node3D, host: Node) -> Dictionary:
	var out := {"rect": Rect2(), "floor_y": -1.0e9}
	if level == null:
		return out
	var hs_node: CollisionShape3D = null
	for n in level.find_children("*", "CollisionShape3D", true, false):
		if (n as CollisionShape3D).shape is HeightMapShape3D:
			hs_node = n
			break
	if hs_node == null:
		push_warning("[MapBounds] no terrain heightmap: walls disabled")
		return out
	var hs := hs_node.shape as HeightMapShape3D
	var t := hs_node.global_transform
	var half := Vector2((hs.map_width - 1) * t.basis.x.length(), (hs.map_depth - 1) * t.basis.z.length()) * 0.5
	half -= Vector2(MARGIN, MARGIN)
	var rect := Rect2(t.origin.x - half.x, t.origin.z - half.y, half.x * 2.0, half.y * 2.0)
	var lo := INF
	for h in hs.map_data:
		lo = minf(lo, h)
	out.rect = rect
	out.floor_y = t.origin.y + lo * t.basis.y.length() - 30.0

	var body := StaticBody3D.new()
	body.name = "MapWalls"
	body.collision_layer = BOUNDARY_BIT
	body.collision_mask = 0
	var th := 4.0
	var tall := 6000.0
	var c := rect.get_center()
	var walls := [
		[Vector3(rect.position.x - th * 0.5, 0.0, c.y), Vector3(th, tall, rect.size.y + th * 2.0)],
		[Vector3(rect.end.x + th * 0.5, 0.0, c.y), Vector3(th, tall, rect.size.y + th * 2.0)],
		[Vector3(c.x, 0.0, rect.position.y - th * 0.5), Vector3(rect.size.x + th * 2.0, tall, th)],
		[Vector3(c.x, 0.0, rect.end.y + th * 0.5), Vector3(rect.size.x + th * 2.0, tall, th)],
	]
	for w in walls:
		var box := BoxShape3D.new()
		box.size = w[1]
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.position = w[0]
		body.add_child(cs)
	host.add_child(body)
	return out


## Ground point under p on world_static, or null.
static func ground_below(world: World3D, p: Vector3) -> Variant:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.DOWN * 600.0, 1)
	var hit := world.direct_space_state.intersect_ray(q)
	return hit.position if hit else null
