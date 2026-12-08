shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Dấu nốt của mini game. Pha thường (không cộng sáng) và có viền tối để đọc được trên vòng phép.
// mode 0: vòng co theo progress; mode 1: cung HOLD với đầu sáng; mode 2: vòng đơn (nhịp vàng).

uniform vec4 color : source_color = vec4(0.25, 1.0, 0.7, 1.0);
uniform int mode = 0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float arc_start = 0.0;
uniform float arc_span = 2.0;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

const vec3 DARK = vec3(0.02, 0.03, 0.05);

float band(float d, float half_width) {
	return 1.0 - smoothstep(half_width - 0.01, half_width + 0.01, abs(d));
}

void paint(inout vec3 col, inout float alpha, vec3 paint_color, float amount) {
	col = mix(col, paint_color, amount);
	alpha = max(alpha, amount);
}

void fragment() {
	vec2 c = (UV - vec2(0.5)) * vec2(2.0, -2.0);
	float r = length(c);
	vec3 col = DARK;
	float alpha = 0.0;
	if (mode == 0) {
		float ring = mix(0.94, 0.45, progress);
		alpha = (1.0 - smoothstep(0.40, 0.43, r)) * 0.72;
		paint(col, alpha, DARK, band(r - 0.45, 0.07));
		paint(col, alpha, vec3(1.0), band(r - 0.45, 0.025));
		paint(col, alpha, DARK, band(r - ring, 0.065));
		paint(col, alpha, color.rgb, band(r - ring, 0.032));
	} else if (mode == 1) {
		float rel = mod((atan(c.y, c.x) - arc_start) * sign(arc_span), TAU);
		float inside = step(rel, abs(arc_span));
		float done = step(rel, abs(arc_span) * progress);
		paint(col, alpha, DARK, band(r - 0.94, 0.045) * inside);
		paint(col, alpha, mix(color.rgb * 0.45, color.rgb, done), band(r - 0.94, 0.022) * inside);
		float head_angle = arc_start + arc_span * progress;
		float head = distance(c, vec2(cos(head_angle), sin(head_angle)) * 0.94);
		paint(col, alpha, DARK, 1.0 - smoothstep(0.055, 0.065, head));
		paint(col, alpha, vec3(1.0), 1.0 - smoothstep(0.035, 0.045, head));
	} else {
		paint(col, alpha, color.rgb, band(r - 0.9, 0.04));
	}
	ALBEDO = col;
	ALPHA = alpha * opacity;
}
