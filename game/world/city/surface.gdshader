shader_type spatial;
// Sidewalks, curbs, footpaths and roofs: world-mapped PBR with wetness/puddles.
#include "res://world/city/wet.gdshaderinc"
#include "res://world/city/snow.gdshaderinc"

uniform sampler2D alb : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 tint = vec3(1.0);
uniform float tile = 3.0;
uniform float porous = 1.0;
uniform float snow_cover = 1.0;   // 1 roofs, ~0.55 shovelled sidewalks (set by world/christmas)

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	float up = smoothstep(0.4, 0.8, abs(wnrm.y));
	vec2 uv = mix(vec2(wpos.x + wpos.z, wpos.y), wpos.xz, up) / tile;
	vec3 a = texture(alb, uv).rgb * tint;
	vec3 n = texture(nrm, uv).xyz;
	vec3 o = texture(orm, uv).rgb;
	float rg = o.g;
	float metal = 0.0;
	float spec = 0.5;
	apply_wet(a, rg, metal, spec, n, wpos.xz, porous * up, TIME);
	apply_snow(a, rg, spec, n, wpos.xz, smoothstep(0.6, 0.9, abs(wnrm.y)) * up, snow_cover, 0.0);
	// tangent-space normal -> world (up faces: x east, image-up = -z) -> view space
	vec3 t = n * 2.0 - 1.0;
	vec3 nw = normalize(vec3(t.x, t.z, -t.y));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(nw, 0.0)).xyz, up));
	ALBEDO = a * mix(1.0, o.r, 0.6);
	ROUGHNESS = rg;
	METALLIC = metal;
	SPECULAR = spec;
}
