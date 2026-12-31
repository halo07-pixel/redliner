shader_type spatial;
render_mode blend_add, depth_draw_never, unshaded, cull_back;

// Chớp trúng đòn: sáng ở viền, mặt quay về camera chỉ ửng nhẹ -> boss vẫn thấy khối, không thành bóng phẳng.
uniform vec3 flash_color : source_color = vec3(1.0, 0.5, 0.4);
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	ALBEDO = flash_color * (1.0 + rim);
	ALPHA = amount * (0.06 + 0.9 * rim);
}
