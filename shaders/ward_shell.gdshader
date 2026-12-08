shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Lớp vỏ mờ của kết giới: sáng ở rìa (fresnel), có vân lục giác chạy nhẹ và gợn sóng tại điểm bị đánh.

uniform vec4 tint : source_color = vec4(1.0, 0.78, 0.3, 1.0);
uniform float intensity = 1.0;
uniform float fresnel_power = 2.6;
uniform float hex_scale = 9.0;
// Hướng (trong không gian vật thể) và thời điểm gợn sóng gần nhất; ripple = 0 là chưa có.
uniform vec3 hit_dir = vec3(0.0, 0.0, 1.0);
uniform float ripple : hint_range(0.0, 1.0) = 0.0;
// Hiện dần theo chiều cao (0 = ẩn, 1 = đủ).
uniform float grow : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_obj;

void vertex() {
	v_obj = VERTEX;
}

float hex_edges(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	vec2 k = abs(g);
	float d = max(dot(k, s * 0.5), k.x);
	return smoothstep(0.42, 0.5, d);
}

void fragment() {
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), fresnel_power);
	vec3 n = normalize(v_obj);
	float height = n.y * 0.5 + 0.5;
	float visible = grow >= 0.999 ? 1.0 : 1.0 - smoothstep(grow - 0.1, grow, height);
	float hex = hex_edges(vec2(atan(n.x, n.z) * hex_scale * 0.32, n.y * hex_scale * 0.6 - TIME * 0.2));
	float wave = 0.0;
	if (ripple > 0.0) {
		float d = acos(clamp(dot(n, normalize(hit_dir)), -1.0, 1.0));
		wave = smoothstep(0.35, 0.0, abs(d - ripple * 2.2)) * (1.0 - ripple);
	}
	float a = fres * (0.55 + 0.45 * hex) + wave * 1.6 + 0.05;
	ALBEDO = tint.rgb * a * intensity * visible;
	ALPHA = 1.0;
}
