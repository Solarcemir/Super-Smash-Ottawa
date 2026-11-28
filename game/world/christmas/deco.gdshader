shader_type spatial;
// Christmas decoration: vertex (x instance) colour rgb = albedo, alpha > 0.5 = emissive light bulb / star. Dusted with snow on top faces.
// Emission is always on (cheap fake light, bloom picks it up) and grows with the global `night`.
global uniform float night;
#include "res://world/city/snow.gdshaderinc"

varying vec3 wp;
varying vec3 wn;
varying float tw;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	tw = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 a = COLOR.rgb;
	float em = step(0.5, COLOR.a);
	float r = 0.6;
	float sp = 0.5;
	vec3 nn = vec3(0.5, 0.5, 1.0);
	apply_snow(a, r, sp, nn, wp.xz * 2.0 + wp.y, smoothstep(0.5, 0.85, normalize(wn).y) * (1.0 - em), 1.0, 0.0);
	ALBEDO = mix(a, a * 0.3, em);
	ROUGHNESS = mix(r, 0.3, em);
	float tws = 0.8 + 0.2 * sin(TIME * (2.0 + tw * 2.0) + tw * 40.0);
	EMISSION = COLOR.rgb * em * (1.1 + 5.0 * night) * tws;
}
