// Additive, unshaded, two-tone "anime" sprite: hard-edged shape, white-hot core, tinted rim.
// Used by GPUParticles3D draw passes (age = INSTANCE_CUSTOM.y) and by plain quads (age = `progress`).
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

// 0 = mesh orientation, 1 = camera billboard, 2 = velocity axis (streaks; needs particle_flag_align_y)
uniform int billboard = 1;
// 0 glow, 1 star burst, 2 streak, 3 ring, 4 fire puff, 5 glint, 6 shard
uniform int shape = 0;
uniform float energy = 4.0;
uniform float core_white = 0.85;
uniform float star_points = 8.0;
uniform float erode = 0.0;          // fire: how much the puff dissolves over its life (0..1)
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float progress = -1.0;  // >= 0: age for non-particle meshes
instance uniform float spin = 0.0;

varying float v_age;
varying float v_seed;

void vertex() {
	v_age = progress >= 0.0 ? progress : INSTANCE_CUSTOM.y;
	v_seed = vfx_hash(vec2(float(INSTANCE_ID) * 0.1379 + 0.5, 3.7));
	if (billboard == 1) {
		MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, INSTANCE_CUSTOM.x + spin);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	} else if (billboard == 2) {
		MODELVIEW_MATRIX = VIEW_MATRIX * vfx_axis_billboard(MODEL_MATRIX, INV_VIEW_MATRIX);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r) * 1.2, 0.002);
	float a = clamp(v_age, 0.0, 1.0);
	float m = 0.0;
	float core = 0.0;
	if (shape == 0) {
		// soft glow with a hot centre (feeds the bloom)
		m = pow(max(1.0 - r, 0.0), 2.2);
		core = pow(max(1.0 - r * 2.2, 0.0), 1.5);
	} else if (shape == 1) {
		// star burst: alternating long/short hard-edged spikes, slightly jittered per seed
		float ang = atan(p.y, p.x) + v_seed * 6.2831;
		float sector = ang / 6.2831 * star_points;
		float idx = floor(sector + 0.5);
		float longsp = mod(idx, 2.0);
		float k = pow(abs(cos(ang * star_points * 0.5)), 6.0);
		float len = mix(0.55, 0.98, longsp) * (0.85 + 0.15 * vfx_hash(vec2(idx, v_seed)));
		float rad = mix(0.16, len, k);
		m = 1.0 - smoothstep(rad - aa, rad + aa, r);
		float ci = mix(0.12, rad * 0.4, 0.6);
		core = 1.0 - smoothstep(ci - aa, ci + aa, r);
	} else if (shape == 2) {
		// streak: spindle along local Y, heavier at the head (+Y), thins with age
		float t = (1.0 - p.y) * 0.5;
		float w = sqrt(max(1.0 - p.y * p.y, 0.0)) * mix(0.3, 1.0, t) * (1.0 - a * 0.5);
		float ax = abs(p.x);
		float aax = max(fwidth(p.x) * 1.2, 0.002);
		m = 1.0 - smoothstep(w - aax, w + aax, ax);
		core = 1.0 - smoothstep(w * 0.45 - aax, w * 0.45 + aax, ax);
	} else if (shape == 3) {
		// ring: thick at birth, thin and fading at the end
		float th = mix(0.12, 0.02, a);
		float d = abs(r - 0.85);
		m = 1.0 - smoothstep(th - aa, th + aa, d);
		core = 1.0 - smoothstep(th * 0.4 - aa, th * 0.4 + aa, d);
	} else if (shape == 4) {
		// fire puff: noisy blob that erodes from the outside in; hard two-tone bands
		float n = vfx_fbm(p * 1.7 + vec2(v_seed * 31.0, v_seed * 17.0 - TIME * 1.3));
		float d = r + (n - 0.5) * 0.85;
		float thr = 0.8 - a * a * 0.75 * erode;
		m = 1.0 - smoothstep(thr - 0.05, thr, d);
		float thc = thr - 0.3 - a * 0.3;
		core = 1.0 - smoothstep(thc - 0.05, thc, d);
	} else if (shape == 5) {
		// glint: thin four-point sparkle + tiny glow
		float lx = (1.0 - smoothstep(0.0, 0.09 * (1.0 - abs(p.y)) + 0.005, abs(p.x))) * (1.0 - abs(p.y));
		float ly = (1.0 - smoothstep(0.0, 0.09 * (1.0 - abs(p.x)) + 0.005, abs(p.y))) * (1.0 - abs(p.x));
		m = clamp(max(lx, ly) + pow(max(1.0 - r * 2.0, 0.0), 2.0), 0.0, 1.0);
		core = clamp(max(lx, ly) * 1.5 - 0.2, 0.0, 1.0);
	} else {
		// shard: hard diamond (debris / embers)
		float d = abs(p.x) * 1.3 + abs(p.y) * 0.75;
		float aad = max(fwidth(d) * 1.2, 0.002);
		m = 1.0 - smoothstep(0.7 - aad, 0.7 + aad, d);
		core = 1.0 - smoothstep(0.3 - aad, 0.3 + aad, d);
	}
	vec3 base = COLOR.rgb * tint.rgb;
	vec3 col = mix(base, vec3(1.0), clamp(core * core_white, 0.0, 1.0));
	ALBEDO = col * energy;
	ALPHA = clamp(m * COLOR.a * tint.a, 0.0, 1.0);
}
