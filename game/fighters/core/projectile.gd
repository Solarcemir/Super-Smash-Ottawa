class_name Projectile
extends Node3D
## Shared projectile for abilities (both parts). Spawned by an AbilityEffect on every peer with the same
## start and velocity, so everyone sees it fly; only the host applies damage. Stops on buildings/terrain,
## optional gravity (grenades) and homing (missiles); bounces off fighters with the "reflect" status
## (and becomes theirs, x2 damage). Visuals: add children (meshes, Fx.trail) and set on_impact.
##
##   var p := Projectile.spawn(get_parent(), muzzle, dir * 30.0, caster, ability, 0.4)
##   Fx.trail(p, Color.ORANGE)
##   p.on_impact = func(pos: Vector3, _hit: Fighter) -> void: Fx.explosion(p.get_parent(), pos, Color.ORANGE)

var velocity := Vector3.ZERO
var gravity := 0.0
var lifetime := 3.0
var radius := 0.4
var owner_fighter: Fighter
var ability: AbilityDef
var extra: Dictionary = {}        ## HitInfo.extra for the victim
var damage_mult := 1.0
var pull := false
var pierce := false               ## keep flying through fighters
var homing_target: Fighter
var homing_turn := 3.5            ## rad/s
var spin := Vector3.ZERO          ## visual spin (rad/s) applied to the node
var on_impact: Callable           ## func(pos: Vector3, hit: Fighter) on every peer (hit may be null)

var _age := 0.0
var _done := false
var _hit: Dictionary = {}

const WORLD_MASK := 1 | 2


static func spawn(parent: Node, from: Vector3, vel: Vector3, caster: Fighter, p_ability: AbilityDef,
		p_radius := 0.4) -> Projectile:
	var p := Projectile.new()
	p.velocity = vel
	p.owner_fighter = caster
	p.ability = p_ability
	p.radius = p_radius * Hitbox.AREA_SCALE
	parent.add_child(p)
	p.global_position = from
	return p


func _physics_process(dt: float) -> void:
	if _done:
		return
	_age += dt
	if _age > lifetime:
		_impact(global_position, null)
		return
	if homing_target and is_instance_valid(homing_target) and not homing_target.ko:
		var want := (homing_target.global_position + Vector3.UP - global_position).normalized() * velocity.length()
		var ang := velocity.angle_to(want)
		if ang > 0.001:
			velocity = velocity.slerp(want, clampf(homing_turn * dt / ang, 0.0, 1.0))
	velocity.y -= gravity * dt
	var from := global_position
	var to := from + velocity * dt
	var q := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		_impact(hit.position, null)
		return
	for n in get_tree().get_nodes_in_group("fighter"):
		var f := n as Fighter
		if f == null or f == owner_fighter or f.ko or _hit.has(f):
			continue
		var c := f.global_position + Vector3.UP
		if Geometry3D.get_closest_point_to_segment(c, from, to).distance_to(c) > radius + 0.5:
			continue
		if f.has_status("reflect"):
			# Counter-tariffs: bounce back at whoever sent it, now owned by the reflector, double damage.
			velocity = -velocity * 1.15
			owner_fighter = f
			damage_mult *= 2.0
			homing_target = null
			_hit.clear()
			Fx.ring(get_parent(), global_position, f.def.aura_color, 2.0, 0.25, 0.2, Basis(Vector3.RIGHT, PI * 0.5))
			Fx.sound(get_parent(), &"reflect", global_position)
			return
		_hit[f] = true
		if multiplayer.is_server():
			f.apply_hit(Hitbox.build_info(owner_fighter, ability, f, from, velocity.normalized() + Vector3.UP * 0.3,
				extra, damage_mult, pull))
		if not pierce:
			_impact(to, f)
			return
	global_position = to
	if velocity.length() > 0.1:
		var up := Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.FORWARD
		look_at(to + velocity, up)
	if spin != Vector3.ZERO:
		rotate_object_local(Vector3.FORWARD, spin.z * dt)


func _impact(pos: Vector3, f: Fighter) -> void:
	if _done:
		return
	_done = true
	global_position = pos
	if on_impact.is_valid():
		on_impact.call(pos, f)
	queue_free()
