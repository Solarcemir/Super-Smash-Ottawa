// Expanding shockwave ring with screen-space distortion behind the front and a hard glowing edge.
// Put on a PlaneMesh (ground slam) or on a camera-facing QuadMesh (`billboard`, air blast).
shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "res://vfx/shaders/vfx_common.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform bool billboard = false;
uniform float thickness = 0.1;      // in ring-UV units (radius 1 = quad edge)
uniform float distortion = 0.035;   // screen-UV offset at full strength
uniform float energy = 5.0;
uniform float breakup = 0.45;       // 0 = solid ring, 1 = heavily segmented
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float progress = 0.0;  // ring radius 0..1 (eased by the script)
instance uniform float fade = 1.0;      // 1 -> 0 over the life

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * vfx_billboard(MODEL_MATRIX, INV_VIEW_MATRIX, 0.0);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r) * 1.2, 0.002);
	float rad = progress * 0.97;
	float th = thickness * (0.35 + 0.65 * fade);
	float d = r - rad;
	float front = 1.0 - smoothstep(-aa, aa, d);                 // inside the front
	float wake = smoothstep(-th * 3.0, 0.0, d) * front;         // distortion band behind it
	float edge = smoothstep(-th - aa, -th + aa, d) * front;     // hard bright rim
	float hot = smoothstep(-th * 0.35 - aa, -th * 0.35 + aa, d) * front;
	vec2 dir2 = r > 1e-4 ? p / r : vec2(0.0);
	float n = vfx_noise(dir2 * 3.5 + vec2(TIME * 0.7, rad * 4.0));
	float brk = mix(1.0, smoothstep(0.25, 0.45, n), breakup);
	vec2 sdir;
	if (billboard) {
		sdir = vec2(dir2.x, dir2.y);
	} else {
		vec3 wdir = (MODEL_MATRIX * vec4(dir2.x, 0.0, dir2.y, 0.0)).xyz;
		vec3 vdir = (VIEW_MATRIX * vec4(wdir, 0.0)).xyz;
		sdir = vec2(vdir.x, -vdir.y);
		float sl = length(sdir);
		sdir = sl > 1e-4 ? sdir / sl : vec2(0.0);
	}
	vec2 off = sdir * wake * wake * distortion * fade;
	vec3 bg = textureLod(screen_tex, SCREEN_UV - off, 0.0).rgb;
	vec3 glow = mix(tint.rgb, vec3(1.0), hot * 0.85) * energy * edge * brk * fade;
	ALBEDO = bg + glow + tint.rgb * wake * 0.15 * energy * fade;
	ALPHA = clamp(wake * 3.0 + edge, 0.0, 1.0) * (1.0 - smoothstep(0.96, 1.0, r));
}
