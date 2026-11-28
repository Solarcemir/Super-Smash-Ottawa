shader_type canvas_item;
// Menu backdrop: winter night over an Ottawa-ish skyline (Peace Tower silhouette),
// out-of-focus Christmas lights and three parallax snow layers. Cheap: no textures, ~0.1 ms.

uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 sky_top : source_color = vec4(0.02, 0.03, 0.10, 1.0);
uniform vec4 sky_mid : source_color = vec4(0.07, 0.07, 0.24, 1.0);
uniform vec4 sky_low : source_color = vec4(0.30, 0.08, 0.20, 1.0);
uniform float snow = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float snow_layer(vec2 uv, float scale, float speed, float t, float size) {
	uv *= scale;
	uv.y -= t * speed;
	vec2 cell = floor(uv);
	float h = hash(cell);
	if (h > 0.45) { return 0.0; }
	vec2 f = fract(uv);
	vec2 c = vec2(hash(cell + 1.3), hash(cell + 7.1)) * 0.7 + 0.15;
	c.x += sin(t * (0.6 + h) + h * 40.0) * 0.12;   // flakes sway
	float d = length(f - c);
	return smoothstep(size, size * 0.2, d);
}

// Height of the skyline at x (0..aspect). Blocky towers + Peace Tower + Chateau-style roofs.
float skyline(float x) {
	float col = floor(x * 22.0);
	float h = 0.06 + hash(vec2(col, 3.0)) * 0.12;
	h *= step(0.25, hash(vec2(col, 9.0))) * 0.6 + 0.4;
	// Peace Tower: shaft + spire
	float px = x - 0.62;
	h = max(h, 0.28 * step(abs(px), 0.018));
	h = max(h, (0.36 - abs(px) * 5.0) * step(abs(px), 0.018));
	// Parliament Centre Block roof line
	h = max(h, 0.17 * step(abs(px), 0.09));
	// pointy copper roofs (Chateau Laurier-ish) on the right
	float qx = x - 1.05;
	h = max(h, (0.22 - abs(qx) * 1.8) * step(abs(qx), 0.06));
	return h;
}

void fragment() {
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 uv = vec2(UV.x * aspect, UV.y);
	float t = TIME;
	float y = 1.0 - UV.y;

	vec3 col = mix(sky_low.rgb, sky_mid.rgb, smoothstep(0.0, 0.45, y));
	col = mix(col, sky_top.rgb, smoothstep(0.45, 1.0, y));
	// faint aurora band
	col += vec3(0.05, 0.35, 0.25) * 0.25 * smoothstep(0.3, 0.0, abs(y - 0.72 - sin(uv.x * 2.0 + t * 0.1) * 0.05))
		* (0.6 + 0.4 * sin(uv.x * 7.0 + t * 0.3));

	// skyline with lit windows
	float sx = uv.x * 0.6 + 0.1;
	float sh = skyline(sx);
	if (y < sh) {
		vec3 bld = vec3(0.015, 0.02, 0.05);
		vec2 w = vec2(sx * 220.0, y * 160.0);
		float lit = step(0.72, hash(floor(w))) * step(0.3, fract(w.x)) * step(0.3, fract(w.y));
		bld += vec3(1.0, 0.7, 0.35) * lit * 0.35;
		// snow on the roof line
		bld = mix(bld, vec3(0.75, 0.8, 0.95), smoothstep(0.006, 0.0, sh - y) * 0.8);
		col = bld;
	}

	// bokeh Christmas lights
	for (int i = 0; i < 18; i++) {
		float fi = float(i);
		vec2 p = vec2(hash(vec2(fi, 1.0)) * aspect, hash(vec2(fi, 2.0)) * 0.55 + 0.4);
		p.y += sin(t * 0.2 + fi) * 0.01;
		float r = 0.02 + hash(vec2(fi, 3.0)) * 0.05;
		float k = hash(vec2(fi, 4.0));
		vec3 lc = k < 0.33 ? vec3(1.0, 0.15, 0.2) : (k < 0.66 ? vec3(0.2, 1.0, 0.45) : vec3(1.0, 0.75, 0.25));
		float tw = 0.6 + 0.4 * sin(t * (1.0 + k * 2.0) + fi * 3.0);
		float d = length(uv - p);
		col += lc * smoothstep(r, r * 0.7, d) * 0.22 * tw;
	}

	// snow, near layers bigger and faster
	float s = snow_layer(uv, 8.0, 0.35, t, 0.12) * 0.5
		+ snow_layer(uv + 3.1, 14.0, 0.55, t, 0.10) * 0.7
		+ snow_layer(uv + 7.7, 24.0, 0.8, t, 0.09);
	col += vec3(0.9, 0.93, 1.0) * s * snow;

	// vignette
	vec2 q = UV - 0.5;
	col *= 1.0 - dot(q, q) * 0.9;
	COLOR = vec4(col * tint.rgb, 1.0);
}
