class_name Trail
extends RefCounted
## The trail centreline (XZ), shared by terrain carving, scatter exclusion and BenchPath.
## Runs from +Z toward -Z so the camera looks along it toward the sun (sun sits at -Z).

const CONTROL := [
	Vector2(-14, 118), Vector2(-4, 92), Vector2(14, 66), Vector2(22, 36), Vector2(8, 8),
	Vector2(-16, -16), Vector2(-26, -44), Vector2(-10, -70), Vector2(14, -92), Vector2(10, -116),
]


## Catmull-Rom smooth Curve3D (y = 0; the level fills heights in afterwards).
static func make_curve() -> Curve3D:
	var c := Curve3D.new()
	var n := CONTROL.size()
	for i in n:
		var p: Vector2 = CONTROL[i]
		var prev: Vector2 = CONTROL[maxi(i - 1, 0)]
		var next: Vector2 = CONTROL[mini(i + 1, n - 1)]
		var tan2 := (next - prev) * 0.5 / 3.0 * 1.0
		c.add_point(Vector3(p.x, 0, p.y), Vector3(-tan2.x, 0, -tan2.y), Vector3(tan2.x, 0, tan2.y))
	c.bake_interval = 0.75
	return c
