class_name VfxEffect
extends Node3D
## Base class for every game/vfx effect. Effects are LOCAL visuals: AbilityEffect spawns them on
## every peer, nothing here is networked. Spawned effects are `top_level` (world space, they don't
## follow a moving parent) and free themselves after `lifetime` unless `looping`.

var color: Color = Color.WHITE
var fx_scale: float = 1.0
var lifetime: float = 1.0
var looping: bool = false
var _t: float = 0.0


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	_t += delta
	_tick(_t, delta)
	if not looping and _t >= lifetime:
		queue_free()


## Override: create children (particles, sprites, lights).
func _build() -> void:
	pass


## Override: animate (t = seconds since spawn).
func _tick(_time: float, _delta: float) -> void:
	pass


## Common spawn plumbing: world position, colour, scale, add to the tree.
static func _place(fx: VfxEffect, parent: Node, pos: Vector3, p_color: Color, p_scale: float) -> void:
	fx.color = p_color
	fx.fx_scale = maxf(p_scale, 0.05)
	fx.top_level = true
	fx.position = pos
	parent.add_child(fx)


## Fades an instance-uniform float on a GeometryInstance3D (helper for subclasses).
static func _set_tint(gi: GeometryInstance3D, c: Color, alpha: float) -> void:
	gi.set_instance_shader_parameter("tint", Color(c.r, c.g, c.b, clampf(alpha, 0.0, 1.0)))
