// Power-up aura shell on a CapsuleMesh around a character (local y in [-1, 1]).
// Rim-lit flame tongues licking upward, two hard bands (tint + white-hot), additive.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

uniform float energy = 3.5;
uniform float rim_power = 1.6;
uniform float flame_height = 0.45;
uniform float speed = 2.6;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float intensity = 1.0;

varying vec3 v_obj;

void vertex() {
	float y01 = clamp(VERTEX.y * 0.5 + 0.5, 0.0, 1.0);
	float n = vfx_noise(VERTEX.xz * 3.0 + vec2(VERTEX.y * 2.0 - TIME * speed, TIME * 0.7));
	VERTEX += NORMAL * (0.03 + 0.12 * n) * y01;
	VERTEX.y += y01 * y01 * n * flame_height;
	v_obj = VERTEX;
}

void fragment() {
	float rim = 1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	rim = pow(rim, rim_power);
	vec2 q = vec2(v_obj.x * 2.6 + v_obj.z * 1.9, v_obj.y * 2.2 - TIME * speed * 1.4);
	float n = vfx_fbm(q);
	float y01 = clamp(v_obj.y * 0.5 + 0.5, 0.0, 1.0);
	float flame = rim * (0.35 + 1.25 * n) + y01 * 0.12 * n;
	float band1 = smoothstep(0.3, 0.34, flame);
	float band2 = smoothstep(0.6, 0.64, flame);
	float fade_bottom = smoothstep(0.0, 0.2, y01);
	float a = (band1 * 0.45 + band2 * 0.5 + rim * 0.12) * intensity * fade_bottom;
	ALBEDO = mix(tint.rgb, vec3(1.0), band2 * 0.55) * energy;
	ALPHA = clamp(a, 0.0, 1.0);
}
