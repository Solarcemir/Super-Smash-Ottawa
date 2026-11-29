shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, cull_front, fog_disabled, shadows_disabled;
// Fake street-lamp light pool: a box around the lamp foot that reads the depth buffer and adds a warm radial glow to
// whatever surface is inside it (road, sidewalk, wall base). Costs nothing per light; the 48 real OmniLights near the camera
// add the specular on top, so the pool fades out with camera distance to avoid doubling up.
global uniform float night;
global uniform float neon;
global uniform float wetness;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 col : source_color = vec3(1.0, 0.52, 0.2);
uniform float radius = 12.0;
uniform float strength = 0.16;
uniform float y_off = 1.5;

varying flat vec3 ctr;

// v2 neon lamps: same rule as LookController.lamp_color(): half warm sodium, a quarter cyan, a quarter magenta.
vec3 neon_lamp(vec3 p, vec3 warm) {
	int n = int(floor(p.x * 0.37) + floor(p.z * 0.53));
	n = ((n % 4) + 4) % 4;
	vec3 c = n == 2 ? vec3(0.1, 0.85, 1.0) : (n == 3 ? vec3(1.0, 0.15, 0.75) : warm);
	return mix(warm, c, neon);
}

void vertex() {
	ctr = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz - vec3(0.0, y_off, 0.0);
}

void fragment() {
	float d = texture(depth_tex, SCREEN_UV).x;
	if (d < 1e-6) { discard; }
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vp.xyz /= vp.w;
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp.xyz, 1.0)).xyz;
	vec3 rel = wp - ctr;
	float r = length(rel.xz) / radius;
	float f = pow(clamp(1.0 - r, 0.0, 1.0), 2.2);
	float hf = smoothstep(3.0, 0.4, rel.y) * smoothstep(-1.2, -0.2, rel.y);
	float cd = length(ctr - CAMERA_POSITION_WORLD);
	float cf = smoothstep(8.0, 40.0, cd);
	ALBEDO = neon_lamp(ctr, col) * f * hf * cf * strength * night * (1.0 + 0.35 * wetness);
}
