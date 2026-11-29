shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Camera-facing glow sprite on every lamp head; grows with distance so far lamps stay visible as bright points.
global uniform float night;
global uniform float neon;
uniform vec3 col : source_color = vec3(1.0, 0.68, 0.34);
uniform float strength = 2.2;
varying float fade;
varying vec3 lc;

// v2 neon lamps: same rule as LookController.lamp_color(): half warm sodium, a quarter cyan, a quarter magenta.
vec3 neon_lamp(vec3 p, vec3 warm) {
	int n = int(floor(p.x * 0.37) + floor(p.z * 0.53));
	n = ((n % 4) + 4) % 4;
	vec3 c = n == 2 ? vec3(0.1, 0.85, 1.0) : (n == 3 ? vec3(1.0, 0.15, 0.75) : warm);
	return mix(warm, c, neon);
}

void vertex() {
	vec3 c = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	lc = neon_lamp(c, col);
	float dist = length(c - CAMERA_POSITION_WORLD);
	float sz = max(0.7, dist * 0.012);
	fade = clamp(0.7 / sz, 0.0, 1.0);
	vec4 vc = VIEW_MATRIX * vec4(c, 1.0);
	POSITION = PROJECTION_MATRIX * (vc + vec4(VERTEX.xy * sz, 0.0, 0.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float g = exp(-r * r * 10.0) * 0.35 + pow(clamp(1.0 - r, 0.0, 1.0), 12.0) * 2.0;
	ALBEDO = lc * g * strength * night * mix(1.0, 3.0, 1.0 - fade) * mix(0.6, 1.0, fade);
}
