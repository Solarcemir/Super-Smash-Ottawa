extends AbilityEffect
## Minimal ability effect used by core_tests: a short melee hitbox in front of the caster.


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim_point: Vector3) -> void:
	lifetime = 0.5
	super.start(p_caster, p_ability, p_aim_point)
	var sphere := SphereShape3D.new()
	sphere.radius = 1.2
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0.0, 1.0, -1.2)), 0.2)
