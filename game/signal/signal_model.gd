extends RefCounted
## Link quality between the rig and the antenna: distance, obstruction (raycasts) and multipath fades.
## Call update_physics() from _physics_process (ray queries) and step() every frame.

var good_range := 250.0   # full quality up to here (line of sight)
var gone_range := 650.0   # no signal at/after here
## Quality lost when every ray is blocked. Close to the pilot, reflections off nearby walls keep the
## analog link alive (small dent); far away and behind buildings it collapses.
var near_obstruction_loss := 0.15
var far_obstruction_loss := 0.8
var near_range := 30.0
var ray_interval := 0.1
var _dist := 0.0

var _rays_blocked := 0.0   # fraction 0..1, smoothed in step()
var _blocked_target := 0.0
var _dist_q := 1.0
var _clock := 0.0
var _ray_clock := 0.0
var _fade := 0.0
var _fade_age := 99.0
var _fade_len := 0.5
var _fade_depth := 0.0
var _next_fade := 2.0
var _rng := RandomNumberGenerator.new()
var _offsets: Array[Vector3] = [Vector3.ZERO, Vector3(2, 0, 0), Vector3(-2, 0, 0), Vector3(0, 2, 0), Vector3(0, -1.5, 0)]


func _init() -> void:
	_rng.randomize()


func update_physics(rig: Node3D, antenna: Node3D, delta: float) -> void:
	if rig == null or antenna == null or not is_instance_valid(rig) or not is_instance_valid(antenna):
		_dist_q = 1.0
		_blocked_target = 0.0
		return
	var from := antenna.global_position
	var to := rig.global_position
	var d := from.distance_to(to)
	_dist = d
	_dist_q = 1.0 - smoothstep(good_range, gone_range, d)
	_ray_clock += delta
	if _ray_clock < ray_interval:
		return
	_ray_clock = 0.0
	var space := rig.get_world_3d().direct_space_state
	var excl: Array[RID] = []
	var bodies: Array = [rig]
	bodies.append_array(rig.find_children("*", "CollisionObject3D", true, false))
	for n in bodies:
		if n is CollisionObject3D:
			excl.append(n.get_rid())
	var dir := (to - from).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var blocked := 0
	for o in _offsets:
		var end := to + side * o.x + Vector3.UP * o.y - dir * 1.0  # stop short of the rig itself
		var q := PhysicsRayQueryParameters3D.create(from, end)
		q.exclude = excl
		if not space.intersect_ray(q).is_empty():
			blocked += 1
	_blocked_target = float(blocked) / _offsets.size()


## Returns the smoothed link quality 0..1.
func step(delta: float) -> float:
	_clock += delta
	_rays_blocked = lerpf(_rays_blocked, _blocked_target, clampf(delta * 5.0, 0.0, 1.0))
	var loss := lerpf(near_obstruction_loss, far_obstruction_loss, smoothstep(near_range, good_range * 0.6, _dist))
	var base := _dist_q * (1.0 - loss * _rays_blocked)
	# Multipath fades only appear once the link is already degraded; clean at full strength.
	var weak := clampf(1.0 - base, 0.0, 1.0)
	_fade_age += delta
	if _clock >= _next_fade:
		_next_fade = _clock + _rng.randf_range(1.2, 5.0)
		_fade_age = 0.0
		_fade_len = _rng.randf_range(0.15, 0.7)
		_fade_depth = _rng.randf_range(0.25, 0.75)
	if _fade_age < _fade_len:
		_fade = _fade_depth * sin(PI * _fade_age / _fade_len)
	else:
		_fade = 0.0
	var wobble := 0.05 * sin(_clock * 3.1) * sin(_clock * 1.3 + 1.0)
	return clampf(base * (1.0 - _fade * weak * 1.5) + wobble * weak, 0.0, 1.0)
