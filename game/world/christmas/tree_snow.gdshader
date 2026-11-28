shader_type spatial;
// Overlay pass (next_pass of the tree materials): white snow on the up-facing parts of conifers, same alpha cut-out as the base.
render_mode blend_mix, depth_draw_never, cull_disabled;
global uniform float night;
#include "res://world/city/snow.gdshaderinc"

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float cutoff = 0.5;
uniform bool use_tex = false;

varying float ny;
varying vec3 wp;

void vertex() {
	ny = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * 0.02;
}

void fragment() {
	if (use_tex && texture(tex, UV).a < cutoff) { discard; }
	float c = smoothstep(0.1, 0.65, ny + (s_noise(wp.xz * 0.9 + wp.y * 0.5) - 0.5) * 0.7) * snow;
	ALBEDO = vec3(0.92, 0.95, 1.0);
	ROUGHNESS = 0.65;
	ALPHA = clamp(c * 0.92, 0.0, 1.0);
}
