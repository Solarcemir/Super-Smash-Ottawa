class_name AbilityEffect
extends Node3D
## Base of every ability effect scene (docs/ARCHITECTURE.md).
## Spawned on EVERY peer so the visuals play everywhere; only the host applies damage (Hitbox checks it).
## Subclasses override start() and call super.start(...) first, then build visuals + hitboxes:
##
##   func start(p_caster: Fighter, p_ability: AbilityDef, aim_point: Vector3) -> void:
##       super.start(p_caster, p_ability, aim_point)
##       make_hitbox(SphereShape3D.new(), Transform3D(Basis(), Vector3(0, 1, -1.5)), 0.15)

var caster: Fighter
var ability: AbilityDef
var aim_point := Vector3.ZERO
var lifetime := 2.0  ## the effect frees itself after this many seconds (<= 0: never)


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim_point: Vector3) -> void:
	caster = p_caster
	ability = p_ability
	aim_point = p_aim_point
	if lifetime > 0.0:
		get_tree().create_timer(lifetime).timeout.connect(queue_free)


## Adds a Hitbox child that hits each fighter at most once and switches off after active_time.
## knock_dir: world direction of the knockback (default: away from the hitbox centre, slightly up).
func make_hitbox(shape: Shape3D, local_xform := Transform3D.IDENTITY, active_time := 0.15,
		knock_dir := Vector3.ZERO) -> Hitbox:
	var hb := Hitbox.new()
	var cs := CollisionShape3D.new()
	if shape is SphereShape3D:
		(shape as SphereShape3D).radius *= Hitbox.AREA_SCALE
	elif shape is BoxShape3D:
		(shape as BoxShape3D).size *= Hitbox.AREA_SCALE
	cs.shape = shape
	hb.add_child(cs)
	hb.transform = local_xform
	hb.setup(caster, ability, knock_dir)
	add_child(hb)
	if active_time > 0.0:
		get_tree().create_timer(active_time).timeout.connect(hb.disable)
	return hb


## Direction from the caster toward the aim point on the horizontal plane (fallback: caster facing).
func aim_dir_flat() -> Vector3:
	var d := aim_point - global_position
	d.y = 0.0
	if d.length() < 0.01 and caster:
		d = -caster.global_basis.z
	return d.normalized()
