shader_type spatial;
// City ground: urban gravel/concrete, grass where the park mask is set. World-planar mapping.

#include "res://world/city/wet.gdshaderinc"
#include "res://world/city/snow.gdshaderinc"

uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D alb_g : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm_g : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb_p : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm_p : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float map_size = 1200.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 muv = (wpos.xz + vec2(map_size * 0.5)) / map_size;
	float park = texture(mask, muv).r;
	vec2 t = wpos.xz / 3.0;
	vec2 t2 = wpos.xz / 2.0;
	vec3 g = texture(alb_g, t).rgb * vec3(0.62, 0.66, 0.7);
	vec3 p = texture(alb_p, t2).rgb * vec3(0.55, 0.85, 0.4);
	vec3 a = mix(g, p, park);
	vec3 nm = mix(texture(nrm_g, t).xyz, texture(nrm_p, t2).xyz, park);
	float rg = 0.92;
	float metal = 0.0;
	float spec = 0.5;
	apply_wet(a, rg, metal, spec, nm, wpos.xz, 1.0, TIME);
	apply_snow(a, rg, spec, nm, wpos.xz, 1.0, mix(0.85, 1.0, park), 0.0);
	ALBEDO = a;
	NORMAL_MAP = nm;
	ROUGHNESS = rg;
	METALLIC = metal;
	SPECULAR = spec;
}
