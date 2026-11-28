extends AbilityEffect
## Placeholder ability used by characters that don't have their own abilities yet (CharacterDef.load_by_id
## fallback): a sphere hitbox in front of the caster plus a short glowing flash in the aura colour.
## Size grows with the ability's knockback so basic / power / ultimate feel different.


func start(p_caster: Fighter, p_ability: AbilityDef, p_aim_point: Vector3) -> void:
	lifetime = 0.6
	super.start(p_caster, p_ability, p_aim_point)
	var radius := clampf(p_ability.knockback / 10.0, 1.0, 6.0)
	var ahead := 1.2 if radius <= 2.5 else 0.0  # big ones are centred on the caster (area burst)
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	make_hitbox(sphere, Transform3D(Basis(), Vector3(0.0, 1.0, -ahead)), 0.15)
	_flash(Vector3(0.0, 1.0, -ahead), radius)


func _flash(at: Vector3, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	var c := caster.def.aura_color if caster and caster.def else Color.WHITE
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(c.r, c.g, c.b, 0.9)
	mi.material_override = mat
	add_child(mi)
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.4, 0.25).from(Vector3.ONE * 0.3)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
