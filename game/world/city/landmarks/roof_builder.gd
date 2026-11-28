class_name RoofBuilder
extends RefCounted
## Roof geometry for tagged roof:shape values (any city). Rings are oriented like CityGeo.build_buildings
## (outward normal of edge d is (-d.y, d.x) in (x, z)). Output goes to MeshBufs with vertex colour;
## colour.a = 0 plain surface (see styled.gdshader).

const SHAPES := ["gabled", "hipped", "pyramidal", "dome", "skillion", "mansard", "cone", "round", "gambrel", "half-hipped", "onion", "pitched"]


static func canon(shape: String) -> String:
	match shape:
		"quadruple_saltbox", "double_saltbox_hipped", "hipped_and_gabled":
			return "hipped"
		"gable", "gabled", "gambrel", "pitched", "saltbox", "double_saltbox", "round_gabled":
			return "gabled"
		"hipped", "half-hipped", "mansard", "hip":
			return "hipped"
		"pyramidal", "cone", "conical":
			return "pyramidal"
		"dome", "round", "onion", "spherical":
			return "dome"
		"skillion", "lean_to", "shed":
			return "skillion"
	return ""


static func _tri(buf: MeshBuf, a: Vector3, b: Vector3, c: Vector3, col: Color, hint: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	n = n.normalized()
	if n.dot(hint) < 0.0:
		n = -n
	var ia := buf.vert(a, n, Vector2(a.x, a.z) * 0.25, col)
	var ib := buf.vert(b, n, Vector2(b.x, b.z) * 0.25, col)
	var ic := buf.vert(c, n, Vector2(c.x, c.z) * 0.25, col)
	buf.tri_facing(ia, ib, ic, n)


static func _centroid(ring: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in ring:
		c += p
	return c / float(ring.size())


## Main axis direction (unit) = direction of the longest ring edge, and half-extents (along, across) about the centroid.
static func axes(ring: PackedVector2Array) -> Dictionary:
	var best := 0.0
	var dir := Vector2.RIGHT
	for i in ring.size():
		var e := ring[(i + 1) % ring.size()] - ring[i]
		if e.length() > best:
			best = e.length()
			dir = e / best
	var perp := Vector2(-dir.y, dir.x)
	var c := _centroid(ring)
	var a0 := INF
	var a1 := -INF
	var p0 := INF
	var p1 := -INF
	for p in ring:
		var q := p - c
		a0 = minf(a0, q.dot(dir))
		a1 = maxf(a1, q.dot(dir))
		p0 = minf(p0, q.dot(perp))
		p1 = maxf(p1, q.dot(perp))
	return {"c": c, "dir": dir, "perp": perp, "a0": a0, "a1": a1, "p0": p0, "p1": p1}


static func _cap(buf: MeshBuf, poly: PackedVector2Array, y: float, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var a := poly[idx[k]]
		var b := poly[idx[k + 1]]
		var c := poly[idx[k + 2]]
		_tri(buf, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), col, Vector3.UP)


## Moves every vertex inward along its miter by dist (keeps vertex correspondence).
static func inset(ring: PackedVector2Array, dist: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cnt := ring.size()
	for i in cnt:
		var pp := ring[(i + cnt - 1) % cnt]
		var p := ring[i]
		var pn := ring[(i + 1) % cnt]
		var d0 := (p - pp).normalized()
		var d1 := (pn - p).normalized()
		var n0 := Vector2(-d0.y, d0.x)   # outward
		var n1 := Vector2(-d1.y, d1.x)
		var m := n0 + n1
		var k := 1.0 + n0.dot(n1)
		if k < 0.15:
			k = 0.15
		out.append(p - m * (dist / k))
	return out


## Adds the roof (and gable-end wall fill) for ring at eave height y0 with rise rh. walls/roofs are separate bufs.
static func build(roofs: MeshBuf, walls: MeshBuf, ring: PackedVector2Array, y0: float, shape: String, rh: float, col: Color, wall_col: Color) -> void:
	var s := canon(shape)
	var cnt := ring.size()
	if s == "" or cnt < 3 or rh < 0.3:
		_cap(roofs, ring, y0, col)
		return
	var ax := axes(ring)
	var c: Vector2 = ax["c"]
	var dir: Vector2 = ax["dir"]
	var perp: Vector2 = ax["perp"]
	var hw := minf(-float(ax["p0"]), float(ax["p1"]))
	hw = maxf(hw, 0.5 * (float(ax["p1"]) - float(ax["p0"])) * 0.5)
	var width := float(ax["p1"]) - float(ax["p0"])
	match s:
		"pyramidal":
			var apex := Vector3(c.x, y0 + rh, c.y)
			for i in cnt:
				var a := ring[i]
				var b := ring[(i + 1) % cnt]
				_tri(roofs, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), apex, col, Vector3(-(b - a).y, 0.6, (b - a).x))
		"hipped":
			var d := minf(width * 0.46, rh * 1.3)
			var inner := inset(ring, d)
			var top_y := y0 + rh
			for i in cnt:
				var j := (i + 1) % cnt
				var a := ring[i]
				var b := ring[j]
				var a2 := inner[i]
				var b2 := inner[j]
				var hint := Vector3(-(b - a).y, 0.7, (b - a).x)
				_tri(roofs, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b2.x, top_y, b2.y), col, hint)
				_tri(roofs, Vector3(a.x, y0, a.y), Vector3(b2.x, top_y, b2.y), Vector3(a2.x, top_y, a2.y), col, hint)
			_cap(roofs, inner, top_y, col)
		"dome":
			var steps := 5
			var prev := ring
			var prev_y := y0
			var rscale := 1.0
			for k in range(1, steps + 1):
				var ang := float(k) / float(steps) * PI * 0.5
				rscale = cos(ang)
				var y := y0 + rh * sin(ang)
				var cur := PackedVector2Array()
				for p in ring:
					cur.append(c + (p - c) * maxf(rscale, 0.02))
				for i in cnt:
					var j := (i + 1) % cnt
					var hint := Vector3(cur[i].x - c.x, 0.8, cur[i].y - c.y)
					_tri(roofs, Vector3(prev[i].x, prev_y, prev[i].y), Vector3(prev[j].x, prev_y, prev[j].y), Vector3(cur[j].x, y, cur[j].y), col, hint)
					_tri(roofs, Vector3(prev[i].x, prev_y, prev[i].y), Vector3(cur[j].x, y, cur[j].y), Vector3(cur[i].x, y, cur[i].y), col, hint)
				prev = cur
				prev_y = y
		"gabled", "skillion":
			var pa := float(ax["p0"])
			var pb := float(ax["p1"])
			var hmid := (pa + pb) * 0.5
			var half := maxf((pb - pa) * 0.5, 0.5)
			var hf := func(p: Vector2) -> float:
				var sp := (p - c).dot(perp)
				if s == "gabled":
					return rh * (1.0 - absf(sp - hmid) / half)
				return rh * clampf((sp - pa) / (pb - pa), 0.0, 1.0)
			if s == "gabled":
				var big := 5000.0
				for side: float in [-1.0, 1.0]:
					var q := PackedVector2Array([c + perp * (hmid) - dir * big, c + perp * (hmid) + dir * big,
						c + perp * (hmid + side * big) + dir * big, c + perp * (hmid + side * big) - dir * big])
					var polys := Geometry2D.intersect_polygons(ring, q)
					for poly in polys:
						if Geometry2D.is_polygon_clockwise(poly):
							poly.reverse()
						_tri_poly(roofs, poly, y0, hf, col)
			else:
				_tri_poly(roofs, ring, y0, hf, col)
			# fill wall between eave line and roof edge (gable ends / skillion high side)
			for i in cnt:
				var a := ring[i]
				var b := ring[(i + 1) % cnt]
				var pts: Array[Vector2] = [a]
				var sa := (a - c).dot(perp) - hmid
				var sb := (b - c).dot(perp) - hmid
				if s == "gabled" and sa * sb < 0.0:
					pts.append(a.lerp(b, sa / (sa - sb)))
				pts.append(b)
				var nrm3 := Vector3(-(b - a).y, 0.0, (b - a).x)
				for k in range(pts.size() - 1):
					var p0v: Vector2 = pts[k]
					var p1v: Vector2 = pts[k + 1]
					var h0: float = hf.call(p0v)
					var h1: float = hf.call(p1v)
					if h0 + h1 < 0.05:
						continue
					var v0 := Vector3(p0v.x, y0, p0v.y)
					var v1 := Vector3(p1v.x, y0, p1v.y)
					_tri(walls, v0, v1, Vector3(p1v.x, y0 + h1, p1v.y), wall_col, nrm3)
					_tri(walls, v0, Vector3(p1v.x, y0 + h1, p1v.y), Vector3(p0v.x, y0 + h0, p0v.y), wall_col, nrm3)


## Triangulates a polygon and lifts each vertex by hf(point).
static func _tri_poly(buf: MeshBuf, poly: PackedVector2Array, y0: float, hf: Callable, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	for k in range(0, idx.size(), 3):
		var v: Array[Vector3] = []
		for q in 3:
			var p := poly[idx[k + q]]
			var h: float = hf.call(p)
			v.append(Vector3(p.x, y0 + h, p.y))
		_tri(buf, v[0], v[1], v[2], col, Vector3.UP)
