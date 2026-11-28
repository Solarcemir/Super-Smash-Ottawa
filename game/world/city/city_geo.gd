class_name CityGeo
extends RefCounted
## Turns CityData into per-tile mesh buffers (terrain, roads, sidewalks, building walls and roofs)
## plus tree / lamp instance lists. The builder then creates nodes from the buffers.

const TILE := 128.0
const ROAD_LIFT := 0.05     # road ribbon above terrain
const CURB := 0.15          # sidewalk top above the road surface
const WALK_TOP := 0.25      # sidewalk top above terrain
const SEG := 5.0            # max ribbon segment length
const RANK := {"motorway": 7, "trunk": 6, "primary": 5, "secondary": 4, "tertiary": 3, "residential": 2, "unclassified": 2,
	"living_street": 1, "service": 1, "motorway_link": 5, "trunk_link": 4, "primary_link": 3, "secondary_link": 3, "tertiary_link": 2}
const SIDEWALK := {"trunk": 3.0, "primary": 3.0, "secondary": 3.0, "tertiary": 2.6, "residential": 2.2, "unclassified": 2.2, "living_street": 2.2}
const UNMARKED := ["service", "living_street", "track"]
const PEDESTRIAN := ["footway", "path", "steps", "pedestrian", "cycleway", "track"]

class Tile:
	var terrain := MeshBuf.new()
	var road := MeshBuf.new()
	var path := MeshBuf.new()
	var walk := MeshBuf.new()
	var wall := MeshBuf.new()
	var roof := MeshBuf.new()
	var marks := MeshBuf.new()      # crosswalks, stop lines (decals on the road)
	var props := MeshBuf.new()      # traffic lights, rooftop clutter (vertex colours)
	var sw := MeshBuf.new()         # styled building walls (landmarks/styled.gdshader)
	var sr := MeshBuf.new()         # styled roofs (collide)
	var sd := MeshBuf.new()         # styled decoration: columns, spires, sign plates (no collision)
	var trees: Array[Transform3D] = []
	var saplings: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	var street_trees: Array[Transform3D] = []   # thin sidewalk trees (breakable)
	var tlights: Array[Transform3D] = []        # traffic lights (breakable)
	func _init() -> void:
		road.collide = true
		road.with_color = true
		path.collide = true
		walk.collide = true
		wall.collide = true
		wall.with_color = true
		wall.with_uv2 = true
		wall.with_tangent = true
		roof.collide = true
		props.with_color = true
		sw.collide = true
		sw.with_color = true
		sw.with_uv2 = true
		sr.collide = true
		sr.with_color = true
		sd.with_color = true

var d: CityData
var tiles: Dictionary = {}
var auto_lamps := false
var _rng := RandomNumberGenerator.new()
var tree_budget := 4000
var prop_spots: Array = []                  # [kind, Vector3] for the physics prop spawner (light density)
var _prop_n := 0
var styles: CityStyles
var signs: Array[Dictionary] = []           # {text, color, pos, nrm, w, h, logo}


func _init(data: CityData) -> void:
	d = data
	auto_lamps = d.lamps.size() < 40
	_rng.seed = 4242


func tile_key(x: float, z: float) -> Vector2i:
	return Vector2i(floori((x + d.half) / TILE), floori((z + d.half) / TILE))


func tile(k: Vector2i) -> Tile:
	if not tiles.has(k):
		tiles[k] = Tile.new()
	return tiles[k]


func _tile_at(x: float, z: float) -> Tile:
	return tile(tile_key(x, z))


# ------------------------------------------------------------------ terrain
func build_terrain() -> void:
	var cpt := int(TILE / d.step)
	var nt := ceili(float(d.n - 1) / cpt)
	for tz in nt:
		for tx in nt:
			var t := tile(Vector2i(tx, tz))
			var b := t.terrain
			var i0 := tx * cpt
			var j0 := tz * cpt
			var ni := mini(cpt, d.n - 1 - i0) + 1
			var nj := mini(cpt, d.n - 1 - j0) + 1
			for j in nj:
				for i in ni:
					var gi := i0 + i
					var gj := j0 + j
					var x := -d.half + gi * d.step
					var z := -d.half + gj * d.step
					var hl := d.hm[gj * d.n + maxi(gi - 1, 0)]
					var hr := d.hm[gj * d.n + mini(gi + 1, d.n - 1)]
					var hu := d.hm[maxi(gj - 1, 0) * d.n + gi]
					var hd := d.hm[mini(gj + 1, d.n - 1) * d.n + gi]
					var nrm := Vector3(hl - hr, 2.0 * d.step, hu - hd).normalized()
					b.vert(Vector3(x, d.hm[gj * d.n + gi], z), nrm)
			for j in nj - 1:
				for i in ni - 1:
					var a := j * ni + i
					b.tri(a, a + 1, a + ni + 1)
					b.tri(a, a + ni + 1, a + ni)


# ------------------------------------------------------------------ roads
## Resamples a polyline so no segment is longer than max_seg. Returns {p, arc, oarc} (oarc = arc length at original vertices).
func _resample(pts: PackedVector2Array, max_seg: float) -> Dictionary:
	var out := PackedVector2Array()
	var arc := PackedFloat32Array()
	var oarc := PackedFloat32Array()
	var s := 0.0
	out.append(pts[0])
	arc.append(0.0)
	oarc.append(0.0)
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var l := a.distance_to(b)
		var parts := maxi(1, ceili(l / max_seg))
		for k in range(1, parts + 1):
			out.append(a.lerp(b, float(k) / parts))
			arc.append(s + l * k / parts)
		s += l
		oarc.append(s)
	return {"p": out, "arc": arc, "oarc": oarc}


## Per-point lateral offset vectors (unit * mitre scale) for a resampled polyline.
func _laterals(p: PackedVector2Array) -> PackedVector2Array:
	var cnt := p.size()
	var out := PackedVector2Array()
	out.resize(cnt)
	for i in cnt:
		var a := (p[i] - p[maxi(i - 1, 0)])
		var b := (p[mini(i + 1, cnt - 1)] - p[i])
		a = a.normalized() if a.length() > 1e-4 else b.normalized()
		b = b.normalized() if b.length() > 1e-4 else a
		var tg := (a + b)
		tg = tg.normalized() if tg.length() > 1e-4 else a
		var l := Vector2(-tg.y, tg.x)
		var la := Vector2(-a.y, a.x)
		out[i] = l / maxf(l.dot(la), 0.55)
	return out


func build_roads() -> void:
	for r in d.roads:
		var rd: Dictionary = r
		var raw := CityData.to_ring(rd["p"])
		if raw.size() < 2:
			continue
		var ty: String = rd["t"]
		var w: float = rd["w"]
		var is_path := PEDESTRIAN.has(ty)
		var bridge := rd.has("b")
		var rs := _resample(raw, SEG)
		var p: PackedVector2Array = rs["p"]
		var arc: PackedFloat32Array = rs["arc"]
		var lat := _laterals(p)
		var total := arc[arc.size() - 1]
		var lift := 0.07 if is_path else ROAD_LIFT + 0.012 * float(RANK.get(ty, 1))
		var kind := 1.0 if UNMARKED.has(ty) else (0.5 if rd.has("o") else 0.0)
		var col := Color(w / 32.0, kind, 0.0, 1.0)
		var h0 := d.height0(p[0].x, p[0].y)
		var h1 := d.height0(p[p.size() - 1].x, p[p.size() - 1].y)
		# vertex positions for every point (left, right)
		var L := PackedVector3Array()
		var R := PackedVector3Array()
		for i in p.size():
			var lv := lat[i] * (w * 0.5)
			var pl := p[i] + lv
			var pr := p[i] - lv
			if bridge:
				var hb := lerpf(h0, h1, arc[i] / maxf(total, 0.1)) + 0.3
				L.append(Vector3(pl.x, hb, pl.y))
				R.append(Vector3(pr.x, hb, pr.y))
			else:
				L.append(Vector3(pl.x, d.height(pl.x, pl.y) + lift, pl.y))
				R.append(Vector3(pr.x, d.height(pr.x, pr.y) + lift, pr.y))
		var hw := w * 0.5
		for i in p.size() - 1:
			var mid := (p[i] + p[i + 1]) * 0.5
			var t := _tile_at(mid.x, mid.y)
			var buf := t.path if is_path else t.road
			var up := Vector3.UP
			var a := buf.vert(L[i], up, Vector2(arc[i], hw), col)
			var b := buf.vert(R[i], up, Vector2(arc[i], -hw), col)
			var c := buf.vert(L[i + 1], up, Vector2(arc[i + 1], hw), col)
			var e := buf.vert(R[i + 1], up, Vector2(arc[i + 1], -hw), col)
			buf.tri_up(a, b, e)
			buf.tri_up(a, e, c)
		if not is_path and not bridge and SIDEWALK.has(ty):
			_sidewalks(rd, rs, lat, SIDEWALK[ty])
			_crossings(rd, rs, lat, lift)


func _sidewalks(rd: Dictionary, rs: Dictionary, lat: PackedVector2Array, sw: float) -> void:
	var p: PackedVector2Array = rs["p"]
	var arc: PackedFloat32Array = rs["arc"]
	var oarc: PackedFloat32Array = rs["oarc"]
	var w: float = rd["w"]
	var gaps: Array = rd.get("g", [])
	var inner := w * 0.5
	var outer := inner + sw
	for side in [1.0, -1.0]:
		var s: float = side
		var ok: Array[bool] = []
		for k in p.size() - 1:
			var good := true
			for g in gaps:
				var aj: float = oarc[int(g[0])]
				var gl: float = g[1]
				if arc[k + 1] > aj - gl and arc[k] < aj + gl:
					good = false
					break
			if good:
				var m := (p[k] + p[k + 1]) * 0.5
				var lm := (lat[k] + lat[k + 1]) * 0.5
				var pc := m + lm * s * (inner + sw * 0.5)
				var pi_ := m + lm * s * (inner + 0.2)
				if d.in_building(pc.x, pc.y) or d.in_building(pi_.x, pi_.y):
					good = false
				elif d.height0(pc.x, pc.y) - d.height(pc.x, pc.y) > 1.0:
					good = false  # carved water
			ok.append(good)
		var since_lamp := 20.0
		var since_prop := 30.0
		var since_tree := 5.0 if s > 0.0 else 10.0
		for k in p.size() - 1:
			if not ok[k]:
				continue
			var a0 := p[k] + lat[k] * s * inner
			var a1 := p[k] + lat[k] * s * outer
			var b0 := p[k + 1] + lat[k + 1] * s * inner
			var b1 := p[k + 1] + lat[k + 1] * s * outer
			var mid := (p[k] + p[k + 1]) * 0.5
			var t := _tile_at(mid.x, mid.y)
			var buf := t.walk
			var hA0 := d.height(a0.x, a0.y)
			var hA1 := d.height(a1.x, a1.y)
			var hB0 := d.height(b0.x, b0.y)
			var hB1 := d.height(b1.x, b1.y)
			var A0 := Vector3(a0.x, hA0 + WALK_TOP, a0.y)
			var A1 := Vector3(a1.x, hA1 + WALK_TOP, a1.y)
			var B0 := Vector3(b0.x, hB0 + WALK_TOP, b0.y)
			var B1 := Vector3(b1.x, hB1 + WALK_TOP, b1.y)
			var vi := buf.vert(A0, Vector3.UP)
			var vo := buf.vert(A1, Vector3.UP)
			var wi := buf.vert(B0, Vector3.UP)
			var wo := buf.vert(B1, Vector3.UP)
			buf.tri_up(vi, vo, wo)
			buf.tri_up(vi, wo, wi)
			var toward_road := -Vector3(lat[k].x, 0.0, lat[k].y).normalized() * s
			# curb face (toward the road) and back face
			_wall_quad(buf, A0, B0, Vector3(a0.x, hA0, a0.y), Vector3(b0.x, hB0, b0.y), toward_road)
			_wall_quad(buf, A1, B1, Vector3(a1.x, hA1, a1.y), Vector3(b1.x, hB1, b1.y), -toward_road)
			var tg := Vector3(p[k + 1].x - p[k].x, 0.0, p[k + 1].y - p[k].y).normalized()
			if k == 0 or not ok[k - 1]:
				_wall_quad(buf, A0, A1, Vector3(a0.x, hA0, a0.y), Vector3(a1.x, hA1, a1.y), -tg)
			if k == p.size() - 2 or not ok[k + 1]:
				_wall_quad(buf, B0, B1, Vector3(b0.x, hB0, b0.y), Vector3(b1.x, hB1, b1.y), tg)
			since_tree += arc[k + 1] - arc[k]
			if since_tree > 11.0 and sw > 2.1 and arc[k] > 3.0:
				since_tree = 0.0
				var tp := p[k] + lat[k] * s * (inner + 1.0)
				_add_tree(tp.x, tp.y, false, true)
			since_lamp += arc[k + 1] - arc[k]
			if auto_lamps and since_lamp > 48.0 and sw > 2.4:
				since_lamp = 0.0
				var lp := p[k] + lat[k] * s * (outer - 0.45)
				var to := Vector3(-lat[k].x, 0.0, -lat[k].y) * s
				var basis := Basis(Vector3.UP, atan2(-to.z, to.x))
				t.lamps.append(Transform3D(basis, Vector3(lp.x, d.height(lp.x, lp.y) + WALK_TOP, lp.y)))
			since_prop += arc[k + 1] - arc[k]
			if sw > 2.1 and since_prop > 75.0 and prop_spots.size() < 160:
				since_prop = 0.0
				_prop_n += 1
				var pp := p[k] + lat[k] * s * (inner + sw * 0.3)
				var pk: String = ["trash_bin", "traffic_cone", "barrier", "trash_bin", "crate"][_prop_n % 5]
				prop_spots.append([pk, Vector3(pp.x, d.height(pp.x, pp.y) + WALK_TOP, pp.y)])


## Vertical quad: top edge a-b, bottom edge c-d (c below a, d below b), facing `dir`.
func _wall_quad(buf: MeshBuf, a: Vector3, b: Vector3, c: Vector3, e: Vector3, dir: Vector3) -> void:
	var ia := buf.vert(a, dir)
	var ib := buf.vert(b, dir)
	var ic := buf.vert(c, dir)
	var ie := buf.vert(e, dir)
	buf.tri_facing(ia, ib, ie, dir)
	buf.tri_facing(ia, ie, ic, dir)


## Point and unit tangent at arc length s of a resampled polyline.
func _at(rs: Dictionary, s: float) -> Array:
	var p: PackedVector2Array = rs["p"]
	var arc: PackedFloat32Array = rs["arc"]
	var k := clampi(arc.bsearch(s) - 1, 0, p.size() - 2)
	var f := clampf((s - arc[k]) / maxf(arc[k + 1] - arc[k], 1e-3), 0.0, 1.0)
	return [p[k].lerp(p[k + 1], f), (p[k + 1] - p[k]).normalized()]


## Crosswalks, stop lines and traffic lights at junctions of this road.
func _crossings(rd: Dictionary, rs: Dictionary, _lat: PackedVector2Array, lift: float) -> void:
	var oarc: PackedFloat32Array = rs["oarc"]
	var arc: PackedFloat32Array = rs["arc"]
	var total := arc[arc.size() - 1]
	var w: float = rd["w"]
	var major: bool = rd["t"] in ["primary", "secondary", "tertiary", "trunk"]
	for g in rd.get("g", []):
		var aj: float = oarc[int(g[0])]
		var gl: float = g[1]
		for sgn in [-1.0, 1.0]:
			var sg: float = sgn
			var sc := aj + sg * (gl + 0.6)
			if sc < 2.0 or sc > total - 2.0 or gl < 3.0:
				continue
			var pt: Array = _at(rs, sc)
			var c: Vector2 = pt[0]
			var tg: Vector2 = pt[1]
			if d.in_building(c.x, c.y):
				continue
			var nl := Vector2(-tg.y, tg.x)
			var t := _tile_at(c.x, c.y)
			var nstripes := int(w / 1.0)
			for i in nstripes:
				var off := (i - (nstripes - 1) * 0.5) * 1.0
				_decal(t.marks, c + nl * off, tg, 1.5, 0.45, lift + 0.012)
			var sl := c + tg * sg * 2.4
			var half_w := w * 0.25
			var side := nl * (half_w + 0.15) * (1.0 if sg > 0.0 else -1.0)
			_decal(t.marks, sl + side, nl, half_w, 0.2, lift + 0.012)
			if major and gl >= 5.2:
				var sd := 1.0 if sg > 0.0 else -1.0
				var lp := c + tg * sg * 1.6 + nl * (w * 0.5 + 0.9) * sd
				_traffic_light(t.props, lp, -nl * sd)


## Flat quad centred at c, extending half_len along dir and half_w across, lifted above the terrain.
func _decal(buf: MeshBuf, c: Vector2, dir: Vector2, half_len: float, half_w: float, lift: float) -> void:
	var nl := Vector2(-dir.y, dir.x)
	var pts: Array[Vector2] = [c - dir * half_len - nl * half_w, c + dir * half_len - nl * half_w, c + dir * half_len + nl * half_w, c - dir * half_len + nl * half_w]
	var ids: Array[int] = []
	for q in pts:
		ids.append(buf.vert(Vector3(q.x, d.height(q.x, q.y) + lift, q.y), Vector3.UP))
	buf.tri_up(ids[0], ids[1], ids[2])
	buf.tri_up(ids[0], ids[2], ids[3])


## Traffic lights are instances of one mesh (see traffic_light_mesh) so they can break.
func _traffic_light(_b: MeshBuf, at: Vector2, to_road: Vector2) -> void:
	var y := d.height(at.x, at.y) + WALK_TOP
	var yaw := atan2(-to_road.y, to_road.x)
	_tile_at(at.x, at.y).tlights.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, y, at.y)))


static func traffic_light_mesh() -> Mesh:
	var b := MeshBuf.new()
	b.with_color = true
	var xf := Transform3D.IDENTITY
	var grey := Color(0.2, 0.21, 0.22)
	b.add_box(Vector3(0, 2.6, 0), Vector3(0.16, 5.2, 0.16), grey, xf)
	b.add_box(Vector3(2.0, 5.1, 0), Vector3(4.0, 0.12, 0.12), grey, xf)
	b.add_box(Vector3(3.6, 4.7, 0), Vector3(0.35, 1.0, 0.3), Color(0.04, 0.04, 0.04), xf)
	b.add_box(Vector3(3.6, 5.05, 0.16), Vector3(0.2, 0.2, 0.04), Color(0.8, 0.1, 0.08), xf, true)
	b.add_box(Vector3(3.6, 4.7, 0.16), Vector3(0.2, 0.2, 0.04), Color(0.45, 0.35, 0.05), xf, true)
	b.add_box(Vector3(3.6, 4.35, 0.16), Vector3(0.2, 0.2, 0.04), Color(0.1, 0.5, 0.2), xf, true)
	b.add_box(Vector3(3.6, 5.05, -0.16), Vector3(0.2, 0.2, 0.04), Color(0.8, 0.1, 0.08), xf, true)
	b.add_box(Vector3(3.6, 4.35, -0.16), Vector3(0.2, 0.2, 0.04), Color(0.1, 0.5, 0.2), xf, true)
	return b.to_mesh()


## Rooftop clutter: a few HVAC boxes and water tanks on large flat roofs.
func _roof_clutter(bi: int, ring: PackedVector2Array, top: float, t: Tile) -> void:
	var r := d.b_rect[bi]
	if r.get_area() < 140.0 or float(d.buildings[bi]["m"]) > 0.5:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d.buildings[bi]["id"]) & 0x7FFFFFFF
	var count := mini(1 + int(r.get_area() / 250.0), 6)
	for i in count:
		var c := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
		var sx := rng.randf_range(1.5, 3.2)
		var sz := rng.randf_range(1.2, 2.6)
		var corners: Array[Vector2] = [c + Vector2(sx, sz), c + Vector2(-sx, sz), c + Vector2(sx, -sz), c + Vector2(-sx, -sz)]
		var ok := true
		for q in corners:
			if not Geometry2D.is_point_in_polygon(q, ring):
				ok = false
				break
		if not ok:
			continue
		var hh := rng.randf_range(0.9, 2.2)
		if rng.randf() < 0.25:
			t.props.add_box(Vector3(c.x, top + 2.6, c.y), Vector3(2.6, 2.4, 2.6), Color(0.35, 0.3, 0.27))
			t.props.add_box(Vector3(c.x, top + 1.0, c.y), Vector3(2.0, 0.2, 2.0), Color(0.2, 0.2, 0.2))
			for lx in [-0.9, 0.9]:
				for lz in [-0.9, 0.9]:
					t.props.add_box(Vector3(c.x + lx, top + 0.5, c.y + lz), Vector3(0.12, 1.0, 0.12), Color(0.2, 0.2, 0.2))
		else:
			t.props.add_box(Vector3(c.x, top + hh * 0.5, c.y), Vector3(sx * 2.0, hh, sz * 2.0), Color(0.55, 0.57, 0.58).darkened(rng.randf() * 0.3))
			t.props.add_box(Vector3(c.x, top + hh + 0.1, c.y), Vector3(sx * 1.6, 0.2, sz * 1.6), Color(0.3, 0.3, 0.32))


# ------------------------------------------------------------------ buildings
func _hash(id: float, salt: int) -> float:
	var x: int = (int(id) * 73856093) ^ (salt * 19349663)
	x = (x ^ (x >> 15)) * 2246822519
	x = (x ^ (x >> 13)) & 0xFFFFFF
	return float(x % 100000) / 100000.0


func build_buildings() -> void:
	styles = CityStyles.new(d, str(d.meta.get("name", "ottawa")))
	for bi in d.buildings.size():
		var b: Dictionary = d.buildings[bi]
		var ring: PackedVector2Array = d.b_rings[bi]
		if ring.size() < 3:
			continue
		# orient so the outward normal of edge d is (-d.z, 0, d.x)
		var area := 0.0
		for i in ring.size():
			var q := ring[(i + 1) % ring.size()]
			area += ring[i].x * q.y - q.x * ring[i].y
		if area > 0.0:
			ring.reverse()
		var base := d.b_base[bi]
		var top := d.b_top[bi]
		var mh: float = b["m"]
		var bottom := base + mh - (1.2 if mh < 0.5 else 0.0)
		var cen := d.b_rect[bi].get_center()
		var t := _tile_at(cen.x, cen.y)
		var id: float = b["id"]
		var cls: String = b.get("c", "")
		var u := _hash(id, 1)
		var style := 0
		if cls == "h":
			style = 0 if u < 0.5 else 2
		elif cls == "c":
			style = [1, 2, 1][int(u * 2.99)]
		else:
			style = int(u * 2.99)
		if styles.styles.has(bi) and _build_styled(bi, ring, base, bottom, top, t):
			continue
		var tall: float = b["h"]
		var glass := (tall >= 40.0 and _hash(id, 4) < 0.85) or (cls == "c" and tall > 20.0 and _hash(id, 4) < 0.2)
		var color := Color((style + 0.5) / 3.0, _hash(id, 2), _hash(id, 3), 1.0 if glass else 0.0)
		var wb := t.wall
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
			var v1 := top - base
			var l2 := Vector2(l, top - base)
			var b0 := wb.vert(Vector3(p0.x, bottom, p0.y), nrm, Vector2(u0, v0), color, tg, l2)
			var t0 := wb.vert(Vector3(p0.x, top, p0.y), nrm, Vector2(u0, v1), color, tg, l2)
			var b1 := wb.vert(Vector3(p1.x, bottom, p1.y), nrm, Vector2(u0 + l, v0), color, tg, l2)
			var t1 := wb.vert(Vector3(p1.x, top, p1.y), nrm, Vector2(u0 + l, v1), color, tg, l2)
			wb.tri(b0, t0, t1)
			wb.tri(b0, t1, b1)
			u0 += l
		var idx := Geometry2D.triangulate_polygon(ring)
		if idx.is_empty():
			var hull := Geometry2D.convex_hull(ring)
			if hull.size() > 3:
				hull.remove_at(hull.size() - 1)
				ring = hull
				idx = Geometry2D.triangulate_polygon(ring)
		if idx.is_empty():
			continue
		var rb := t.roof
		var first := rb.v.size()
		for p in ring:
			rb.vert(Vector3(p.x, top, p.y), Vector3.UP, p * 0.25)
		for k in range(0, idx.size(), 3):
			rb.tri_up(first + idx[k], first + idx[k + 1], first + idx[k + 2])
		_roof_clutter(bi, ring, top, t)
		if mh >= 0.5:
			var f2 := rb.v.size()
			for p in ring:
				rb.vert(Vector3(p.x, base + mh, p.y), Vector3.DOWN, p * 0.25)
			for k in range(0, idx.size(), 3):
				rb.tri_down(f2 + idx[k], f2 + idx[k + 1], f2 + idx[k + 2])


## Styled path (tag colours, roof shapes, signage, hand-tuned landmarks). Returns false to fall back to the generic build.
func _build_styled(bi: int, ring: PackedVector2Array, base: float, bottom: float, top: float, t: Tile) -> bool:
	var st: Dictionary = styles.styles[bi]
	var wall_top := StyledBuilding.build(t, ring, base, bottom, top, st, int(d.buildings[bi]["id"]))
	if st.has("feats"):
		LandmarkFeatures.build(t, ring, base, wall_top, top, st["feats"], d)
	var used := -1
	if st.has("sign"):
		used = _add_sign(ring, base, wall_top, st["sign"], t, -1)
	if st.has("sign2"):
		_add_sign(ring, base, wall_top, st["sign2"], t, used)
	if st.has("portico"):
		var pc: Dictionary = st["portico"]
		var e := _pick_edge(ring, int(pc.get("edge", -1)), -1)
		if e >= 0:
			var a := ring[e]
			var b := ring[(e + 1) % ring.size()]
			var dn := (b - a).normalized()
			var nrm := Vector3(-dn.y, 0.0, dn.x)
			var mid := (a + b) * 0.5 + Vector2(nrm.x, nrm.z) * float(pc.get("depth", 2.2)) * 0.5
			var fd := {"n": pc.get("n", 8), "span": pc.get("span", 14.0), "r": pc.get("r", 0.55), "h": float(pc.get("h", 8.0)),
				"yaw": rad_to_deg(atan2(nrm.x, nrm.z)), "color": pc.get("color", "#d8d2c2"), "depth": pc.get("depth", 2.2), "pediment": pc.get("pediment", true)}
			LandmarkFeatures.columns(t.sd, mid, base, fd)
	_roof_clutter_styled(bi, ring, wall_top, t, st)
	return true


func _roof_clutter_styled(bi: int, ring: PackedVector2Array, top: float, t: Tile, st: Dictionary) -> void:
	if str(st.get("shape", "")) == "" and not st.has("hand"):
		_roof_clutter(bi, ring, top, t)


var _segs: Array = []   # [a, b, rank] of drivable roads (lazy)


func _near_segs(c: Vector2, r: float) -> Array:
	if _segs.is_empty():
		for rd in d.roads:
			var rank: int = RANK.get(str(rd["t"]), 0)
			if rank < 2:
				continue
			var pts: Array = rd["p"]
			for i in pts.size() - 1:
				_segs.append([Vector2(pts[i][0], pts[i][1]), Vector2(pts[i + 1][0], pts[i + 1][1]), rank])
	var out: Array = []
	for s in _segs:
		if Geometry2D.get_closest_point_to_segment(c, s[0], s[1]).distance_to(c) < r:
			out.append(s)
	return out


func _road_cost(p: Vector2, near: Array) -> float:
	var best := 1e9
	for s in near:
		var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
		best = minf(best, p.distance_to(q) - int(s[2]) * 1.2)
	return best


## Edge index (clockwise ring) whose outward side faces the busiest nearby road; skip = edge to avoid.
func _pick_edge(ring: PackedVector2Array, forced: int, skip: int) -> int:
	if forced >= 0:
		return forced
	var cnt := ring.size()
	var cen := Vector2.ZERO
	for p in ring:
		cen += p
	cen /= float(cnt)
	var near := _near_segs(cen, 150.0)
	var best := -1
	var best_cost := 1e9
	for i in cnt:
		if i == skip:
			continue
		var p0 := ring[i]
		var p1 := ring[(i + 1) % cnt]
		var l := p0.distance_to(p1)
		if l < 6.0:
			continue
		var dn := (p1 - p0) / l
		var cost := _road_cost((p0 + p1) * 0.5 + Vector2(-dn.y, dn.x) * 6.0, near) - l * 0.05
		if cost < best_cost:
			best_cost = cost
			best = i
	return best


func _add_sign(ring: PackedVector2Array, base: float, wall_top: float, sg: Dictionary, t: Tile, skip: int) -> int:
	var best := _pick_edge(ring, int(sg.get("edge", -1)), skip)
	var lower := 0.0
	if best < 0:
		best = _pick_edge(ring, -1, -1)
		lower = 4.2
	if best < 0:
		return -1
	var cnt := ring.size()
	var a := ring[best]
	var b := ring[(best + 1) % cnt]
	var l := a.distance_to(b)
	var dn := (b - a) / l
	var nrm := Vector3(-dn.y, 0.0, dn.x)
	var mid := (a + b) * 0.5
	var sy: float = float(sg.get("h", 0.0))
	var hh := (wall_top - base)
	var y: float = base + sy if sy > 0.0 else wall_top - clampf(hh * 0.12, 1.6, 3.2) - lower
	var w: float = float(sg.get("w", 0.0))
	if w <= 0.0:
		w = clampf(l * 0.8, 4.0, 22.0)
	var txt: String = str(sg["text"]).replace(" | ", "
").replace("|", "
")
	var logo := styles.logo_for(txt)
	var lines := txt.split("
")
	var font := ThemeDB.fallback_font
	var widest := 1.0
	for ln in lines:
		widest = maxf(widest, font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	var max_h := 3.0 + clampf((hh - 30.0) / 30.0, 0.0, 1.0) * 2.0
	var text_w := w * (0.72 if logo != null else 1.0)
	var px := minf(text_w / widest, max_h / (64.0 * 1.25 * lines.size()))
	var tw := widest * px
	var th := 64.0 * 1.25 * lines.size() * px
	var plate_w := tw + 1.4 + (w * 0.28 if logo != null else 0.0)
	signs.append({"text": txt, "color": sg["color"], "pos": Vector3(mid.x, y, mid.y) + nrm * 0.32, "nrm": nrm, "w": plate_w, "px": px, "logo": logo, "tw": tw})
	StyledBuilding.box(t.sd, Vector3(mid.x, y, mid.y) + nrm * 0.12, Vector3(plate_w, th + 0.9, 0.24), nrm, Color(0.05, 0.05, 0.06, 0.0))
	return best


# ------------------------------------------------------------------ parks, trees, water
## Park / wood mask image (1 px = 1 m): red = grass.
func build_park_mask() -> Image:
	var sz := int(d.size)
	var img := Image.create(sz, sz, false, Image.FORMAT_R8)
	img.fill(Color(0, 0, 0))
	for pk in d.parks:
		var ring := CityData.to_ring(pk["r"])
		var spans := CityData.scan_spans(ring, -d.half, 1.0, sz, -d.half, 1.0, sz)
		for r in spans:
			var sp: PackedInt32Array = spans[r]
			for k in range(0, sp.size(), 2):
				img.fill_rect(Rect2i(sp[k], int(r), sp[k + 1] - sp[k] + 1, 1), Color(1, 0, 0))
	return img


func scatter_trees() -> void:
	for tp in d.trees:
		var x: float = tp[0]
		var z: float = tp[1]
		_add_tree(x, z, false)
	for pk in d.parks:
		if tree_budget <= 0:
			break
		var ring := CityData.to_ring(pk["r"])
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for p in ring:
			mn = mn.min(p)
			mx = mx.max(p)
		var area := 0.0
		for i in ring.size():
			var q := ring[(i + 1) % ring.size()]
			area += ring[i].x * q.y - q.x * ring[i].y
		area = absf(area) * 0.5
		var wood: bool = pk.get("wood", false)
		var want := mini(int(area / (140.0 if wood else 420.0)), 260 if wood else 90)
		var tries := 0
		while want > 0 and tries < want * 6:
			tries += 1
			var pt := Vector2(_rng.randf_range(mn.x, mx.x), _rng.randf_range(mn.y, mx.y))
			if absf(pt.x) > d.half or absf(pt.y) > d.half or not Geometry2D.is_point_in_polygon(pt, ring):
				continue
			if d.in_building(pt.x, pt.y):
				continue
			_add_tree(pt.x, pt.y, wood)
			want -= 1


func _add_tree(x: float, z: float, sapling: bool, street: bool = false) -> void:
	if tree_budget <= 0 or absf(x) > d.half or absf(z) > d.half or d.in_building(x, z):
		return
	if d.height0(x, z) - d.height(x, z) > 1.0:
		return
	tree_budget -= 1
	var s := _rng.randf_range(0.75, 1.35) * (1.25 if street else 1.0)
	var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s))
	var tr := Transform3D(basis, Vector3(x, d.height(x, z), z))
	var t := _tile_at(x, z)
	if sapling:
		t.saplings.append(tr)
	elif street:
		t.street_trees.append(tr)       # same mesh as trees; these get a trunk collider and can break
	else:
		t.trees.append(tr)


func scatter_lamps() -> void:
	for lp in d.lamps:
		var x: float = lp[0]
		var z: float = lp[1]
		if absf(x) > d.half or absf(z) > d.half:
			continue
		var tr := Transform3D(Basis(Vector3.UP, _rng.randi_range(0, 3) * PI * 0.5), Vector3(x, d.height(x, z) + 0.1, z))
		_tile_at(x, z).lamps.append(tr)


func build_water() -> MeshBuf:
	var b := MeshBuf.new()
	for wi in d.water.size():
		var ring := CityData.to_ring(d.water[wi]["r"])
		var idx := Geometry2D.triangulate_polygon(ring)
		if idx.is_empty():
			continue
		var y: float = d.water_levels[wi]
		var first := b.v.size()
		for p in ring:
			b.vert(Vector3(p.x, y, p.y), Vector3.UP, p * 0.1)
		for k in range(0, idx.size(), 3):
			b.tri_up(first + idx[k], first + idx[k + 1], first + idx[k + 2])
	return b
