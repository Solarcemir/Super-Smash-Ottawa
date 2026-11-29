class_name Quality
extends RefCounted
## Rendering quality presets applied at start (main.gd). "auto" picks "ultra" on RTX-class GPUs:
## the game uses only ~4 ms of a 16 ms frame on an RTX 4070 Laptop at "high", so ultra spends that
## headroom on what makes images read as real: more pixels, more GI rays, sharper shadows, denser
## volumetric fog, full-res SSAO/SSIL and better rough reflections.
## Override with --quality=low|high|ultra (e.g. "low" for weak judge laptops).

const PRESETS := {
	"low": {
		"render_scale": 0.5, "lod": 3.0, "aniso": Viewport.ANISOTROPY_4X,
		"shadow_size": 2048, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_MEDIUM, "ssao_half": true,
		"ssil": RenderingServer.ENV_SSIL_QUALITY_LOW, "ssil_half": true,
		"ssr": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_LOW,
		"sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_32,
		"sdfgi_converge": RenderingServer.ENV_SDFGI_CONVERGE_IN_15_FRAMES,
		"fog_size": 64, "fog_depth": 64,
	},
	"high": {
		"render_scale": 0.5, "lod": 2.0, "aniso": Viewport.ANISOTROPY_8X,
		"shadow_size": 4096, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_HIGH, "ssao_half": true,
		"ssil": RenderingServer.ENV_SSIL_QUALITY_MEDIUM, "ssil_half": true,
		"ssr": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_MEDIUM,
		"sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_64,
		"sdfgi_converge": RenderingServer.ENV_SDFGI_CONVERGE_IN_30_FRAMES,
		"fog_size": 64, "fog_depth": 64,
	},
	"ultra": {
		"render_scale": 0.77, "lod": 1.0, "aniso": Viewport.ANISOTROPY_16X,
		"shadow_size": 8192, "shadow_soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
		"ssao": RenderingServer.ENV_SSAO_QUALITY_ULTRA, "ssao_half": false,
		"ssil": RenderingServer.ENV_SSIL_QUALITY_HIGH, "ssil_half": false,
		"ssr": RenderingServer.ENV_SSR_ROUGHNESS_QUALITY_HIGH,
		"sdfgi_rays": RenderingServer.ENV_SDFGI_RAY_COUNT_96,
		"sdfgi_converge": RenderingServer.ENV_SDFGI_CONVERGE_IN_30_FRAMES,
		"fog_size": 128, "fog_depth": 128,
	},
}


## Last preset applied (read by optional systems such as world/neon to scale their density).
static var current := "high"


static func pick(requested: String) -> String:
	if PRESETS.has(requested):
		return requested
	var gpu := RenderingServer.get_video_adapter_name().to_upper()
	if "RTX" in gpu or "RX 7" in gpu or "RX 9" in gpu or "ARC B" in gpu:
		return "ultra"
	# Integrated GPUs (Intel UHD/Iris/Arc iGPU, AMD "Radeon Graphics"/Vega APUs, llvmpipe): stay playable.
	if "UHD" in gpu or "IRIS" in gpu or "INTEL(R) GRAPHICS" in gpu or "INTEL(R) ARC(TM) GRAPHICS" in gpu \
			or ("RADEON" in gpu and not "RX" in gpu) or "VEGA" in gpu or "LLVMPIPE" in gpu:
		return "low"
	return "high"


## Global renderer settings go through RenderingServer (they apply to every environment and
## light at runtime); per-viewport ones go to the feed, which owns the 3D SubViewport.
static func apply(preset: String, feed: Node) -> void:
	var p: Dictionary = PRESETS[preset]
	current = preset
	RenderingServer.directional_shadow_atlas_set_size(p.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p.shadow_soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(p.shadow_soft)
	RenderingServer.environment_set_ssao_quality(p.ssao, p.ssao_half, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssil_quality(p.ssil, p.ssil_half, 0.5, 4, 50.0, 300.0)
	RenderingServer.environment_set_sdfgi_ray_count(p.sdfgi_rays)
	RenderingServer.environment_set_sdfgi_frames_to_converge(p.sdfgi_converge)
	RenderingServer.environment_set_volumetric_fog_volume_size(p.fog_size, p.fog_depth)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	RenderingServer.environment_glow_set_use_bicubic_upscale(preset != "low")
	RenderingServer.screen_space_roughness_limiter_set_active(true, 0.25, 0.18)
	if feed and feed.has_method("set_quality"):
		# Ultra adapts its resolution (0.5 .. native) to keep 60+ fps in every level.
		feed.set_quality(p.render_scale, p.lod, p.aniso, preset == "ultra")
	print("[quality] %s on %s" % [preset, RenderingServer.get_video_adapter_name()])
