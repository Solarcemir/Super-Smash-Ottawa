shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Holographic billboard: procedural animated "ad" (no text, no logos): two-tone gradient, scrolling glyph bars,
// a pulsing emblem, scanlines, glitch slices and a glowing frame. INSTANCE_CUSTOM = (seed, colour a, colour b, -).
global uniform float night;
global uniform float neon;
uniform vec3 palette[6];

varying vec4 cd;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	cd = INSTANCE_CUSTOM;
}

void fragment() {
	float seed = cd.x;
	vec3 ca = palette[int(cd.y) % 6];
	vec3 cb = palette[int(cd.z) % 6];
	vec2 uv = UV;
	float t = TIME * (0.5 + seed);
	// glitch: horizontal slices jump sideways now and then
	float g = step(0.93, h(vec2(floor(t * 3.0), seed)));
	uv.x += g * (h(vec2(floor(uv.y * 18.0), floor(t * 9.0))) - 0.5) * 0.08;
	vec3 col = mix(ca, cb, uv.y + 0.15 * sin(t + uv.x * 3.0)) * 0.35;
	// scrolling glyph bars (abstract "text")
	vec2 gv = vec2(uv.x * 14.0 + t * 2.0 * (seed > 0.5 ? 1.0 : -1.0), uv.y * 7.0);
	vec2 cell = floor(gv);
	float bar = step(0.45, h(cell + seed)) * step(0.2, fract(gv.x)) * step(0.3, fract(gv.y)) * step(fract(gv.y), 0.75);
	float band = step(0.08, uv.y) * step(uv.y, 0.32);
	col += cb * bar * band * 1.4;
	// emblem: pulsing ring / diamond in the upper part
	vec2 q = (uv - vec2(0.5, 0.64)) * vec2(1.8, 1.0);
	float r = length(q);
	float shape = seed > 0.5 ? r : (abs(q.x) + abs(q.y)) * 0.8;
	float ring = smoothstep(0.03, 0.0, abs(shape - 0.2 - 0.02 * sin(TIME * 3.0 + seed * 9.0)));
	col += ca * ring * 2.2 + ca * smoothstep(0.18, 0.0, shape) * 0.7;
	// frame + scanlines + flicker
	vec2 e = min(uv, 1.0 - uv);
	col += mix(ca, cb, 0.5) * smoothstep(0.03, 0.0, min(e.x, e.y)) * 2.5;
	col *= 0.75 + 0.25 * sin(uv.y * 220.0 - TIME * 8.0);
	col *= 0.9 + 0.1 * h(vec2(floor(TIME * 20.0), seed));
	float k = neon * mix(0.05, 1.0, night);
	ALBEDO = col * k * 1.6;
	ALPHA = 1.0;
}
