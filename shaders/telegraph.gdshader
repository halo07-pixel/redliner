shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Vùng báo đòn dưới sàn (Telegraph) và vùng nguy hiểm tồn tại lâu (sương lạnh).
// Kích thước lấy bằng mét từ MODEL_MATRIX nên cùng shader chạy cho hình tròn lẫn dải chữ nhật,
// và bề dày viền không méo khi mesh bị scale lệch trục (dải dài x hẹp).
// Nhịp wind-up: `progress` 0 -> 1 làm viền sáng dần và nhịp thở nhanh dần (tối đa ~2 Hz, không nháy gắt).

uniform vec4 tint : source_color = vec4(1.0, 0.12, 0.07, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.22;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.75;
// Bề dày viền (m) và hệ số sáng của viền (> 1 để glow bắt được, không cháy trắng).
uniform float rim_width = 0.35;
uniform float rim_boost = 1.5;
// Viền tối (m) ngoài cùng: tách vùng báo đòn khỏi nền cùng màu (lửa của người chơi). 0 = tắt.
uniform float outline_width = 0.0;
uniform float outline_alpha : hint_range(0.0, 1.0) = 0.85;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Tốc độ nhịp (rad/s) ở progress 0 và 1, và độ sâu nhịp (0 = tắt).
uniform float pulse_min = 3.0;
uniform float pulse_max = 12.0;
uniform float pulse_depth : hint_range(0.0, 0.5) = 0.18;
uniform float phase = 0.0;
// Hình dạng: false = đĩa tròn (mesh bán kính `mesh_radius`), true = hộp 1 x 1 trên mặt phẳng XZ.
uniform bool is_line = false;
uniform float mesh_radius = 1.0;

varying vec3 v_local;
varying vec3 v_scale;

void vertex() {
	v_local = VERTEX;
	v_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	float edge_m;
	if (is_line) {
		vec2 half_ext = 0.5 * vec2(v_scale.x, v_scale.z);
		vec2 p = abs(vec2(v_local.x * v_scale.x, v_local.z * v_scale.z));
		vec2 d = half_ext - p;
		edge_m = min(d.x, d.y);
	} else {
		edge_m = v_scale.x * mesh_radius - length(vec2(v_local.x, v_local.z)) * v_scale.x;
	}
	float rim = 1.0 - smoothstep(0.0, rim_width, max(edge_m - outline_width, 0.0));
	float rate = mix(pulse_min, pulse_max, progress);
	float pulse = 1.0 - pulse_depth * (0.5 - 0.5 * sin(TIME * rate + phase));
	float lit = mix(0.7, 1.0, progress);
	ALBEDO = tint.rgb * mix(1.0, rim_boost, rim);
	ALPHA = clamp(mix(base_alpha, rim_alpha, rim) * pulse * lit, 0.0, 1.0);
	if (edge_m < outline_width) {
		ALBEDO = vec3(0.0);
		ALPHA = outline_alpha;
	}
}
