class_name MeshBuf
extends RefCounted
## Plain-array mesh accumulator (much faster than SurfaceTool). Optionally records
## collision triangles (flat vertex list) while triangles are added.

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var tan := PackedFloat32Array()
var idx := PackedInt32Array()
var faces := PackedVector3Array()
var collide := false
var with_uv2 := false
var with_color := false
var with_tangent := false


func vert(p: Vector3, nrm: Vector3, u: Vector2 = Vector2.ZERO, c: Color = Color.WHITE, t: Vector3 = Vector3.RIGHT, u2: Vector2 = Vector2.ZERO) -> int:
	v.append(p)
	n.append(nrm)
	uv.append(u)
	if with_color:
		col.append(c)
	if with_uv2:
		uv2.append(u2)
	if with_tangent:
		tan.append(t.x)
		tan.append(t.y)
		tan.append(t.z)
		tan.append(1.0)
	return v.size() - 1


## Godot front faces are clockwise.
func tri(a: int, b: int, c: int) -> void:
	idx.append(a)
	idx.append(b)
	idx.append(c)
	if collide:
		faces.append(v[a])
		faces.append(v[b])
		faces.append(v[c])


## Adds the triangle so that its face normal points up (+Y).
func tri_up(a: int, b: int, c: int) -> void:
	var nn := (v[c] - v[a]).cross(v[b] - v[a])
	if nn.y >= 0.0:
		tri(a, b, c)
	else:
		tri(a, c, b)


func tri_down(a: int, b: int, c: int) -> void:
	var nn := (v[c] - v[a]).cross(v[b] - v[a])
	if nn.y <= 0.0:
		tri(a, b, c)
	else:
		tri(a, c, b)


## Adds the triangle wound so that it faces the given direction.
func tri_facing(a: int, b: int, c: int, dir: Vector3) -> void:
	var nn := (v[c] - v[a]).cross(v[b] - v[a])
	if nn.dot(dir) >= 0.0:
		tri(a, b, c)
	else:
		tri(a, c, b)


func is_empty() -> bool:
	return idx.is_empty()


func to_mesh(into: ArrayMesh = null) -> ArrayMesh:
	var mesh := into if into != null else ArrayMesh.new()
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	if with_uv2:
		arr[Mesh.ARRAY_TEX_UV2] = uv2
	if with_color:
		arr[Mesh.ARRAY_COLOR] = col
	if with_tangent:
		arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Axis-aligned box (local space, then transformed by xf) with a vertex colour; needs with_color.
func add_box(c: Vector3, sz: Vector3, color: Color, xf: Transform3D = Transform3D.IDENTITY, emit: bool = false) -> void:
	var eu := Vector2(1.0, 0.0) if emit else Vector2.ZERO
	var h := sz * 0.5
	var dirs: Array[Vector3] = [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	for dir in dirs:
		var ax := Vector3.UP if absf(dir.y) < 0.5 else Vector3.RIGHT
		var u := dir.cross(ax).normalized()
		var w := dir.cross(u).normalized()
		var ctr := c + Vector3(dir.x * h.x, dir.y * h.y, dir.z * h.z)
		var ue := Vector3(absf(u.x) * h.x, absf(u.y) * h.y, absf(u.z) * h.z).length()
		var we := Vector3(absf(w.x) * h.x, absf(w.y) * h.y, absf(w.z) * h.z).length()
		var nrm := xf.basis * dir
		var i0 := vert(xf * (ctr - u * ue - w * we), nrm, eu, color)
		var i1 := vert(xf * (ctr + u * ue - w * we), nrm, eu, color)
		var i2 := vert(xf * (ctr + u * ue + w * we), nrm, eu, color)
		var i3 := vert(xf * (ctr - u * ue + w * we), nrm, eu, color)
		tri_facing(i0, i1, i2, nrm)
		tri_facing(i0, i2, i3, nrm)
