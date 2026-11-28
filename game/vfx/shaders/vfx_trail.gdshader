// Camera-facing ribbon trail (vertices built by projectile_trail.gd).
// UV.x = 0 at the head .. 1 at the tail, UV.y = 0..1 across the ribbon.
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

uniform float energy = 5.0;
uniform float flow_speed = 3.0;
instance uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	float x = UV.x;
	float y = abs(UV.y * 2.0 - 1.0);
	float n = vfx_fbm(vec2(x * 6.0 - TIME * flow_speed, UV.y * 2.0));
	// tapering hard-edged body, broken up toward the tail
	float w = (1.0 - x * x) * (0.7 + 0.35 * n);
	float aa = max(fwidth(y) * 1.2, 0.003);
	float m = 1.0 - smoothstep(w - aa, w + aa, y);
	m *= (1.0 - smoothstep(0.7, 1.0, x + (n - 0.5) * 0.4));
	float core = 1.0 - smoothstep(w * 0.3 - aa, w * 0.3 + aa, y);
	vec3 col = mix(tint.rgb, vec3(1.0), core * (1.0 - x) * 0.8);
	ALBEDO = col * energy;
	ALPHA = clamp(m * COLOR.a * tint.a, 0.0, 1.0);
}
