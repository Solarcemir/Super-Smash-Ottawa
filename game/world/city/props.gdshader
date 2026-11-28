shader_type spatial;
// Street furniture / rooftop clutter: vertex colour albedo; UV.x = 1 marks emissive parts (lamp heads, signal lenses).
global uniform float night;

varying vec3 vcol;
varying float vemit;

void vertex() {
	vcol = COLOR.rgb;
	vemit = UV.x;
}

void fragment() {
	ALBEDO = vcol;
	ROUGHNESS = 0.55;
	METALLIC = 0.2;
	EMISSION = vcol * vemit * (0.2 + 16.0 * night);
}
