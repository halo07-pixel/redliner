shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"
// Hấp Linh Trận (SIPHON): trường năng lượng trên quad nằm ngang. Các vệt sáng xoắn chảy VÀO tâm (hút sinh lực về người chơi),
// sáng dần về tâm; mỗi nhịp hút (zone_ticked) một vòng sóng chạy từ mép vào tâm (`pulse` 1 -> 0).
// Dải nhiệt tối -> giữa -> lõi sáng suy ra từ MỘT cặp màu hệ.

uniform vec4 tint : source_color = vec4(0.35, 0.95, 0.68, 1.0);
uniform vec4 accent : source_color = vec4(1.0, 0.92, 0.55, 1.0);
uniform float intensity = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float core_mix : hint_range(0.0, 1.0) = 0.3;
// Tốc độ vệt chảy vào tâm, độ xoắn theo bán kính và số "làn" quanh vòng.
uniform float flow_speed = 0.9;
uniform float swirl = 1.4;
uniform float lanes = 5.0;

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x) + r * swirl;
	// Lấy mẫu nhiễu theo cos/sin của góc để không có đường nối; vệt chảy vào tâm vì mẫu phụ thuộc (r + TIME * tốc độ).
	vec2 dir = vec2(cos(ang), sin(ang)) * lanes * 0.35;
	float n = fx_fbm(dir + vec2(r * 3.5 + TIME * flow_speed, seed * 3.0));
	float streak = pow(smoothstep(0.42, 0.85, n), 1.4);
	float edge = 1.0 - smoothstep(0.82, 1.0, r);
	float toward_center = pow(1.0 - clamp(r, 0.0, 1.0), 1.3);
	// Sóng nhịp hút: vòng sáng chạy từ mép (pulse = 1) vào tâm (pulse = 0).
	float wave_r = mix(0.12, 0.95, pulse);
	float wave = exp(-pow((r - wave_r) / 0.07, 2.0)) * pulse;
	float h = clamp(0.2 + streak * 0.6 + toward_center * 0.35 + wave * 0.4, 0.0, 1.0);
	vec3 col = fx_heat_ramp(h, tint.rgb, accent.rgb, core_mix, 0.15);
	float glow = streak * (0.35 + toward_center * 1.1) + toward_center * 0.18 + wave * 1.3;
	ALBEDO = col * glow * edge * intensity * fade;
	ALPHA = 1.0;
}
