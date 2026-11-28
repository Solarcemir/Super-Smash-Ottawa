shader_type spatial;
// Foliage/grass cards: recolours the source albedo toward dry gold, adds backlight
// transmission (the glowing backlit-grass look) and a cheap wind sway.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float dry = 0.0;
uniform vec4 gold : source_color = vec4(1.0, 0.78, 0.32, 1.0);
uniform float gold_gain = 3.3;
uniform float backlight_amt = 0.8;
uniform float wind = 0.0;
uniform float scissor = 0.45;
uniform float base_dark = 0.6;
uniform float fade_h = 1.0;

varying float hgt;

void vertex() {
	hgt = clamp(VERTEX.y / fade_h, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = sin(TIME * 1.7 + wp.x * 0.45 + wp.z * 0.3) + 0.5 * sin(TIME * 3.1 + wp.z * 0.9);
	VERTEX.x += s * wind * hgt * hgt;
	VERTEX.z += s * 0.6 * wind * hgt * hgt;
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a < scissor) { discard; }
	float lum = dot(t.rgb, vec3(0.3, 0.59, 0.11));
	vec3 dry_col = gold.rgb * lum * gold_gain;
	vec3 col = mix(t.rgb * tint.rgb, dry_col, dry);
	col *= mix(base_dark, 1.0, hgt);   // darker at the roots = fake AO
	ALBEDO = col;
	ROUGHNESS = 0.8;
	SPECULAR = 0.2;
	BACKLIGHT = col * backlight_amt;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
