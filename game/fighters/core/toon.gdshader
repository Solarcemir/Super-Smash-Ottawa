shader_type spatial;
// Anime cel shading for fighters: two hard light bands, a crisp specular highlight and a rim light.
// Lit by the scene's sun, shadows and ambient like everything else, so characters sit in the city.

uniform vec4 albedo : source_color = vec4(1.0);
uniform float shade_level = 0.55;    // brightness of the shadow band (fraction of the lit band)
uniform float rim_strength = 0.35;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.9, 1.0);
uniform float spec_strength = 0.25;
uniform float emission_strength = 0.0;
uniform float saturation = 1.3;      // anime colours read stronger than the realistic city around them

void fragment() {
	float l = dot(albedo.rgb, vec3(0.299, 0.587, 0.114));
	ALBEDO = clamp(mix(vec3(l), albedo.rgb, saturation), 0.0, 1.0);
	ROUGHNESS = 0.7;
	SPECULAR = 0.2;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = albedo.rgb * emission_strength + rim_color.rgb * smoothstep(0.45, 0.6, rim) * rim_strength;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Light and shadow bands with a thin soft edge (anime "terminator" line).
	float lit = smoothstep(0.0, 0.04, ndl * ATTENUATION);
	float band = mix(shade_level, 1.0, lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * band * 0.9;
	vec3 h = normalize(LIGHT + VIEW);
	float spec = smoothstep(0.92, 0.94, dot(NORMAL, h)) * lit;
	SPECULAR_LIGHT += LIGHT_COLOR * spec * spec_strength;
}
