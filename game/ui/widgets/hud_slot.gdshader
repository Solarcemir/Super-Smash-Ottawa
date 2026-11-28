shader_type canvas_item;
// HUD ability slot, two layers of the same rounded box (one shader, `layer` picks):
//  layer 0 = background: dark-to-colour gradient, glossy top, border, outer "READY" glow pulse.
//  layer 1 = cooldown overlay: clockwise radial sweep (dark = still cooling) with a bright edge.
// The ColorRect is larger than the box by `margin` px on every side so the glow can bleed out.
// No textures, a handful of ALU ops per pixel on ~3 small rects.

uniform int layer = 0;
uniform vec2 rect_size = vec2(140.0);
uniform float margin = 18.0;
uniform float corner = 18.0;
uniform vec4 color_a : source_color = vec4(0.85, 0.08, 0.12, 1.0);   // character main colour
uniform vec4 color_b : source_color = vec4(1.0, 0.8, 0.3, 1.0);      // accent / border
uniform float progress = 0.0;   // fraction of cooldown remaining, 1 = just cast, 0 = ready
uniform float ready_glow = 0.0; // 0..1, ultimate ready pulse strength
uniform float flash = 0.0;      // 0..1, short white flash when an ability comes off cooldown / is cast

float box_sdf(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + vec2(r);
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * rect_size - rect_size * 0.5;
	vec2 hs = rect_size * 0.5 - vec2(margin);
	float d = box_sdf(p, hs, corner);
	float aa = 1.2;
	float inside = 1.0 - smoothstep(-aa, 0.0, d);
	vec4 col = vec4(0.0);
	if (layer == 0) {
		// vertical gradient: deep ink at the bottom, character colour at the top
		float v = clamp(p.y / (hs.y * 2.0) + 0.5, 0.0, 1.0);
		vec3 ink = vec3(0.03, 0.04, 0.12);
		vec3 base = mix(color_a.rgb * 0.95, mix(ink, color_a.rgb * 0.35, 0.5), smoothstep(0.0, 1.0, v));
		// glossy highlight in the upper half
		float gloss = smoothstep(0.0, -hs.y, p.y) * 0.18 * (1.0 - smoothstep(-hs.y * 0.05, 0.0, p.y));
		base += vec3(gloss);
		// diagonal anime speed stripes, very faint
		base += vec3(0.04) * step(0.5, fract((p.x + p.y) * 0.045));
		// border: accent colour, brighter on top
		float border = smoothstep(-5.0, -3.5, d) * inside;
		vec3 bcol = mix(color_b.rgb, vec3(1.0), 0.25 + 0.35 * (1.0 - v));
		base = mix(base, bcol, border);
		// inner dark rim under the border for readability on bright snow
		base *= 1.0 - smoothstep(-9.0, -5.0, d) * (1.0 - border) * 0.35;
		base = mix(base, vec3(1.0), flash * 0.55);
		// outer glow (always a soft drop shadow; gold pulse when READY)
		float pulse = 0.65 + 0.35 * sin(TIME * 6.0);
		float od = max(d, 0.0);
		float shadow = exp(-od / 5.0) * 0.5;
		float glow = exp(-od / (margin * 0.42)) * ready_glow * (0.55 + 0.45 * pulse);
		vec3 gcol = mix(color_b.rgb, vec3(1.0, 0.95, 0.7), 0.3);
		vec3 orgb = mix(vec3(0.0, 0.0, 0.05), gcol, glow / (glow + shadow + 0.0001));
		float oa = max(shadow, min(glow * 1.25, 1.0));
		// rotating sparkle on the ready border
		float ang = atan(p.x, -p.y);
		float spark = pow(max(0.0, sin(ang * 2.0 - TIME * 4.0)), 24.0) * ready_glow * smoothstep(8.0, 0.0, abs(d));
		orgb = mix(orgb, vec3(1.0), spark);
		oa = max(oa, spark);
		col = vec4(mix(orgb, base, inside), mix(oa, 0.94, inside));
		// ready: shimmering inner ring too
		col.rgb += gcol * ready_glow * pulse * smoothstep(-14.0, -4.0, d) * inside * 0.6;
		col.rgb = mix(col.rgb, vec3(1.0), spark * inside);
	} else {
		if (progress <= 0.0) { discard; }
		// angle from 12 o'clock, clockwise, 0..1
		float a = atan(p.x, -p.y) / 6.2831853;
		a = fract(a + 1.0);
		float lit = 1.0 - progress;
		float dark = step(lit, a);
		vec4 shade = vec4(0.01, 0.02, 0.08, 0.68);
		// bright edge on the sweep boundary
		float ang_px = abs(a - lit) * 6.2831853 * length(p);
		float edge = (1.0 - smoothstep(0.0, 2.5, ang_px)) * step(4.0, length(p));
		col = shade * dark;
		col = mix(col, vec4(color_b.rgb, 0.9), edge * 0.9);
		col.a *= inside;
	}
	COLOR = col;
}
