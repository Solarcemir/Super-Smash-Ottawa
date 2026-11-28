class_name FeedProfile
extends Resource
## Every tunable of the analog feed: viewport settings, camera, and all shader uniforms.
## Shader uniform names equal the property names listed in UNIFORMS.

@export_group("Feed")
## OSD layout: "fpv" (Betaflight-style), "bodycam", "dashcam" or "none".
@export var osd_style := "fpv"
## false = the camera records locally (bodycam, dashcam): no radio link, the signal stays perfect.
@export var uses_signal := true

@export_group("Viewport")
## Low-res canvas: the OSD is always drawn at this size; without the upscaler the 3D renders at it too.
@export var internal_size := Vector2i(960, 540)
## FSR2 upscaler: the SubViewport is output-sized (the window) and the 3D renders at render_scale of it,
## then FSR2 rebuilds full-res detail from previous frames. Same GPU cost as low res, much sharper.
@export var use_upscaler := true
@export_range(0.33, 1.0) var render_scale := 0.5
@export_range(0.0, 2.0) var fsr_sharpness := 0.1  # 0 = sharpest
@export var mesh_lod_threshold := 2.0  # pixels; coarser LODs are invisible under the analog filter
@export var use_taa := true  # only without the upscaler (FSR2 does its own temporal AA)
@export var use_debanding := true

@export_group("Camera")
@export var fov := 105.0  # FPV cams are wide; <= 0 leaves the camera untouched
@export var override_exposure := false  # true: assign slow auto-exposure CameraAttributes to the camera
@export var auto_exposure_speed := 0.6
@export var auto_exposure_scale := 0.4

@export_group("Lens")
@export var distortion := 0.08
@export var zoom := 1.09
@export var vignette := 0.4
@export var ca := 0.004

# Defaults = "clear" analog: the feed's character (lens, halation, chroma bleed, signal breakup)
# on a sharp picture. profiles/vtx_lofi.tres keeps the soft, grainy first version.
@export_group("Optics")
@export var flare := 0.6  # lens flare ghosts + starburst when the sun is in frame and not occluded
@export var glare := 0.4  # veiling glare: contrast loss and warm lift when shooting into the sun
@export var grade := 0.6  # small-sensor camera colour science (0 = neutral render)
@export var vibrance := 0.3  # lifts muted colours; balances realism with a less gloomy feel

@export_group("Sensor")
@export var exposure := 1.0
@export var highlight_gain := 1.15
@export var black_crush := 0.03
@export var halation := 0.5
@export var halation_threshold := 0.72
@export var halation_radius := 9.0  # source pixels
@export var halation_tint := Color(1.0, 0.72, 0.42)
@export var grain := 0.014
@export var grain_dark_boost := 4.0
@export var sharpen := 0.3

@export_group("Composite")
@export var luma_blur := 0.25
@export var chroma_blur := 4.0  # source pixels, half width
@export var chroma_delay := 1.5  # source pixels
@export var dot_crawl := 0.01
@export var interlace := 0.025
@export var lines := 480.0
@export var saturation := 1.05

@export_group("Transmission")
@export var jitter := 1.0
@export var snow := 1.0
@export var tear := 1.0
@export var dropout := 1.0
@export var killer := 0.35

@export_group("Frame hold")
@export var hold_below := 0.3
@export var hold_chance := 0.04  # per frame at signal 0

const UNIFORMS: Array[String] = [
	"distortion", "zoom", "vignette", "ca", "flare", "glare", "grade", "vibrance",
	"exposure", "highlight_gain", "black_crush", "halation", "halation_threshold", "halation_radius",
	"halation_tint", "grain", "grain_dark_boost", "sharpen",
	"luma_blur", "chroma_blur", "chroma_delay", "dot_crawl", "interlace", "lines", "saturation",
	"jitter", "snow", "tear", "dropout", "killer",
]


func apply_to_material(mat: ShaderMaterial) -> void:
	for u in UNIFORMS:
		mat.set_shader_parameter(u, get(u))


func apply_to_viewport(vp: SubViewport, output_size: Vector2i) -> void:
	if use_upscaler:
		vp.size = output_size
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		vp.scaling_3d_scale = render_scale
		vp.fsr_sharpness = fsr_sharpness
		vp.use_taa = false
	else:
		vp.size = internal_size
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
		vp.use_taa = use_taa
	vp.use_debanding = use_debanding
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.mesh_lod_threshold = mesh_lod_threshold


func apply_to_camera(cam: Camera3D) -> void:
	if fov > 0.0:
		cam.fov = fov
	if override_exposure:
		var attrs := CameraAttributesPractical.new()
		attrs.auto_exposure_enabled = true
		attrs.auto_exposure_speed = auto_exposure_speed
		attrs.auto_exposure_scale = auto_exposure_scale
		cam.attributes = attrs
