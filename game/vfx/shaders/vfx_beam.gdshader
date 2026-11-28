// Beam body on an open CylinderMesh (axis = local Y, scaled to the beam length by the script).
// Facing-ratio profile (bright centre line), scrolling noise along the length, white-hot core.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

uniform float energy = 6.0;
uniform float falloff = 1.5;        // higher = thinner visible profile
uniform float core_amount = 1.0;    // 0 = no white core band
uniform float flow_speed = 8.0;     // noise scroll, m/s
uniform float noise_amount = 0.7;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float intensity = 1.0;
instance uniform float beam_length = 10.0;

void fragment() {
	float f = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float ang = UV.x * 6.2831;
	float along = UV.y * beam_length;
	float n = vfx_fbm(vec2(cos(ang) * 1.5 + along * 0.9 - TIME * flow_speed, sin(ang) * 1.5 + along * 0.15));
	float body = pow(f, falloff) * mix(1.0, 0.45 + 1.1 * n, noise_amount);
	float core = smoothstep(0.8, 0.88, f + (n - 0.5) * 0.25) * core_amount;
	// soften the very ends so the cylinder caps never show a hard cut
	float ends = smoothstep(0.0, 0.02, UV.y) * (1.0 - smoothstep(0.98, 1.0, UV.y));
	vec3 col = mix(tint.rgb, vec3(1.0), core);
	ALBEDO = col * energy;
	ALPHA = clamp((body + core) * intensity * ends, 0.0, 1.0);
}
