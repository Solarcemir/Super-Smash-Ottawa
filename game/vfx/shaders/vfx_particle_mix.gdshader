// Alpha-blended, cel-lit puff for smoke, dust and snow (two-tone: lit top, shadowed underside).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

// 0 noisy puff (smoke / snow cloud), 1 hard round chunk (snow clumps)
uniform int shape = 0;
uniform float brightness = 1.0;
uniform vec3 shadow_color : source_color = vec3(0.35, 0.37, 0.45);
uniform float erode = 0.6;
uniform float edge_softness = 0.08;
instance uniform vec4 tint : source_color = vec4(1.0);

varying float v_age;
varying float v_seed;

void vertex() {
	v_age = INSTANCE_CUSTOM.y;
	v_seed = vfx_hash(vec2(float(INSTANCE_ID) * 0.2113 + 0.3, 1.9));
	MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, INSTANCE_CUSTOM.x);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = clamp(v_age, 0.0, 1.0);
	float m;
	float lit;
	if (shape == 0) {
		float n = vfx_fbm(p * 1.6 + vec2(v_seed * 23.0, v_seed * 11.0 + TIME * 0.25));
		float d = r + (n - 0.5) * 0.7;
		float thr = 0.8 - a * 0.55 * erode;
		m = 1.0 - smoothstep(thr - edge_softness, thr, d);
		// cel light from above-left: hard band, wobbled by the noise
		float l = -p.y * 0.8 - p.x * 0.25 + (n - 0.5) * 0.9 + 0.2;
		lit = smoothstep(-0.04, 0.04, l);
	} else {
		float aa = max(fwidth(r) * 1.2, 0.002);
		m = 1.0 - smoothstep(0.75 - aa, 0.75 + aa, r);
		lit = smoothstep(-0.05, 0.05, -p.y * 0.7 - p.x * 0.3 + 0.25);
	}
	vec3 base = COLOR.rgb * tint.rgb;
	ALBEDO = base * mix(shadow_color, vec3(1.0), lit) * brightness;
	ALPHA = clamp(m * COLOR.a * tint.a, 0.0, 1.0);
}
