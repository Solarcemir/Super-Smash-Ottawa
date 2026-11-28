shader_type spatial;
// Inverted-hull outline (next pass of the toon material): grow along normals, draw back faces only.
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(0.05, 0.04, 0.06, 1.0);
uniform float width = 0.012;  // metres

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
