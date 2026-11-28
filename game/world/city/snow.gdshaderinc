// Snow cover shared by the city shaders. Global uniform `snow` (0..1) is set by looks/look_controller.gd.
global uniform float snow;

float s_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float s_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(s_hash(i), s_hash(i + vec2(1.0, 0.0)), f.x), mix(s_hash(i + vec2(0.0, 1.0)), s_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Settles snow on an upward-facing surface. up: 0..1 how flat-up it is; cover: 1 deep (roofs, lawns), <1 patchy (cleared walks,
// tyre tracks); slush 0..1: grey wet snow near curbs. nrm is a tangent-space 0..1 normal (NORMAL_MAP convention); pass vec3(0.5,0.5,1.0) if none.
void apply_snow(inout vec3 alb, inout float rough, inout float spec, inout vec3 nrm, vec2 wp, float up, float cover, float slush) {
	if (snow <= 0.001) { return; }
	float n = s_noise(wp * 0.7) * 0.6 + s_noise(wp * 3.3) * 0.4;
	float thr = (1.0 - n) * 0.55;
	float c = smoothstep(thr, thr + 0.12, snow * cover) * up;
	vec3 sn = vec3(0.86, 0.89, 0.93) * (0.94 + 0.06 * s_noise(wp * 11.0));
	vec3 sl = vec3(0.42, 0.42, 0.44) * (0.85 + 0.3 * s_noise(wp * 2.1));
	vec3 scol = mix(sn, sl, slush);
	alb = mix(alb, scol, c);
	rough = mix(rough, mix(0.62, 0.18, slush), c);
	spec = mix(spec, 0.55, c);
	nrm = mix(nrm, vec3(0.5, 0.5, 1.0), c * 0.85);
}
