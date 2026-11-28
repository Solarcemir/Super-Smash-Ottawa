// Shared weather helpers. Global uniforms are set by looks/look_controller.gd.
global uniform float wetness;
global uniform float rain;
global uniform float night;

float w_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float w_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(w_hash(i), w_hash(i + vec2(1.0, 0.0)), f.x), mix(w_hash(i + vec2(0.0, 1.0)), w_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Puddles collect in noise "low spots"; more of them the wetter it is.
float puddle_mask(vec2 p) {
	float n = w_noise(p * 0.22) * 0.6 + w_noise(p * 0.9) * 0.3 + w_noise(p * 3.1) * 0.1;
	float lo = 0.66 - 0.2 * wetness;
	return smoothstep(lo, lo + 0.06, n) * smoothstep(0.3, 0.8, wetness);
}

// Raindrop rings on standing water; returns a tangent-space normal offset.
vec2 ripples(vec2 p, float t, float amt) {
	vec2 acc = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		vec2 q = p * (3.0 + float(k) * 1.9) + float(k) * 17.3;
		vec2 id = floor(q);
		vec2 f = fract(q) - 0.5;
		float h = w_hash(id);
		float ph = fract(t * 0.9 + h);
		float r = length(f);
		float ring = exp(-pow((r - ph * 0.45) * 16.0, 2.0)) * (1.0 - ph);
		acc += normalize(f + vec2(1e-4)) * ring;
	}
	return acc * amt * 0.12;
}

// Darken / smooth a porous surface and turn low spots into near-mirror puddles.
// nrm is a tangent-space normal in 0..1 encoding (NORMAL_MAP convention).
void apply_wet(inout vec3 alb, inout float rough, inout float metal, inout float spec, inout vec3 nrm, vec2 wp, float porous, float t) {
	float wet = wetness * porous;
	alb *= 1.0 - 0.4 * wet;
	rough = mix(rough, rough * 0.3, wet);
	float pd = puddle_mask(wp) * porous;
	alb = mix(alb, alb * 0.55, pd);
	rough = mix(rough, 0.02, pd);
	metal = max(metal, pd * 0.4);
	spec = mix(spec, 1.0, pd);
	vec3 flat_n = vec3(0.5, 0.5, 1.0);
	flat_n.xy += ripples(wp, t, rain) * pd;
	nrm = mix(nrm, flat_n, pd);
}
