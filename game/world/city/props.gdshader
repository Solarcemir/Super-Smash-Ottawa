shader_type spatial;
// Street furniture / rooftop clutter: vertex colour albedo; UV.x = 1 marks emissive parts (lamp heads, signal lenses).
global uniform float night;
#include "res://world/city/snow.gdshaderinc"

varying vec3 vcol;
varying float vemit;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	vcol = COLOR.rgb;
	vemit = UV.x;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 a = vcol;
	float r = 0.55;
	float sp = 0.5;
	vec3 nn = vec3(0.5, 0.5, 1.0);
	apply_snow(a, r, sp, nn, wp.xz * 3.0 + wp.y, smoothstep(0.55, 0.85, normalize(wn).y) * (1.0 - step(0.5, vemit)), 1.0, 0.0);
	ALBEDO = a;
	ROUGHNESS = r;
	METALLIC = 0.2;
	EMISSION = vcol * vemit * (0.2 + 16.0 * night);
}
