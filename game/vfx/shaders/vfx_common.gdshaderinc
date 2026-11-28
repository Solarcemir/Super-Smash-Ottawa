// Shared helpers for the game/vfx shaders: cheap procedural noise (no textures) and billboards.

float vfx_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vfx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = vfx_hash(i);
	float b = vfx_hash(i + vec2(1.0, 0.0));
	float c = vfx_hash(i + vec2(0.0, 1.0));
	float d = vfx_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// 3 octaves, roughly 0..1.
float vfx_fbm(vec2 p) {
	float s = 0.5 * vfx_noise(p);
	p = p * 2.03 + vec2(17.1, 9.7);
	s += 0.25 * vfx_noise(p);
	p = p * 2.01 + vec2(5.3, 31.4);
	s += 0.125 * vfx_noise(p);
	return s / 0.875;
}

// Camera-facing basis at the instance origin, keeping the instance scale, rotated by `ang` in screen.
mat4 vfx_billboard(mat4 model, mat4 inv_view, float ang) {
	mat4 w = mat4(normalize(inv_view[0]), normalize(inv_view[1]), normalize(inv_view[2]), model[3]);
	float c = cos(ang);
	float s = sin(ang);
	w = w * mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	return w * mat4(vec4(length(model[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(model[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(model[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

// Keeps the instance Y axis (e.g. particle velocity with particle_flag_align_y) and turns the
// quad around it to face the camera: velocity-stretched streaks.
mat4 vfx_axis_billboard(mat4 model, mat4 inv_view) {
	vec3 pos = model[3].xyz;
	vec3 y = model[1].xyz;
	float ylen = max(length(y), 1e-4);
	y /= ylen;
	vec3 to_cam = normalize(inv_view[3].xyz - pos);
	vec3 x = cross(y, to_cam);
	float xl = length(x);
	x = xl > 1e-4 ? x / xl : normalize(inv_view[0].xyz);
	vec3 z = cross(x, y);
	return mat4(vec4(x * length(model[0].xyz), 0.0), vec4(y * ylen, 0.0), vec4(z, 0.0), vec4(pos, 1.0));
}
