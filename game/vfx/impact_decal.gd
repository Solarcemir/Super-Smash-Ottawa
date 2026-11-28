class_name ImpactDecal
extends VfxEffect
## Projected ground/wall mark: SCORCH (burnt crater with glowing embers that cool down, tinted by
## `color`) or SNOW (white snow splat). Textures are generated procedurally once (no files).
## Lives ~10 s then fades; at most MAX_LIVE decals exist at once (oldest fades out first).

enum Kind { SCORCH, SNOW }

const SCENE_PATH := "res://vfx/impact_decal.tscn"
const MAX_LIVE := 40
const TEX_SIZE := 128

static var _scene: PackedScene
static var _scorch_albedo: ImageTexture
static var _scorch_emission: ImageTexture
static var _snow_albedo: ImageTexture
static var _snow_emission: ImageTexture
static var _live: Array[ImpactDecal] = []

var kind: Kind = Kind.SCORCH
var normal: Vector3 = Vector3.UP
var hold_time: float = 8.0
var fade_time: float = 2.0

var _decal: Decal
var _fade_from: float = -1.0


static func spawn(parent: Node, pos: Vector3, p_normal: Vector3 = Vector3.UP, p_kind: Kind = Kind.SCORCH,
		p_color: Color = Color(1.0, 0.5, 0.15), p_scale: float = 1.0) -> ImpactDecal:
	if _scene == null:
		_scene = load(SCENE_PATH) as PackedScene
	var fx := _scene.instantiate() as ImpactDecal
	fx.kind = p_kind
	fx.normal = p_normal.normalized() if p_normal.length_squared() > 0.01 else Vector3.UP
	VfxEffect._place(fx, parent, pos, p_color, p_scale)
	return fx


func _build() -> void:
	_textures()
	var s: float = fx_scale
	var y: Vector3 = normal
	var x: Vector3 = y.cross(Vector3.FORWARD if absf(y.z) < 0.95 else Vector3.RIGHT).normalized()
	basis = Basis(x, y, x.cross(y)).rotated(y, randf() * TAU)
	_decal = Decal.new()
	var sz: float = (2.4 if kind == Kind.SCORCH else 1.8) * s
	_decal.size = Vector3(sz, 1.0 * maxf(s, 0.5), sz)
	_decal.normal_fade = 0.35
	_decal.upper_fade = 0.2
	_decal.lower_fade = 0.4
	_decal.distance_fade_enabled = true
	_decal.distance_fade_begin = 60.0
	_decal.distance_fade_length = 20.0
	if kind == Kind.SCORCH:
		_decal.texture_albedo = _scorch_albedo
		_decal.texture_emission = _scorch_emission
		_decal.emission_energy = 6.0
		_decal.modulate = color
	else:
		_decal.texture_albedo = _snow_albedo
		_decal.texture_emission = _snow_emission
		_decal.emission_energy = 0.35
		_decal.modulate = Color(0.95, 0.97, 1.0)
	add_child(_decal)
	lifetime = hold_time + fade_time
	_live.append(self)
	if _live.size() > MAX_LIVE:
		var old: ImpactDecal = _live[0]
		_live.remove_at(0)
		if is_instance_valid(old):
			old.queue_free()


func _exit_tree() -> void:
	_live.erase(self)


func _tick(t: float, _delta: float) -> void:
	lifetime = hold_time + fade_time
	if kind == Kind.SNOW:
		_decal.emission_energy = 0.35 * (1.0 - clampf((t - hold_time) / fade_time, 0.0, 1.0))
	if kind == Kind.SCORCH:
		# embers flash hot, then cool down over ~2.5 s to a faint glow
		var e: float = 6.0 * pow(maxf(0.0, 1.0 - t / 2.5), 2.0) + 0.15
		_decal.emission_energy = e * (1.0 - clampf((t - hold_time) / fade_time, 0.0, 1.0))
	_decal.albedo_mix = 1.0 - clampf((t - hold_time) / fade_time, 0.0, 1.0)


static func _textures() -> void:
	if _scorch_albedo != null:
		return
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.045
	noise.fractal_octaves = 3
	noise.seed = 7
	var n2 := FastNoiseLite.new()
	n2.noise_type = FastNoiseLite.TYPE_CELLULAR
	n2.frequency = 0.08
	n2.seed = 11
	var sa := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var se := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var sn := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var sne := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGBA8)
	var half: float = float(TEX_SIZE) * 0.5
	for yy: int in TEX_SIZE:
		for xx: int in TEX_SIZE:
			var p := Vector2((float(xx) - half) / half, (float(yy) - half) / half)
			var r: float = p.length()
			var ang: float = atan2(p.y, p.x)
			var n: float = noise.get_noise_2d(float(xx), float(yy)) * 0.5 + 0.5
			var rays: float = noise.get_noise_2d(cos(ang) * 40.0, sin(ang) * 40.0) * 0.5 + 0.5
			# scorch: irregular burnt disc with radial blast streaks
			var d: float = r + (n - 0.5) * 0.45 - (rays - 0.5) * 0.35
			var a: float = clampf(1.0 - smoothstep(0.45, 0.9, d), 0.0, 1.0)
			var shade: float = lerpf(0.02, 0.14, smoothstep(0.1, 0.8, d))
			sa.set_pixel(xx, yy, Color(shade, shade * 0.92, shade * 0.85, a * 0.95))
			# embers: cracked glowing ring inside the burn
			var cell: float = n2.get_noise_2d(float(xx), float(yy)) * 0.5 + 0.5
			var ring: float = smoothstep(0.15, 0.4, d) * (1.0 - smoothstep(0.55, 0.78, d))
			var core: float = 1.0 - smoothstep(0.0, 0.3, d)
			var e: float = clampf(ring * smoothstep(0.55, 0.85, cell) * 1.4 + core * 0.8, 0.0, 1.0)
			se.set_pixel(xx, yy, Color(e, e * 0.8, e * 0.6, 1.0))
			# snow splat: central blob + spiky radial splashes + droplets
			var spikes: float = pow(rays, 3.0) * 0.6
			var ds: float = r - (n - 0.5) * 0.25
			var blob: float = 1.0 - smoothstep(0.38 + spikes, 0.44 + spikes, ds)
			var drop: float = 1.0 - smoothstep(0.08, 0.12, cell * 0.25 + absf(r - 0.78) * 0.6)
			var sa_a: float = clampf(blob + drop * (1.0 - smoothstep(0.7, 0.95, r)), 0.0, 1.0)
			var lum: float = lerpf(0.86, 1.0, n)
			sn.set_pixel(xx, yy, Color(lum, lum, minf(lum + 0.04, 1.0), sa_a))
			sne.set_pixel(xx, yy, Color(lum * sa_a, lum * sa_a, minf(lum + 0.04, 1.0) * sa_a, 1.0))
	sa.generate_mipmaps()
	se.generate_mipmaps()
	sn.generate_mipmaps()
	sne.generate_mipmaps()
	_scorch_albedo = ImageTexture.create_from_image(sa)
	_scorch_emission = ImageTexture.create_from_image(se)
	_snow_albedo = ImageTexture.create_from_image(sn)
	_snow_emission = ImageTexture.create_from_image(sne)
