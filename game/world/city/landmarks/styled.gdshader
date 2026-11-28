shader_type spatial;
// Tag/landmark-styled buildings: vertex COLOR.rgb = wall or roof colour, COLOR.a = mode
// (1 wall with procedural windows, 0 plain surface (roof, stone), 0.5 emissive lit part: clock faces, signs).
// UV = metres (u along the wall, v height above ground); UV2.x = window spacing (0 = none), UV2.y = floor height.
global uniform float night;
#include "res://world/city/snow.gdshaderinc"
uniform float metal_roof = 0.0;

varying vec4 vc;
varying vec2 vuv;
varying vec2 vuv2;
varying vec3 wpos;
varying vec3 wnrm;

float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vc = COLOR;
	vuv = UV;
	vuv2 = UV2;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 col = pow(vc.rgb, vec3(1.18)) * 0.82;
	float win = 0.0;
	float lit = 0.0;
	float n = h21(floor(wpos.xz * 1.7) + floor(wpos.y * 1.7)) * 0.08 - 0.04;
	if (vc.a > 0.75 && vuv2.x > 0.1) {
		vec2 cell = vec2(vuv2.x, max(vuv2.y, 2.5));
		vec2 id = floor(vec2(vuv.x, vuv.y) / cell);
		vec2 f = fract(vec2(vuv.x, vuv.y) / cell);
		float fw = max(fwidth(vuv.x / cell.x), fwidth(vuv.y / cell.y));
		float inside = step(0.22, f.x) * step(f.x, 0.78) * step(0.3, f.y) * step(f.y, 0.82);
		inside = mix(inside, 0.55 * 0.5, smoothstep(0.15, 0.5, fw));
		win = inside * step(2.0, vuv.y);
		float r = h21(id + vec2(floor(vc.r * 97.0), floor(vc.g * 91.0)));
		lit = step(r, 0.28) * win;
		// stone course lines
		float course = smoothstep(0.0, 0.02, abs(fract(vuv.y / 0.45) - 0.5) - 0.47);
		col *= 1.0 - 0.06 * (1.0 - course);
	} else if (vc.a < 0.25) {
		float blocks = smoothstep(0.0, 0.03, abs(fract(wpos.y * 1.7 + wpos.x * 0.9) - 0.5) - 0.46);
		col *= 1.0 - 0.05 * (1.0 - blocks);
	}
	col *= 1.0 + n;
	ALBEDO = mix(col, vec3(0.03, 0.045, 0.06), win * 0.92);
	ROUGHNESS = mix(0.8, 0.12, win);
	METALLIC = mix(0.0, 0.0, win);
	if (vc.a < 0.25) {
		ROUGHNESS = mix(0.8, 0.45, metal_roof);
		METALLIC = metal_roof * 0.3;
	}
	if (vc.a < 0.25 || vc.a > 0.75) {  // roofs, stone tops and ledges hold snow; windows/walls only on near-flat faces
		float rn = ROUGHNESS;
		float sp = 0.5;
		vec3 nn = vec3(0.5, 0.5, 1.0);
		float flat_up = smoothstep(0.55, 0.9, normalize(wnrm).y);
		vec3 c2 = col;
		apply_snow(c2, rn, sp, nn, wpos.xz, flat_up, 1.0, 0.0);
		ALBEDO = mix(ALBEDO, c2, flat_up);
		ROUGHNESS = mix(ROUGHNESS, rn, flat_up);
		METALLIC *= 1.0 - flat_up * snow;
	}
	vec3 em = vec3(0.0);
	em += vec3(1.0, 0.72, 0.4) * lit * night * 1.6;
	if (vc.a > 0.4 && vc.a < 0.6) {
		em += vc.rgb * (0.35 + 4.0 * night);
	}
	EMISSION = em;
}
