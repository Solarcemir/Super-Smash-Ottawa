class_name LandmarkFeatures
extends RefCounted
## Procedural extras for hand-tuned landmarks (landmarks.json "features"). Each feature is a Dictionary with a
## "type" and a position: "at": [dx, dz] (metres from the building centre) or "ll": [lat, lon].
## y values are metres above the building's ground. Colours are html strings. Types:
##   prism    {r, y0, y1, r1 (top radius, default r), sides, rot, color}   frustum / cylinder / square tower (sides 4)
##   spire    {r, y0, h, sides, rot, color}                                  pyramid or cone
##   dome     {r, y0, h, color}                                              ribbed half sphere
##   box      {size:[x,y,z], y0, yaw, color}
##   clock    {y, r, r_tower, faces:[deg...]}                                emissive clock faces with hands
##   columns  {n, span, r, y0, h, yaw, color, pediment}                      colonnade (+ entablature, triangular pediment)
## All meshes are plain-colour (colour.a = 0 plain, 0.5 emissive) and cheap (a few hundred triangles each).


static func _col(v: Variant, fallback: Color) -> Color:
	return CityStyles.parse_color(v, fallback)


static func _pos(f: Dictionary, cen: Vector2, d: CityData) -> Vector2:
	if f.has("ll"):
		var ll: Array = f["ll"]
		var kx := 111320.0 * cos(deg_to_rad(float(d.meta["lat"])))
		return Vector2((float(ll[1]) - float(d.meta["lon"])) * kx, -(float(ll[0]) - float(d.meta["lat"])) * 110574.0)
	var at: Array = f.get("at", [0.0, 0.0])
	return cen + Vector2(float(at[0]), float(at[1]))


static func build(t: CityGeo.Tile, ring: PackedVector2Array, base: float, _wall_top: float, _top: float, feats: Array, d: CityData) -> void:
	var cen := Vector2.ZERO
	for p in ring:
		cen += p
	cen /= float(ring.size())
	var buf := t.sd
	for f in feats:
		if not (f is Dictionary):
			continue
		var p := _pos(f, cen, d)
		var ty := str(f.get("type", ""))
		var y0 := base + float(f.get("y0", 0.0))
		match ty:
			"prism":
				var r := float(f.get("r", 3.0))
				prism(buf, p, y0, base + float(f.get("y1", 10.0)), r, float(f.get("r1", r)), int(f.get("sides", 4)), deg_to_rad(float(f.get("rot", 45.0))), _col(f.get("color", ""), Color(0.7, 0.62, 0.5)), true)
			"spire":
				var r := float(f.get("r", 3.0))
				prism(buf, p, y0, y0 + float(f.get("h", 8.0)), r, 0.0, int(f.get("sides", 4)), deg_to_rad(float(f.get("rot", 45.0))), _col(f.get("color", ""), Color(0.33, 0.56, 0.48)), false)
			"dome":
				dome(buf, p, y0, float(f.get("r", 5.0)), float(f.get("h", 4.0)), _col(f.get("color", ""), Color(0.33, 0.56, 0.48)))
			"box":
				var sz: Array = f.get("size", [4, 4, 4])
				var yaw := deg_to_rad(float(f.get("yaw", 0.0)))
				StyledBuilding.box(buf, Vector3(p.x, y0 + float(sz[1]) * 0.5, p.y), Vector3(float(sz[0]), float(sz[1]), float(sz[2])), Vector3(sin(yaw), 0, cos(yaw)), _col(f.get("color", ""), Color(0.7, 0.62, 0.5)))
			"clock":
				clock(buf, p, base + float(f.get("y", 40.0)), float(f.get("r", 2.5)), float(f.get("r_tower", 4.0)), f.get("faces", [0, 90, 180, 270]))
			"columns":
				columns(buf, p, y0, f)


## Frustum from radius r0 (bottom) to r1 (top, 0 = apex) with `sides` faces; rot = angle of the first vertex (radians).
static func prism(buf: MeshBuf, c: Vector2, y0: float, y1: float, r0: float, r1: float, sides: int, rot: float, col: Color, cap: bool) -> void:
	var pc := Color(col.r, col.g, col.b, 0.0)
	for i in sides:
		var a0 := rot + TAU * float(i) / float(sides)
		var a1 := rot + TAU * float(i + 1) / float(sides)
		var b0 := Vector3(c.x + cos(a0) * r0, y0, c.y + sin(a0) * r0)
		var b1 := Vector3(c.x + cos(a1) * r0, y0, c.y + sin(a1) * r0)
		var t0 := Vector3(c.x + cos(a0) * r1, y1, c.y + sin(a0) * r1)
		var t1 := Vector3(c.x + cos(a1) * r1, y1, c.y + sin(a1) * r1)
		var am := (a0 + a1) * 0.5
		var out := Vector3(cos(am), 0.0 if r1 > 0.0 else 0.35, sin(am))
		if r1 > 0.001:
			RoofBuilder._tri(buf, b0, b1, t1, pc, out)
			RoofBuilder._tri(buf, b0, t1, t0, pc, out)
		else:
			RoofBuilder._tri(buf, b0, b1, t0, pc, out)
		if cap and r1 > 0.001:
			RoofBuilder._tri(buf, Vector3(c.x, y1, c.y), t0, t1, pc, Vector3.UP)


static func dome(buf: MeshBuf, c: Vector2, y0: float, r: float, h: float, col: Color) -> void:
	var pc := Color(col.r, col.g, col.b, 0.0)
	var sides := 16
	var rings := 5
	for k in rings:
		var a0 := float(k) / float(rings) * PI * 0.5
		var a1 := float(k + 1) / float(rings) * PI * 0.5
		var r0 := r * cos(a0)
		var r1 := r * cos(a1)
		var ya := y0 + h * sin(a0)
		var yb := y0 + h * sin(a1)
		for i in sides:
			var t0 := TAU * float(i) / float(sides)
			var t1 := TAU * float(i + 1) / float(sides)
			var p00 := Vector3(c.x + cos(t0) * r0, ya, c.y + sin(t0) * r0)
			var p01 := Vector3(c.x + cos(t1) * r0, ya, c.y + sin(t1) * r0)
			var p10 := Vector3(c.x + cos(t0) * r1, yb, c.y + sin(t0) * r1)
			var p11 := Vector3(c.x + cos(t1) * r1, yb, c.y + sin(t1) * r1)
			var out := Vector3(cos((t0 + t1) * 0.5), 0.7, sin((t0 + t1) * 0.5))
			RoofBuilder._tri(buf, p00, p01, p11, pc, out)
			if r1 > 0.01:
				RoofBuilder._tri(buf, p00, p11, p10, pc, out)


## Emissive clock faces on a square tower (face directions in degrees: 0 = +Z/south, 90 = +X/east ...).
static func clock(buf: MeshBuf, c: Vector2, y: float, r: float, r_tower: float, faces: Array) -> void:
	var white := Color(0.95, 0.9, 0.72, 0.5)
	var dark := Color(0.05, 0.05, 0.05, 0.0)
	for fd in faces:
		var ang := deg_to_rad(float(fd))
		var n := Vector3(sin(ang), 0.0, cos(ang))
		var ctr := Vector3(c.x, y, c.y) + n * (r_tower + 0.08)
		var side := Vector3(n.z, 0.0, -n.x)
		var seg := 20
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var p0 := ctr + side * cos(a0) * r + Vector3.UP * sin(a0) * r
			var p1 := ctr + side * cos(a1) * r + Vector3.UP * sin(a1) * r
			RoofBuilder._tri(buf, ctr, p0, p1, white, n)
		var hand_n := n * 0.05
		StyledBuilding.box(buf, ctr + hand_n + Vector3.UP * r * 0.35, Vector3(0.18, r * 0.75, 0.06), n, dark)
		StyledBuilding.box(buf, ctr + hand_n + side * r * 0.3, Vector3(r * 0.55, 0.14, 0.06), n, dark)
		# dark surround ring
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var q0 := ctr - n * 0.03 + side * cos(a0) * (r + 0.35) + Vector3.UP * sin(a0) * (r + 0.35)
			var q1 := ctr - n * 0.03 + side * cos(a1) * (r + 0.35) + Vector3.UP * sin(a1) * (r + 0.35)
			RoofBuilder._tri(buf, ctr - n * 0.03, q0, q1, Color(0.2, 0.2, 0.18, 0.0), n)


static func columns(buf: MeshBuf, c: Vector2, y0: float, f: Dictionary) -> void:
	var n_col := int(f.get("n", 6))
	var span := float(f.get("span", 12.0))
	var r := float(f.get("r", 0.5))
	var h := float(f.get("h", 8.0))
	var yaw := deg_to_rad(float(f.get("yaw", 0.0)))   # facing direction (0 = +Z)
	var col := _col(f.get("color", ""), Color(0.8, 0.77, 0.7))
	var nrm := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(nrm.z, 0.0, -nrm.x)
	var ctr := Vector3(c.x, y0, c.y)
	for i in n_col:
		var u := (float(i) / float(maxi(n_col - 1, 1)) - 0.5) * span
		var cc := ctr + side * u
		prism(buf, Vector2(cc.x, cc.z), y0, y0 + h, r, r * 0.9, 10, 0.0, col, true)
	var depth := float(f.get("depth", 2.2))
	var ent := 1.1
	StyledBuilding.box(buf, ctr + Vector3.UP * (h + ent * 0.5), Vector3(span + r * 4.0, ent, depth), nrm, col.darkened(0.04))
	StyledBuilding.box(buf, ctr + Vector3.UP * 0.2, Vector3(span + r * 4.0, 0.4, depth + 0.6), nrm, col.darkened(0.1))
	if bool(f.get("pediment", true)):
		var pw := span + r * 4.0
		var ph := pw * 0.12
		var y_b := y0 + h + ent
		var l := ctr - side * pw * 0.5
		var rr := ctr + side * pw * 0.5
		var pc := Color(col.r, col.g, col.b, 0.0)
		for sgn: float in [-1.0, 1.0]:
			var z := nrm * depth * 0.5 * sgn
			RoofBuilder._tri(buf, l + Vector3.UP * (y_b - y0) + z, rr + Vector3.UP * (y_b - y0) + z, ctr + Vector3.UP * (y_b - y0 + ph) + z, pc, nrm * sgn)
		var a := l + Vector3.UP * (y_b - y0)
		var b := rr + Vector3.UP * (y_b - y0)
		var apex := ctr + Vector3.UP * (y_b - y0 + ph)
		var f0 := nrm * depth * 0.5
		RoofBuilder._tri(buf, a + f0, apex + f0, apex - f0, pc, Vector3(-side.x, 1.0, -side.z))
		RoofBuilder._tri(buf, a + f0, apex - f0, a - f0, pc, Vector3(-side.x, 1.0, -side.z))
		RoofBuilder._tri(buf, b + f0, apex + f0, apex - f0, pc, Vector3(side.x, 1.0, side.z))
		RoofBuilder._tri(buf, b + f0, apex - f0, b - f0, pc, Vector3(side.x, 1.0, side.z))
