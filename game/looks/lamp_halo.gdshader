shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Camera-facing glow sprite on every lamp head; grows with distance so far lamps stay visible as bright points.
global uniform float night;
uniform vec3 col : source_color = vec3(1.0, 0.68, 0.34);
uniform float strength = 5.0;
varying float fade;

void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float dist = length(c - CAMERA_POSITION_WORLD);
	float sz = max(1.6, dist * 0.018);
	fade = clamp(1.6 / sz, 0.0, 1.0);
	vec4 vc = VIEW_MATRIX * vec4(c, 1.0);
	POSITION = PROJECTION_MATRIX * (vc + vec4(VERTEX.xy * sz, 0.0, 0.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float g = exp(-r * r * 6.0) * 0.5 + pow(clamp(1.0 - r, 0.0, 1.0), 8.0) * 2.0;
	ALBEDO = col * g * strength * night * mix(1.0, 3.0, 1.0 - fade) * mix(0.6, 1.0, fade);
}
