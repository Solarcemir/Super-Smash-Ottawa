class_name VehicleKit
extends RefCounted
## Rideable vehicles parked by Parliament (session spawns the pads). A fighter that enters one *becomes* it:
## Fighter.vehicle = kind -> the character model hides, this mesh shows, Fighter._move_vehicle() drives,
## and LMB / Q fire the vehicle weapons below (vehicle_fx.gd). Networking reuses the fighter's own sync.
##   tank:  drives (WASD), LMB cannon, Q machine gun
##   heli:  flies (WASD, Space up, Shift down), LMB rockets, Q minigun
##   plane: always flying forward (W faster, S slower, Space climb, Shift dive), LMB homing missiles, Q bomb
## Inside a vehicle you take half damage; a KO sends the vehicle back to its pad.

const SPEC := {
	"tank": {"speed": 16.0, "label": "TANK"},
	"heli": {"speed": 24.0, "label": "HELICOPTER"},
	"plane": {"speed": 42.0, "label": "PLANE"},
	"trex": {"speed": 21.0, "label": "T-REX", "cam": 13.0},
	"ptero": {"speed": 28.0, "label": "PTERODACTYL", "cam": 14.0},
	"bronto": {"speed": 10.0, "label": "GIANT BRONTOSAURUS", "cam": 26.0},
}
const WEAPONS := {
	"tank": [["tank_cannon", "Cannon", 1.2, 95.0, 28.0], ["tank_mg", "Machine Gun", 0.12, 9.0, 3.0]],
	"heli": [["heli_rockets", "Rockets", 0.7, 45.0, 18.0], ["heli_minigun", "Minigun", 0.09, 7.0, 2.0]],
	"plane": [["plane_missiles", "Homing Missiles", 1.0, 60.0, 22.0], ["plane_bomb", "Bomb", 2.5, 160.0, 35.0]],
	"trex": [["trex_bite", "Chomp", 0.6, 90.0, 30.0], ["trex_roar", "Roar", 6.0, 40.0, 26.0]],
	"ptero": [["ptero_eggs", "Ornament Eggs", 0.5, 55.0, 18.0], ["ptero_screech", "Screech", 5.0, 30.0, 22.0]],
	"bronto": [["bronto_stomp", "Mega Stomp", 1.6, 120.0, 38.0], ["bronto_tail", "Tail Whip", 3.0, 90.0, 45.0]],
}
static var _abs: Dictionary = {}
## Mounts: the rider stays visible, crouched on the saddle (offset from the fighter origin).
const SADDLE := {"trex": Vector3(0, 4.7, 0.3), "ptero": Vector3(0, 2.1, 0.2), "bronto": Vector3(0, 9.75, -1.8)}


static func is_mount(kind: String) -> bool:
	return SADDLE.has(kind)


static func saddle(kind: String) -> Vector3:
	return SADDLE.get(kind, Vector3.ZERO)


## LMB (slot 0) / Q (slot 1) weapon of a vehicle.
static func weapon(kind: String, slot: int) -> AbilityDef:
	var key := "%s_%d" % [kind, slot]
	if not _abs.has(key):
		var w: Array = WEAPONS[kind][slot]
		var ab := AbilityDef.new()
		ab.id = StringName(w[0])
		ab.display_name = w[1]
		ab.slot = slot
		ab.cooldown = w[2]
		ab.cast_time = 0.0
		ab.damage = w[3]
		ab.knockback = w[4]
		ab.effect_scene = load("res://fighters/core/vehicles/vehicle_fx.tscn") as PackedScene
		_abs[key] = ab
	return _abs[key]


static func _box(parent: Node3D, pos: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.rotation = rot
	mi.material_override = Fx.solid_material(col, 0.05)
	parent.add_child(mi)
	return mi


static func _cyl(parent: Node3D, pos: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	mi.mesh = c
	mi.position = pos
	mi.rotation = rot
	mi.material_override = Fx.solid_material(col, 0.05)
	parent.add_child(mi)
	return mi


## The vehicle model (faces -Z like fighters). Rotors spin by themselves.
static func build(kind: String) -> Node3D:
	if kind in ["trex", "ptero", "bronto"]:
		return DinoKit.make(kind)
	var root := Node3D.new()
	root.name = "VehicleMesh"
	match kind:
		"tank":
			var g := Color(0.28, 0.36, 0.22)
			_box(root, Vector3(0, 0.75, 0), Vector3(3.2, 1.1, 5.4), g)
			_box(root, Vector3(1.75, 0.5, 0), Vector3(0.45, 1.0, 5.8), Color(0.12, 0.12, 0.12))
			_box(root, Vector3(-1.75, 0.5, 0), Vector3(0.45, 1.0, 5.8), Color(0.12, 0.12, 0.12))
			_box(root, Vector3(0, 1.7, 0.3), Vector3(2.0, 0.9, 2.4), g.lightened(0.08))
			_cyl(root, Vector3(0, 1.75, -2.2), 0.16, 3.2, g.darkened(0.3), Vector3(PI * 0.5, 0, 0))
			_box(root, Vector3(0, 1.9, -0.6), Vector3(0.5, 0.2, 0.5), Color(0.85, 0.1, 0.1))  # star plate
		"heli":
			var b := Color(0.2, 0.24, 0.28)
			_box(root, Vector3(0, 1.4, 0), Vector3(2.0, 1.8, 4.0), b)
			_box(root, Vector3(0, 1.6, -1.6), Vector3(1.7, 1.2, 1.2), Color(0.45, 0.7, 0.9))  # canopy
			_box(root, Vector3(0, 1.7, 3.4), Vector3(0.4, 0.5, 3.6), b)
			_box(root, Vector3(0, 2.3, 5.0), Vector3(0.15, 1.2, 0.8), b)
			for s in [-1.0, 1.0]:
				_box(root, Vector3(s * 0.9, 0.25, 0), Vector3(0.12, 0.12, 3.6), Color(0.1, 0.1, 0.1))
			var rotor := Node3D.new()
			rotor.position = Vector3(0, 2.55, 0)
			root.add_child(rotor)
			_box(rotor, Vector3.ZERO, Vector3(9.0, 0.06, 0.35), Color(0.08, 0.08, 0.08))
			_box(rotor, Vector3.ZERO, Vector3(0.35, 0.06, 9.0), Color(0.08, 0.08, 0.08))
			_spin(rotor, Vector3.UP, 0.12)
		"plane":
			var p := Color(0.62, 0.66, 0.7)
			_cyl(root, Vector3(0, 1.3, 0), 0.6, 7.0, p, Vector3(PI * 0.5, 0, 0))
			_box(root, Vector3(0, 1.2, 0.2), Vector3(9.5, 0.14, 1.6), p.darkened(0.1))   # wings
			_box(root, Vector3(0, 1.4, 3.1), Vector3(3.4, 0.1, 0.9), p.darkened(0.1))   # tailplane
			_box(root, Vector3(0, 2.1, 3.2), Vector3(0.12, 1.4, 1.0), Color(0.85, 0.1, 0.12))  # fin
			_box(root, Vector3(0, 1.75, -1.6), Vector3(0.7, 0.5, 1.4), Color(0.4, 0.65, 0.9))  # cockpit
			var prop := Node3D.new()
			prop.position = Vector3(0, 1.3, -3.6)
			root.add_child(prop)
			_box(prop, Vector3.ZERO, Vector3(2.6, 0.18, 0.06), Color(0.1, 0.1, 0.1))
			_spin(prop, Vector3.FORWARD, 0.08)
	return root


static func _spin(n: Node3D, axis: Vector3, period: float) -> void:
	var tw := n.create_tween().set_loops()
	tw.tween_method(func(a: float) -> void: n.basis = Basis(axis, a), 0.0, TAU, period)
