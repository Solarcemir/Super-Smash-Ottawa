shader_type canvas_item;
// Analog FPV VTX feed. Stage order: transmission geometry -> lens -> sensor -> composite -> transmission noise.
// Fixed tap budget: 3 (centre, per-channel CA) + 2 luma + 5 chroma + 8 halation = 18 fetches.

uniform float signal_q = 1.0;
// lens
uniform float distortion = 0.08;
uniform float zoom = 1.09;
uniform float vignette = 0.55;
uniform float ca = 0.006;
// sensor
uniform float exposure = 1.0;
uniform float highlight_gain = 1.18;
uniform float black_crush = 0.05;
uniform float halation = 0.55;
uniform float halation_threshold = 0.70;
uniform float halation_radius = 5.0;
uniform vec4 halation_tint : source_color = vec4(1.0, 0.72, 0.42, 1.0);
uniform float grain = 0.045;
uniform float grain_dark_boost = 2.2;
uniform float sharpen = 0.75;
// composite
uniform float luma_blur = 0.5;
uniform float chroma_blur = 3.5;
uniform float chroma_delay = 1.5;
uniform float dot_crawl = 0.025;
uniform float interlace = 0.07;
uniform float lines = 480.0;
uniform float saturation = 1.12;
// transmission
uniform float jitter = 1.0;
uniform float snow = 1.0;
uniform float tear = 1.0;
uniform float dropout = 1.0;
uniform float killer = 0.35;
// optics: sun position from feed.gd (texture UV; sun_in_view = 0 when behind or far off-frame)
uniform vec2 sun_uv = vec2(-10.0);
uniform float sun_in_view = 0.0;
uniform float flare = 0.6;
uniform float glare = 0.4;
// camera colour science
uniform float grade = 0.6;
uniform float vibrance = 0.3;
// OSD overlay (premultiplied alpha, screen space, from feed.gd's OsdViewport)
uniform sampler2D osd_tex : filter_linear, hint_default_transparent;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec3 rgb2yiq(vec3 c) {
	return vec3(dot(c, vec3(0.299, 0.587, 0.114)), dot(c, vec3(0.596, -0.274, -0.322)), dot(c, vec3(0.211, -0.523, 0.312)));
}

vec3 yiq2rgb(vec3 c) {
	return vec3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z);
}

// Sensor exposure + black crush + highlight gain (may exceed 1; clipped later so halation can use the excess).
vec3 expo(vec3 c) {
	return max((c * exposure - black_crush) / (1.0 - black_crush), 0.0) * highlight_gain;
}

// Soft knee clip, per channel: bright warm areas drift toward white like a real CMOS.
vec3 sclip(vec3 c) {
	vec3 over = max(c - 0.8, 0.0);
	return min(c, vec3(0.8)) + 0.2 * (1.0 - exp(-over / 0.2));
}

// Small-sensor camera colour: cool shadows, warm highlights, gentle S-curve, greens leaning yellow,
// and less saturation in the darks. Real footage never has the clean primaries of a game render.
vec3 grade_fn(vec3 c) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	vec3 g = c * mix(vec3(0.94, 1.0, 1.06), vec3(1.04, 1.0, 0.95), smoothstep(0.15, 0.75, l));
	vec3 s = clamp(g, 0.0, 1.0);
	g = mix(g, s * s * (3.0 - 2.0 * s), 0.35);
	g.g = mix(g.g, 0.5 * (g.g + g.r), 0.12);
	float l2 = dot(g, vec3(0.2126, 0.7152, 0.0722));
	g = mix(vec3(l2), g, mix(0.9, 1.0, smoothstep(0.05, 0.4, l2)));
	// Vibrance: lift muted colours more than already saturated ones (keeps skin/sky natural).
	float sat = max(g.r, max(g.g, g.b)) - min(g.r, min(g.g, g.b));
	g = mix(vec3(l2), g, 1.0 + vibrance * (1.0 - clamp(sat * 2.0, 0.0, 1.0)));
	return mix(c, g, grade);
}

// Lens flare ghosts along the sun->centre axis, a faint 6-blade starburst, a halo ring, and veiling
// glare (light scattered inside the lens lifting the blacks). Only when the sun disc is really visible.
vec3 optics(vec2 uv, vec2 px, sampler2D tex) {
	vec3 sv = texture(tex, sun_uv).rgb;
	sv += texture(tex, sun_uv + vec2(px.x * 6.0, 0.0)).rgb + texture(tex, sun_uv - vec2(px.x * 6.0, 0.0)).rgb;
	sv += texture(tex, sun_uv + vec2(0.0, px.y * 6.0)).rgb + texture(tex, sun_uv - vec2(0.0, px.y * 6.0)).rgb;
	float vis = smoothstep(0.78, 0.97, dot(sv * 0.2, vec3(0.333))) * sun_in_view;
	if (vis <= 0.001) {
		return vec3(0.0);
	}
	vec2 asp = vec2(px.y / px.x, 1.0);
	vec2 axis = vec2(0.5) - sun_uv;
	float ks[5] = {0.45, 0.75, 1.15, 1.45, 1.9};
	float rs[5] = {0.025, 0.06, 0.035, 0.09, 0.05};
	vec3 cs[5] = {vec3(1.0, 0.6, 0.3), vec3(0.4, 1.0, 0.6), vec3(0.6, 0.5, 1.0), vec3(1.0, 0.8, 0.5), vec3(0.5, 0.8, 1.0)};
	vec3 fl = vec3(0.0);
	// Ghosts: soft discs with a brighter rim (aperture images). Strong enough to read against a bright
	// backlit scene; real ghosts are faint, but a game render has no lens dirt to carry them.
	for (int i = 0; i < 5; i++) {
		float d = length((uv - (sun_uv + axis * ks[i])) * asp);
		float disc = 1.0 - smoothstep(rs[i] * 0.7, rs[i], d);
		float rim = exp(-pow((d - rs[i] * 0.85) / (rs[i] * 0.12), 2.0));
		fl += cs[i] * (disc * 0.16 + rim * 0.12);
	}
	vec2 dv = (uv - sun_uv) * asp;
	float dist = length(dv);
	float ang = atan(dv.y, dv.x);
	float rays = pow(abs(cos(ang * 3.0)), 60.0) + 0.5 * pow(abs(cos(ang * 3.0 + 1.047)), 90.0);
	fl += vec3(1.0, 0.86, 0.66) * rays * exp(-dist * 3.5) * 0.7;
	fl += vec3(1.0, 0.72, 0.5) * exp(-pow((dist - 0.24) * 22.0, 2.0)) * 0.1;
	fl *= flare;
	vec3 veil = vec3(1.0, 0.82, 0.62) * glare * (0.05 + 0.25 * exp(-dist * 2.5));
	return (fl + veil) * vis;
}

void fragment() {
	vec2 uv = UV;
	vec2 px = TEXTURE_PIXEL_SIZE;
	float s = clamp(signal_q, 0.0, 1.0);
	float bad = 1.0 - s;
	float t = TIME;
	float tq = floor(t * 30.0);
	float field = mod(tq, 2.0);
	float line = floor(uv.y * lines);

	// ---- transmission geometry: per-line jitter and rolling sync tear (screen-space raster errors)
	float jh = hash12(vec2(line, tq)) - 0.5;
	float shift = jh * jitter * px.x * 14.0 * pow(bad, 1.6);
	shift += sin(uv.y * 9.0 + t * 1.7) * jitter * px.x * 3.0 * bad * bad; // slow wobble
	float bandPos = fract(t * 0.17 + 0.2 * sin(t * 0.6));
	float gate = smoothstep(0.3, 0.7, bad + 0.45 * (hash11(floor(t * 1.3)) - 0.5));
	float bandH = 0.03 + 0.07 * bad;
	float inband = 1.0 - smoothstep(0.0, bandH, abs(uv.y - bandPos));
	float tearAmt = inband * gate * tear;
	shift += tearAmt * (0.03 + 0.06 * bad) * (0.5 + 0.5 * sin(uv.y * 400.0 + t * 30.0));
	vec2 uvs = vec2(uv.x - shift, uv.y);

	// ---- lens: barrel distortion with edge zoom compensation, chromatic aberration
	vec2 p = uvs * 2.0 - 1.0;
	float r2 = dot(p, p);
	vec2 pd = p * (1.0 + distortion * r2) / (1.0 + distortion) / zoom;
	float r2d = dot(pd, pd);
	vec2 uvc = pd * 0.5 + 0.5;
	vec2 uvr = pd * (1.0 + ca * r2d) * 0.5 + 0.5;
	vec2 uvb = pd * (1.0 - ca * r2d) * 0.5 + 0.5;
	float inside = step(0.0, uvc.x) * step(uvc.x, 1.0) * step(0.0, uvc.y) * step(uvc.y, 1.0);

	// ---- sensor: centre tap with CA
	vec3 raw = vec3(texture(TEXTURE, uvr).r, texture(TEXTURE, uvc).g, texture(TEXTURE, uvb).b);
	vec3 cc = expo(raw);

	// halation: warm glow from bright excess, 8 taps in two rings
	vec2 hr = px * halation_radius;
	vec3 hv = vec3(0.0);
	hv += max(expo(texture(TEXTURE, uvc + vec2(hr.x, hr.y)).rgb) - halation_threshold, 0.0);
	hv += max(expo(texture(TEXTURE, uvc + vec2(-hr.x, hr.y)).rgb) - halation_threshold, 0.0);
	hv += max(expo(texture(TEXTURE, uvc + vec2(hr.x, -hr.y)).rgb) - halation_threshold, 0.0);
	hv += max(expo(texture(TEXTURE, uvc + vec2(-hr.x, -hr.y)).rgb) - halation_threshold, 0.0);
	vec2 hr2 = hr * 2.4;
	hv += 0.7 * max(expo(texture(TEXTURE, uvc + vec2(hr2.x, 0.0)).rgb) - halation_threshold, 0.0);
	hv += 0.7 * max(expo(texture(TEXTURE, uvc + vec2(-hr2.x, 0.0)).rgb) - halation_threshold, 0.0);
	hv += 0.7 * max(expo(texture(TEXTURE, uvc + vec2(0.0, hr2.y)).rgb) - halation_threshold, 0.0);
	hv += 0.7 * max(expo(texture(TEXTURE, uvc + vec2(0.0, -hr2.y)).rgb) - halation_threshold, 0.0);
	float hl = (hv.r + hv.g + hv.b) / 3.0 * 0.18 * halation;
	vec3 glow = vec3(hl) * halation_tint.rgb;

	// optical artifacts happen in the lens, before the sensor clips them
	if (sun_in_view > 0.001 && (flare > 0.0 || glare > 0.0)) {
		cc += optics(uvc, px, TEXTURE);
	}
	vec3 sens = grade_fn(sclip(cc + glow));

	// ---- composite: luma band-limit + edge ringing
	vec2 lo = vec2(1.3 * px.x, 0.0);
	float yc = rgb2yiq(sens).x;
	float yl = rgb2yiq(sclip(expo(texture(TEXTURE, uvc - lo).rgb) + glow)).x;
	float yr = rgb2yiq(sclip(expo(texture(TEXTURE, uvc + lo).rgb) + glow)).x;
	float ysm = 0.25 * yl + 0.5 * yc + 0.25 * yr;
	float y = mix(yc, ysm, luma_blur);
	y += sharpen * (yc - 0.5 * (yl + yr)) * 0.6; // overshoot -> bright/dark halo beside edges

	// chroma: wide horizontal blur, delayed to the right (chroma lags luma in composite)
	float cb = chroma_blur * px.x;
	float cd = chroma_delay * px.x;
	vec2 iq = vec2(0.0);
	iq += 1.0 * rgb2yiq(sclip(expo(texture(TEXTURE, uvc + vec2(-cb - cd, 0.0)).rgb) + glow)).yz;
	iq += 2.0 * rgb2yiq(sclip(expo(texture(TEXTURE, uvc + vec2(-cb * 0.5 - cd, 0.0)).rgb) + glow)).yz;
	iq += 3.0 * rgb2yiq(sclip(expo(texture(TEXTURE, uvc + vec2(-cd, 0.0)).rgb) + glow)).yz;
	iq += 2.0 * rgb2yiq(sclip(expo(texture(TEXTURE, uvc + vec2(cb * 0.5 - cd, 0.0)).rgb) + glow)).yz;
	iq += 1.0 * rgb2yiq(sclip(expo(texture(TEXTURE, uvc + vec2(cb - cd, 0.0)).rgb) + glow)).yz;
	iq /= 9.0;
	iq *= saturation;

	// dot crawl: chroma subcarrier leaking into luma, crawling over time
	y += dot_crawl * length(iq) * sin(uvc.x * (1.0 / px.x) * 1.5708 + line * 3.14159 + tq * 1.5708);

	// interlace: alternate-field line structure
	y *= 1.0 - interlace * mod(line + field, 2.0);

	// lens vignette, then sensor grain (stronger in darks, temporal)
	y *= 1.0 - vignette * smoothstep(0.25, 1.7, r2d);
	float gn = hash12(floor(uvc / px) + tq * 17.3) - 0.5;  // one grain cell per source pixel
	y += gn * grain * (0.2 + grain_dark_boost * pow(1.0 - clamp(y, 0.0, 1.0), 2.0)) * 2.0;

	// ---- OSD: added by the flight controller after the camera (no lens, no sensor), before the VTX.
	// Sampled at the jittered screen UV so line jitter and tears move it; 3 taps soften it like composite luma.
	vec2 opx = 1.0 / vec2(textureSize(osd_tex, 0));
	vec4 osd = 0.5 * texture(osd_tex, uvs) + 0.25 * (texture(osd_tex, uvs - vec2(opx.x, 0.0)) + texture(osd_tex, uvs + vec2(opx.x, 0.0)));
	vec3 oyiq = rgb2yiq(osd.rgb);
	y = y * (1.0 - osd.a) + oyiq.x;
	iq = iq * (1.0 - osd.a) + oyiq.yz;

	// ---- transmission: loss of contrast, snow, dropouts, color killer
	float pic = smoothstep(0.0, 0.25, s);
	y = y * (0.7 + 0.3 * smoothstep(0.0, 0.6, s)) + 0.04 * bad;
	float snowAmt = snow * pow(bad, 2.0) * 0.8;
	vec2 sc = vec2(floor(uv.x * 480.0), line);
	float n1 = hash12(sc + tq * 7.7) - 0.5;
	float n2 = hash12(vec2(floor(uv.x * 70.0), line) + tq * 3.1 + 11.0) - 0.5;
	y += (n1 * 1.0 + n2 * 0.5) * snowAmt * 0.9;
	// tear band gets bright noise
	y += tearAmt * 0.15 * (hash12(sc + tq) - 0.3);
	// dropouts: short noisy streaks on single lines
	float dh = hash12(vec2(line, floor(t * 20.0)) + 5.0);
	float dprob = dropout * bad * bad * 0.14;
	float xs = hash12(vec2(line, floor(t * 20.0)) + 9.0);
	float seg = step(xs, uv.x) * step(uv.x, xs + 0.05 + 0.25 * bad * hash11(line));
	float dmask = step(dh, dprob) * seg;
	y = mix(y, 0.35 + 0.65 * hash12(sc * 1.7 + tq), dmask);
	y = mix(0.45 + 0.9 * n1, y, pic); // total loss -> pure snow

	// color killer: chroma fades out as signal falls below the threshold
	float ck = smoothstep(killer - 0.22, killer, s);
	iq *= ck;
	vec2 cn = vec2(hash12(sc + tq * 2.3 + 3.0), hash12(sc + tq * 2.9 + 7.0)) - 0.5;
	iq += cn * snowAmt * 0.2 * smoothstep(0.0, 0.5, ck + 0.2) * pic;

	vec3 rgb = yiq2rgb(vec3(y, iq));
	COLOR = vec4(clamp(rgb, 0.0, 1.0), 1.0);
}
