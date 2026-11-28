shader_type spatial;
// Procedural blade grass: gold/straw/green-base gradient, root AO, bent-up normals,
// backlight transmission toward the sun, vertex wind sway. UV.y = 0 (root) .. 1 (tip).
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform float wind = 0.12;
uniform float backlight_amt = 1.1;
uniform vec3 gold : source_color = vec3(0.95, 0.66, 0.2);
uniform vec3 straw : source_color = vec3(0.9, 0.78, 0.45);
uniform vec3 green : source_color = vec3(0.3, 0.36, 0.1);

varying float hv;
varying float rnd;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	hv = UV.y;
	rnd = hash(floor(origin.xz * 3.0));
	float s = sin(TIME * 1.6 + origin.x * 0.5 + origin.z * 0.35) + 0.4 * sin(TIME * 3.3 + origin.z * 1.1 + rnd * 6.0);
	VERTEX.x += s * wind * hv * hv;
	VERTEX.z += s * 0.5 * wind * hv * hv;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.8));
}

void fragment() {
	float r = rnd;
	vec3 tip = mix(gold, straw, smoothstep(0.35, 0.9, r));
	vec3 col = mix(green, tip, smoothstep(0.0, 0.45, hv));
	col = mix(col, green * 1.3, step(0.93, r) * (1.0 - hv));  // a few greener tufts
	col *= mix(0.35, 1.0, smoothstep(0.0, 0.5, hv));           // root AO
	ALBEDO = col;
	ROUGHNESS = 0.75;
	SPECULAR = 0.15;
	BACKLIGHT = col * backlight_amt;
}
