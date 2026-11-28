shader_type sky;
// Rainy city night: dark blue dome, sodium/LED light-pollution glow at the horizon, cloud undersides lit warm by the city,
// faint cool moon behind the cloud deck. Static (no TIME) so the sky radiance is only captured once.

uniform vec3 top_col : source_color = vec3(0.006, 0.011, 0.03);
uniform vec3 mid_col : source_color = vec3(0.02, 0.03, 0.07);
uniform vec3 glow_col : source_color = vec3(1.0, 0.42, 0.16);
uniform float glow = 0.5;
uniform vec3 moon_dir = vec3(-0.5, 0.55, -0.65);
uniform vec3 moon_col : source_color = vec3(0.45, 0.6, 1.0);
uniform float cloud_cover = 0.55;

float hs(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hs(i), hs(i + vec2(1, 0)), f.x), mix(hs(i + vec2(0, 1)), hs(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 5; i++) {
		s += a * vn(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(mid_col, top_col, pow(up, 0.5));
	// urban light pollution hugging the horizon (stronger toward the dense centre = no azimuth term, any city)
	float hz = exp(-up * 7.0);
	col += glow_col * glow * (0.15 * hz + 0.85 * pow(hz, 3.0)) * 0.35;
	// moon (small, cool) and its halo
	float md = max(dot(d, normalize(moon_dir)), 0.0);
	vec3 moon = moon_col * (pow(md, 4000.0) * 1.2 + pow(md, 200.0) * 0.01);
	float cl = 0.0;
	vec3 ccol = vec3(0.0);
	if (d.y > 0.0) {
		vec2 p = d.xz / (d.y + 0.2) * 1.3;
		float n = fbm(p + 3.0);
		cl = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.28, n);
		// underside light: cloud brightens toward the horizon (city glow) and where it is thin
		float thin = smoothstep(0.0, 0.5, n - (1.0 - cloud_cover));
		float n2 = fbm(p * 1.0 + 3.0 + normalize(vec2(d.x, d.z) + 1e-4) * 0.12);
		float edge = clamp((n - n2) * 5.0 + 0.5, 0.0, 1.0);
		float lowness = exp(-up * 2.2);
		vec3 dark = vec3(0.012, 0.016, 0.03);
		vec3 warm = glow_col * glow * (0.25 + 1.1 * lowness) * (0.5 + 0.5 * edge) * (1.0 - 0.45 * thin);
		ccol = dark + warm * 0.6 + moon_col * 0.015 * md;
		moon *= 1.0 - cl * 0.85;
	}
	col = mix(col, ccol, cl * smoothstep(0.0, 0.05, d.y)) + moon;
	if (d.y < 0.0) {
		col = mix(col, vec3(0.02, 0.016, 0.016), smoothstep(0.0, -0.1, d.y));
	}
	COLOR = col;
}
