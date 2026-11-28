class_name CityData
extends RefCounted
## Loads game/cities/<name>/city.json + heightmap.bin, carves water into the terrain and indexes buildings.
## Coordinates: +X east, -Z north, +Y up, metres around the city centre.

const CELL := 32.0

var meta: Dictionary = {}
var buildings: Array = []
var roads: Array = []
var water: Array = []
var parks: Array = []
var trees: Array = []
var lamps: Array = []
var landmarks: Array = []
var graph: Dictionary = {}

var n := 2
var step := 4.0
var size := 1200.0
var half := 600.0
var hm := PackedFloat32Array()    # carved terrain (what gets built)
var hm0 := PackedFloat32Array()   # original terrain (bridges use it)
var water_levels := PackedFloat32Array()

# Per-building data (same index as `buildings`)
var b_rings: Array[PackedVector2Array] = []
var b_rect: Array[Rect2] = []
var b_base := PackedFloat32Array()   # ground y (lowest point under the footprint)
var b_top := PackedFloat32Array()    # absolute roof y
var _grid: Dictionary = {}


func load_city(city: String) -> bool:
	var dir := "res://cities/%s/" % city
	var f := FileAccess.open(dir + "city.json", FileAccess.READ)
	if f == null:
		push_error("[city] missing %scity.json - run factory/city/fetch_city.py" % dir)
		return false
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	f.close()
	meta = d["meta"]
	buildings = d["buildings"]
	roads = d["roads"]
	water = d["water"]
	parks = d["parks"]
	trees = d["trees"]
	lamps = d["lamps"]
	landmarks = d["landmarks"]
	graph = d["graph"]
	n = int(meta["hm_n"])
	step = float(meta["hm_step"])
	size = float(meta["size_m"])
	half = size * 0.5
	var hf := FileAccess.open(dir + "heightmap.bin", FileAccess.READ)
	if hf != null and hf.get_length() >= n * n * 4:
		hm0 = hf.get_buffer(n * n * 4).to_float32_array()
		hf.close()
	else:
		hm0 = PackedFloat32Array()
		hm0.resize(n * n)
	hm = hm0.duplicate()
	_carve_water()
	_index_buildings()
	return true


static func sample(arr: PackedFloat32Array, cnt: int, stp: float, hf: float, x: float, z: float) -> float:
	var gx := clampf((x + hf) / stp, 0.0, cnt - 1.001)
	var gz := clampf((z + hf) / stp, 0.0, cnt - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var a := arr[j * cnt + i]
	var b := arr[j * cnt + i + 1]
	var c := arr[(j + 1) * cnt + i]
	var e := arr[(j + 1) * cnt + i + 1]
	return lerpf(lerpf(a, b, fx), lerpf(c, e, fx), fz)


func height(x: float, z: float) -> float:
	return sample(hm, n, step, half, x, z)


func height0(x: float, z: float) -> float:
	return sample(hm0, n, step, half, x, z)


## For every row r (row_z0 + r*dz) returns the inclusive column spans [c0, c1, c0, c1...] whose centres
## (col_x0 + c*dx) lie inside the ring. Scanline fill, cheap for huge polygons.
static func scan_spans(ring: PackedVector2Array, row_z0: float, dz: float, nrows: int, col_x0: float, dx: float, ncols: int) -> Dictionary:
	var out := {}
	if ring.size() < 3:
		return out
	var zmin := INF
	var zmax := -INF
	for p in ring:
		zmin = minf(zmin, p.y)
		zmax = maxf(zmax, p.y)
	var r0 := maxi(0, ceili((zmin - row_z0) / dz))
	var r1 := mini(nrows - 1, floori((zmax - row_z0) / dz))
	var cnt := ring.size()
	for r in range(r0, r1 + 1):
		var z := row_z0 + r * dz
		var xs: Array[float] = []
		for i in cnt:
			var a := ring[i]
			var b := ring[(i + 1) % cnt]
			if (a.y > z) != (b.y > z):
				xs.append(a.x + (z - a.y) / (b.y - a.y) * (b.x - a.x))
		xs.sort()
		var spans := PackedInt32Array()
		for k in range(0, xs.size() - 1, 2):
			var c0 := maxi(0, ceili((xs[k] - col_x0) / dx))
			var c1 := mini(ncols - 1, floori((xs[k + 1] - col_x0) / dx))
			if c1 >= c0:
				spans.append(c0)
				spans.append(c1)
		if spans.size() > 0:
			out[r] = spans
	return out


static func to_ring(a: Array) -> PackedVector2Array:
	var r := PackedVector2Array()
	r.resize(a.size())
	for i in a.size():
		var p: Array = a[i]
		r[i] = Vector2(p[0], p[1])
	return r


func _carve_water() -> void:
	water_levels.resize(water.size())
	for wi in water.size():
		var ring := to_ring(water[wi]["r"])
		var hs: Array[float] = []
		for p in ring:
			hs.append(height0(p.x, p.y))
		hs.sort()
		var level: float = hs[hs.size() / 2] - 0.3 if not hs.is_empty() else 0.0
		water_levels[wi] = level
		var spans := scan_spans(ring, -half, step, n, -half, step, n)
		for r in spans:
			var sp: PackedInt32Array = spans[r]
			for k in range(0, sp.size(), 2):
				for c in range(sp[k], sp[k + 1] + 1):
					var ix: int = int(r) * n + c
					hm[ix] = minf(hm[ix], level - 2.5)


func _index_buildings() -> void:
	var cnt := buildings.size()
	b_rings.resize(cnt)
	b_rect.resize(cnt)
	b_base.resize(cnt)
	b_top.resize(cnt)
	for i in cnt:
		var b: Dictionary = buildings[i]
		var ring := to_ring(b["r"])
		b_rings[i] = ring
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		var base := INF
		for p in ring:
			mn = mn.min(p)
			mx = mx.max(p)
			base = minf(base, height(p.x, p.y))
		var c := (mn + mx) * 0.5
		base = minf(base, height(c.x, c.y))
		b_rect[i] = Rect2(mn, mx - mn)
		b_base[i] = base
		b_top[i] = base + float(b["h"])
		var x0 := floori(mn.x / CELL)
		var x1 := floori(mx.x / CELL)
		var z0 := floori(mn.y / CELL)
		var z1 := floori(mx.y / CELL)
		for cz in range(z0, z1 + 1):
			for cx in range(x0, x1 + 1):
				var k := Vector2i(cx, cz)
				if not _grid.has(k):
					_grid[k] = PackedInt32Array()
				var arr: PackedInt32Array = _grid[k]
				arr.append(i)
				_grid[k] = arr


func in_building(x: float, z: float) -> bool:
	var k := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _grid.has(k):
		return false
	var p := Vector2(x, z)
	for i in (_grid[k] as PackedInt32Array):
		if b_rect[i].has_point(p) and int(buildings[i]["m"]) == 0 and Geometry2D.is_point_in_polygon(p, b_rings[i]):
			return true
	return false


## Highest roof y of any building overlapping the disc (x, z, r); -INF when none.
func roof_near(x: float, z: float, r: float) -> float:
	var best := -INF
	var x0 := floori((x - r) / CELL)
	var x1 := floori((x + r) / CELL)
	var z0 := floori((z - r) / CELL)
	var z1 := floori((z + r) / CELL)
	var box := Rect2(x - r, z - r, 2.0 * r, 2.0 * r)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var k := Vector2i(cx, cz)
			if _grid.has(k):
				for i in (_grid[k] as PackedInt32Array):
					if b_rect[i].intersects(box):
						best = maxf(best, b_top[i])
	return best
