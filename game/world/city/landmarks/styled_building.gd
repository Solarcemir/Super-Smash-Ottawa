class_name StyledBuilding
extends RefCounted
## Builds one tag/landmark-styled building into the tile's styled buffers (walls with windows, shaped roof, deco).
## Ring orientation: outward normal of edge d is (-d.y, d.x) in (x, z) (same as CityGeo.build_buildings).


static func default_rise(shape: String, width: float) -> float:
	match shape:
		"gabled":
			return clampf(width * 0.3, 2.0, 7.0)
		"hipped":
			return clampf(width * 0.28, 2.0, 7.0)
		"pyramidal":
			return clampf(width * 0.6, 2.5, 14.0)
		"dome":
			return clampf(width * 0.4, 2.0, 20.0)
		"skillion":
			return clampf(width * 0.12, 1.0, 3.5)
	return 0.0


## Returns the wall-top y (roof eave) actually used.
static func build(t: CityGeo.Tile, ring: PackedVector2Array, base: float, bottom: float, top: float, style: Dictionary, bid: int) -> float:
	var wall_col: Color = style.get("wall", Color(0.62, 0.6, 0.57))
	var roof_col: Color = style.get("roof", Color(0.4, 0.4, 0.42))
	var shape: String = style.get("shape", "")
	var ax := RoofBuilder.axes(ring)
	var width := minf(float(ax["p1"]) - float(ax["p0"]), float(ax["a1"]) - float(ax["a0"]))
	var rh := 0.0
	if shape == "skillion" and float(style.get("rh", 0.0)) > 0.8 * width:
		shape = "hipped"   # mappers tag steep towers/spires as skillion; a one-sided wedge reads wrong, hipped is closer
	if shape != "":
		rh = float(style.get("rh", StyledBuilding.default_rise(shape, width)))
		rh = minf(rh, (top - bottom) * 0.5)
	var wall_top := top - rh
	# Walls go through the facade shader's override hook (world/city/facade.gdshader): COLOR.rgb = wall colour (linear),
	# COLOR.a = 0.1 + family * 0.1 (0 stone, 1 brick, 2 concrete/plaster, 3 glass). Keeps procedural windows + night lit rooms.
	var wb := t.wall
	var fam: int = style.get("fam", 0)
	var jit := float(bid % 97) / 97.0 * 0.012
	var lin := wall_col.srgb_to_linear()
	var wc := Color(lin.r + jit, lin.g, lin.b - jit, 0.1 + 0.1 * float(fam))
	var u0 := 0.0
	var cnt := ring.size()
	for i in cnt:
		var p0 := ring[i]
		var p1 := ring[(i + 1) % cnt]
		var dv := p1 - p0
		var l := dv.length()
		if l < 0.25:
			continue
		var dn := dv / l
		var nrm := Vector3(-dn.y, 0.0, dn.x)
		var tg := Vector3(dn.x, 0.0, dn.y)
		var v0 := bottom - base
		var v1 := wall_top - base
		var l2 := Vector2(l, wall_top - base)
		var b0 := wb.vert(Vector3(p0.x, bottom, p0.y), nrm, Vector2(u0, v0), wc, tg, l2)
		var t0 := wb.vert(Vector3(p0.x, wall_top, p0.y), nrm, Vector2(u0, v1), wc, tg, l2)
		var b1 := wb.vert(Vector3(p1.x, bottom, p1.y), nrm, Vector2(u0 + l, v0), wc, tg, l2)
		var t1 := wb.vert(Vector3(p1.x, wall_top, p1.y), nrm, Vector2(u0 + l, v1), wc, tg, l2)
		wb.tri(b0, t0, t1)
		wb.tri(b0, t1, b1)
		u0 += l
	var rc := Color(roof_col.r, roof_col.g, roof_col.b, 0.0)
	var plain := Color(wall_col.r, wall_col.g, wall_col.b, 0.0)
	RoofBuilder.build(t.sr, t.sr, ring, wall_top, shape, rh, rc, plain)
	return wall_top


## Oriented box into a vertex-colour buffer (centre c, local +Z facing nrm, rotated about c).
static func box(buf: MeshBuf, c: Vector3, size: Vector3, nrm: Vector3, color: Color) -> void:
	var bs := Basis(Vector3.UP, atan2(nrm.x, nrm.z))
	buf.add_box(c, size, color, Transform3D(bs, c - bs * c))
