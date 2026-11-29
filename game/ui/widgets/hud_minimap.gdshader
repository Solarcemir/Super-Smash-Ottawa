shader_type canvas_item;
// Minimap disc: samples the pre-rendered city map around the player, rotated so the camera's
// forward points up; circular mask, neon rim, faint scan grid. `big` = whole city, north up.

uniform sampler2D map : filter_linear, repeat_disable;
uniform vec2 center_uv = vec2(0.5);
uniform vec2 fwd = vec2(0.0, -1.0);
uniform float radius_uv = 0.1;
uniform bool big = false;
uniform vec4 rim_color : source_color = vec4(0.35, 0.9, 1.0, 1.0);

void fragment() {
	vec2 s = UV * 2.0 - 1.0;               // -1..1, y down
	float d = length(s);
	vec2 uv;
	if (big) {
		uv = (UV - 0.5) / 0.96 + 0.5;
	} else {
		vec2 r = vec2(-fwd.y, fwd.x);
		vec2 m = s.x * r - s.y * fwd;      // screen -> map direction
		uv = center_uv + m * radius_uv;
	}
	vec3 col = texture(map, uv).rgb;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		col = vec3(0.03, 0.04, 0.08);
	}
	// scan grid + darken towards the rim
	vec2 g = abs(fract(uv * 40.0) - 0.5);
	col += vec3(0.1, 0.25, 0.35) * 0.12 * step(0.47, max(g.x, g.y));
	col *= mix(1.0, 0.55, smoothstep(0.55, 1.0, d));
	float alpha = 0.92;
	if (!big) {
		float rim = smoothstep(0.93, 0.955, d) - smoothstep(0.985, 1.0, d);
		col = mix(col, rim_color.rgb * 1.4, rim);
		alpha *= 1.0 - smoothstep(0.985, 1.0, d);
	} else {
		vec2 e = abs(UV - 0.5);
		float edge = step(0.494, max(e.x, e.y));
		col = mix(col, rim_color.rgb * 1.4, edge);
	}
	COLOR = vec4(col, alpha);
}
