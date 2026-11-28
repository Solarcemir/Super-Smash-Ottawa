shader_type spatial;
// Asphalt ribbon. UV = (metres along the road, metres across from the centre line).
// COLOR.r = width / 32, COLOR.g = kind: 0 two-way marked, 0.5 one-way marked, 1 unmarked.

#include "res://world/city/wet.gdshaderinc"
#include "res://world/city/snow.gdshaderinc"

uniform sampler2D alb : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;

varying vec2 info;
varying vec3 wpos;

void vertex() {
	info = COLOR.rg;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line(float x, float c, float w, float aa) {
	return 1.0 - smoothstep(w * 0.5, w * 0.5 + aa, abs(x - c));
}

void fragment() {
	float w = info.x * 32.0;
	float kind = info.y;
	vec2 t = UV / 5.0;
	vec3 col = texture(alb, t).rgb * 0.9;
	vec3 o = texture(orm, t).rgb;
	float lat = UV.y;
	float aa = max(fwidth(lat), 0.01);
	float dash = step(fract(UV.x / 9.0), 0.33);
	float paint = 0.0;
	if (kind < 0.9 && w > 5.5) {
		paint = line(abs(lat), w * 0.5 - 0.3, 0.12, aa);
		float lanes = floor(w / 3.2);
		if (kind < 0.25 && w > 6.0) {
			float c = line(abs(lat), 0.13, 0.1, aa);
			col = mix(col, vec3(0.8, 0.62, 0.1), c * 0.9);
			float per_side = floor(lanes * 0.5);
			for (int k = 1; k < 4; k++) {
				if (float(k) < per_side) {
					paint = max(paint, line(abs(lat), float(k) * (w * 0.5 - 0.3) / per_side, 0.12, aa) * dash);
				}
			}
		} else if (kind > 0.25) {
			for (int k = 1; k < 5; k++) {
				if (float(k) < lanes) {
					paint = max(paint, line(lat, -w * 0.5 + float(k) * w / lanes, 0.12, aa) * dash);
				}
			}
		}
	}
	// wear: darker tyre tracks in lanes, repair patches, oil stains
	float lanew = max(w / max(floor(w / 3.2), 1.0), 2.5);
	float track = smoothstep(0.35, 0.0, abs(fract((lat + w * 0.5) / lanew) - 0.5) - 0.0 - 0.28) * 0.0;
	vec2 pc = floor(UV / vec2(6.0, 3.5));
	float patch_id = step(0.88, fract(sin(dot(pc, vec2(12.9, 78.2))) * 43758.5));
	vec2 pf = fract(UV / vec2(6.0, 3.5));
	float patch = patch_id * step(0.1, pf.x) * step(pf.x, 0.9) * step(0.15, pf.y) * step(pf.y, 0.85);
	col *= 1.0 - 0.3 * patch;
	float lanes_f = abs(fract((lat + w * 0.5) / lanew) - 0.5);
	col *= 1.0 - 0.18 * smoothstep(0.35, 0.15, lanes_f) * step(5.5, w) + track;
	col = mix(col, vec3(0.85), paint * 0.85);
	vec3 nm = texture(nrm, t).xyz;
	float rg = mix(o.g * 0.9 + 0.1, 0.6, paint);
	float metal = 0.0;
	float spec = 0.5;
	apply_wet(col, rg, metal, spec, nm, wpos.xz, 1.0 - paint * 0.5, TIME);
	// snow: ploughed road, tyre tracks stay dark and wet, slush piles against the curbs
	float wheel = smoothstep(0.35, 0.8, abs(lanes_f * lanew) ) * (1.0 - smoothstep(1.2, 1.7, abs(lanes_f * lanew)));
	float edge = smoothstep(w * 0.5 - 2.0, w * 0.5 - 0.3, abs(lat));
	float cover = mix(0.8, 0.12, wheel * (1.0 - edge)) * (1.0 - 0.6 * paint);
	cover = mix(cover, 1.0, edge);
	vec3 nm2 = nm;
	apply_snow(col, rg, spec, nm2, wpos.xz, 1.0, cover, edge * 0.85 + wheel * 0.3 * snow);
	nm = nm2;
	ALBEDO = col;
	NORMAL_MAP = nm;
	ROUGHNESS = rg;
	METALLIC = metal;
	SPECULAR = spec;
}
