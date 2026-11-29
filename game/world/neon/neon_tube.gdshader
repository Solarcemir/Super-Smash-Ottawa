shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Neon tube: vertex colour, HDR so bloom turns it into light; slow hum + rare flicker per tube position.
global uniform float night;
global uniform float neon;

varying float seed;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = fract(sin(dot(floor(wp.xz / 6.0), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float hum = 0.92 + 0.08 * sin(TIME * (3.0 + seed * 4.0) + seed * 50.0);
	float flick = step(0.985, fract(sin(floor(TIME * 12.0) + seed * 91.0) * 43758.5453)) * step(0.8, seed);
	float k = neon * mix(0.15, 1.0, night) * hum * (1.0 - 0.85 * flick);
	ALBEDO = COLOR.rgb * (0.6 + 5.0 * k) * k;   // unshaded: ALBEDO is the output; >1 blooms
}
