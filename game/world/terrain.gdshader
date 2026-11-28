shader_type spatial;
// 4-layer terrain: forest floor, trail, dry grass, rock. Control map (world-space):
// R = distance to trail /16 m, G = sunny clearing, B = macro noise, A = detail noise.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D control : filter_linear, repeat_disable;
uniform float map_size = 256.0;
uniform bool use_tex = false;
uniform sampler2D alb0 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb1 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb2 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D alb3 : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm0 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm1 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm2 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D nrm3 : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm0 : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm1 : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm2 : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm3 : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 fallback0 : source_color = vec4(0.17, 0.12, 0.07, 1.0);
uniform vec4 fallback1 : source_color = vec4(0.36, 0.25, 0.14, 1.0);
uniform vec4 fallback2 : source_color = vec4(0.55, 0.42, 0.18, 1.0);
uniform vec4 fallback3 : source_color = vec4(0.32, 0.30, 0.27, 1.0);
uniform vec4 grass_tint : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float tile0 = 0.35;
uniform float tile1 = 0.45;
uniform float tile2 = 0.4;
uniform float tile3 = 0.3;
uniform float normal_fade_start = 25.0;
uniform float normal_fade_end = 90.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Anti-tiling: two scales/rotations of the same texture blended by macro noise.
vec4 aa(sampler2D t, vec2 p, float k, float n) {
	vec2 a = p * k;
	vec2 b = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * k * 0.21 + vec2(0.37, 0.11);
	return mix(texture(t, a), texture(t, b), 0.25 + 0.5 * n);
}

void fragment() {
	vec2 cuv = (wpos.xz + map_size * 0.5) / map_size;
	vec4 c = texture(control, cuv);
	float d = c.r * 16.0;
	float macro = c.b;
	float detail = c.a;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);

	// layer weights
	float w_trail = 1.0 - smoothstep(1.3 + detail * 0.9, 3.0 + detail * 1.8, d);
	float w_rock = smoothstep(0.17, 0.30, slope + (detail - 0.5) * 0.08);
	float w_grass = smoothstep(0.42, 0.62, c.g * 0.7 + macro * 0.5 + detail * 0.15) * (1.0 - w_trail);
	float w_floor = 1.0;
	// priority: floor < grass < trail < rock
	float wg = w_grass;
	float wt = w_trail;
	float wr = w_rock;
	float wf = max(0.0, 1.0 - max(wg, max(wt, wr)));
	float sum = wf + wg + wt + wr + 0.0001;
	wf /= sum; wg /= sum; wt /= sum; wr /= sum;

	vec2 p = wpos.xz;
	vec3 a0; vec3 a1; vec3 a2; vec3 a3;
	vec3 n0 = vec3(0.5, 0.5, 1.0); vec3 n1 = n0; vec3 n2 = n0; vec3 n3 = n0;
	vec3 o0 = vec3(1.0, 0.9, 0.0); vec3 o1 = o0; vec3 o2 = o0; vec3 o3 = o0;
	if (use_tex) {
		a0 = aa(alb0, p, tile0, macro).rgb;
		a1 = aa(alb1, p, tile1, macro).rgb * vec3(0.55, 0.45, 0.36);
		a2 = aa(alb2, p, tile2, macro).rgb * grass_tint.rgb;
		a3 = aa(alb3, p, tile3, macro).rgb;
		n0 = aa(nrm0, p, tile0, macro).rgb; n1 = aa(nrm1, p, tile1, macro).rgb;
		n2 = aa(nrm2, p, tile2, macro).rgb; n3 = aa(nrm3, p, tile3, macro).rgb;
		o0 = aa(orm0, p, tile0, macro).rgb; o1 = aa(orm1, p, tile1, macro).rgb;
		o2 = aa(orm2, p, tile2, macro).rgb; o3 = aa(orm3, p, tile3, macro).rgb;
	} else {
		float g = 0.8 + 0.4 * texture(control, cuv * 40.0).a;
		a0 = fallback0.rgb * g; a1 = fallback1.rgb * g; a2 = fallback2.rgb * g; a3 = fallback3.rgb * g;
		o0 = vec3(1.0, 0.9, 0.0);
	}
	vec3 alb = a0 * wf + a2 * wg + a1 * wt + a3 * wr;
	// macro colour variation breaks up repetition at distance
	alb *= 0.85 + 0.3 * macro;
	vec3 nm = n0 * wf + n2 * wg + n1 * wt + n3 * wr;
	vec3 orm = o0 * wf + o2 * wg + o1 * wt + o3 * wr;

	float nf = 1.0 - smoothstep(normal_fade_start, normal_fade_end, length(VERTEX));
	ALBEDO = alb;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nm, nf);
	NORMAL_MAP_DEPTH = 1.0;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.6;
	ROUGHNESS = clamp(orm.g, 0.75, 1.0);
	ROUGHNESS = mix(ROUGHNESS, 1.0, wt);
	SPECULAR = 0.25;
	METALLIC = 0.0;
}
