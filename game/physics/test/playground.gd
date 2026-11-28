extends Node3D
## Flat test arena with every obstacle the rigs must handle. Built in code, forward is -Z.
## Columns (x) keep tests apart; see run_tests.gd for what is used where.

var _mat_a := _make_mat(Color(0.55, 0.57, 0.6))
var _mat_b := _make_mat(Color(0.72, 0.5, 0.35))
var _mat_ground := _make_mat(Color(0.32, 0.36, 0.3))


func _ready() -> void:
	_environment()
	box(Vector3(400.0, 1.0, 400.0), Vector3(0.0, -0.5, 0.0), 0.0, _mat_ground)           # ground
	box(Vector3(6.0, 0.15, 10.0), Vector3(-50.0, 0.075, -8.0), 0.0, _mat_b)               # 15 cm curb/sidewalk
	for i in range(1, 9):                                                                  # stairs, 18 cm steps
		box(Vector3(2.0, 0.18 * i, 0.3), Vector3(-40.0, 0.09 * i, -3.0 - 0.3 * (i - 0.5)), 0.0, _mat_b)
	box(Vector3(2.0, 1.44, 4.0), Vector3(-40.0, 0.72, -7.4), 0.0, _mat_b)                 # stair landing
	box(Vector3(10.0, 4.0, 1.0), Vector3(-30.0, 2.0, -10.0), 0.0, _mat_a)                 # thick wall, face z=-9.5
	thin_wall(Vector3(-20.0, 0.0, -10.0), 8.0, 4.0)                                        # trimesh wall z=-10
	box(Vector3(8.0, 3.0, 8.0), Vector3(-10.0, 1.5, -4.0), 0.0, _mat_a)                   # 3 m ledge, edge z=-8
	ramp(Vector3(0.0, 0.0, -2.0), 25.0, 12.0, 4.0)                                         # 25 deg ramp
	box(Vector3(10.0, 4.0, 1.0), Vector3(30.0, 2.0, 0.0), 0.0, _mat_a)                    # car thick wall, face z=+0.5
	thin_wall(Vector3(60.0, 0.0, 0.0), 10.0, 4.0)                                          # car thin wall z=0
	thin_wall(Vector3(90.0, 0.0, 0.0), 12.0, 10.0)                                         # drone thin wall z=0


func _make_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _environment() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


## Static box on layer world_static. Rotation about X in degrees.
func box(size: Vector3, pos: Vector3, rot_x_deg: float, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.WORLD_STATIC
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation.x = deg_to_rad(rot_x_deg)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	sb.add_child(mi)
	add_child(sb)
	return sb


## Zero-thickness trimesh wall facing +Z, bottom-centre at `base`. Backface collision on, like
## the single-sided building shells the city builder will produce.
func thin_wall(base: Vector3, width: float, height: float) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = PhysicsLayers.WORLD_STATIC
	sb.collision_mask = 0
	sb.position = base
	var hw := width * 0.5
	var faces := PackedVector3Array([
		Vector3(-hw, 0.0, 0.0), Vector3(hw, 0.0, 0.0), Vector3(hw, height, 0.0),
		Vector3(-hw, 0.0, 0.0), Vector3(hw, height, 0.0), Vector3(-hw, height, 0.0)])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(width, height)
	mi.mesh = q
	mi.position.y = height * 0.5
	var m := _make_mat(Color(0.8, 0.3, 0.3))
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	sb.add_child(mi)
	add_child(sb)
	return sb


## Ramp whose low end touches the ground at `low`, rising toward -Z.
func ramp(low: Vector3, angle_deg: float, length: float, width: float) -> void:
	var thick := 0.5
	var b := Basis(Vector3.RIGHT, deg_to_rad(angle_deg))
	var center := low - b * Vector3(0.0, thick * 0.5, length * 0.5)
	var sb := box(Vector3(width, thick, length), center, 0.0, _mat_a)
	sb.basis = b
