shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Đạn Boss: ba phần dùng chung một shader (part 0 = lõi, 1 = quầng, 2 = đuôi nón).
// Màu đi theo dải tối -> giữa -> lõi sáng (suy ra từ một màu hệ ở GDScript), cường độ lõi và quầng
// chỉnh độc lập qua `intensity` thay vì nhân thẳng albedo lên HDR.

uniform vec4 dark_color : source_color = vec4(0.1, 0.25, 0.4, 1.0);
uniform vec4 mid_color : source_color = vec4(0.4, 0.85, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.9, 1.0, 1.0, 1.0);
uniform int part = 1;
uniform float intensity = 2.0;
uniform float flicker : hint_range(0.0, 0.5) = 0.18;
// Kiểu đạn: số bậc chia viền (0 = mịn, > 0 = mặt cắt tinh thể) và nhịp/độ sâu đốm sáng chạy dọc đuôi.
uniform int facets = 0;
uniform float spark_freq = 30.0;
uniform float spark_depth : hint_range(0.0, 1.0) = 0.2;
// Pha lệch cố định theo từng viên đạn (0..1) để đạn bắn cùng lúc không nhấp nháy đồng bộ.
uniform float seed : hint_range(0.0, 1.0) = 0.0;
// Chiều cao mesh nón (local) của đuôi.
uniform float tail_length = 3.2;

varying float v_axis;

void vertex() {
	v_axis = VERTEX.y / tail_length + 0.5;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	if (facets > 0) {
		facing = floor(facing * float(facets) + 0.5) / float(facets);
	}
	float flick = 1.0 + flicker * sin(TIME * 21.0 + seed * TAU) * sin(TIME * 8.3 + seed * 11.0);
	vec3 col;
	float k;
	if (part == 0) {
		float c = pow(facing, 2.5);
		col = mix(mid_color.rgb, core_color.rgb, c);
		k = 0.55 + 0.45 * c;
	} else if (part == 1) {
		col = mix(dark_color.rgb, mid_color.rgb, facing);
		k = 0.1 + 0.55 * pow(facing, 2.0);
	} else {
		float head = clamp(v_axis, 0.0, 1.0);
		float spark = 1.0 - spark_depth + spark_depth * sin(v_axis * spark_freq - TIME * 26.0 + seed * TAU);
		col = mix(dark_color.rgb, mid_color.rgb, head);
		k = pow(head, 1.1) * spark * (0.45 + 0.55 * facing);
	}
	ALBEDO = col * k * intensity * flick;
	ALPHA = 1.0;
}
