shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Tia phép: hình trụ nằm dọc trục bắn. `along` = 0 ở gốc, 1 ở đầu xa.

uniform vec4 tint : source_color = vec4(0.3, 1.0, 0.75, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float intensity = 3.0;
// Đầu tia đã bay tới đâu (0..1) và độ mờ chung (0..1).
uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float core_power = 2.0;
uniform float scroll_speed = 24.0;

varying float along;

void vertex() {
	along = VERTEX.y + 0.5;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float core = pow(facing, core_power);
	float streak = 0.62 + 0.38 * sin(UV.x * 48.0 + along * 8.0 - TIME * scroll_speed);
	float streak2 = 0.78 + 0.22 * sin(UV.x * 17.0 - along * 13.0 + TIME * scroll_speed * 0.7);
	float helix = pow(max(0.0, cos(UV.x * TAU * 2.0 + along * 14.0 - TIME * scroll_speed * 0.85)), 5.0) * 0.65;
	float head = 1.0 - smoothstep(progress - 0.08, progress, along);
	float tail = smoothstep(0.0, 0.04, along);
	float far_fade = 1.0 - smoothstep(0.85, 1.0, along) * 0.8;
	float d = (along - progress) * 14.0;
	float tip = exp(-d * d) * step(progress, 0.999) * 1.6;
	vec3 col = mix(tint.rgb, core_color.rgb, core) * (core * 0.95 + 0.32) * streak * streak2;
	col += mix(tint.rgb, core_color.rgb, 0.55) * helix;
	col += core_color.rgb * tip;
	ALBEDO = col * intensity * head * tail * far_fade * fade;
	ALPHA = 1.0;
}
