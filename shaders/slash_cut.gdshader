shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, unshaded;

// Vết cắt thẳng, nhọn hai đầu: lõi trắng mảnh, viền đen, quầng đỏ. UV.x dọc vết, UV.y ngang vết.
uniform vec3 core_color : source_color = vec3(1.0, 0.92, 0.9);
uniform vec3 glow_color : source_color = vec3(1.0, 0.05, 0.16);
uniform float glow_boost : hint_range(0.5, 8.0) = 2.8;
uniform float width : hint_range(0.0, 1.0) = 1.0;  // độ dày hiện tại (co lại khi tắt)
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float along = pow(max(sin(UV.x * PI), 0.0), 0.7) * width;
	float d = abs(UV.y - 0.5) * 2.0 / max(along, 0.001);
	float core = 1.0 - smoothstep(0.08, 0.18, d);
	float dark = (1.0 - smoothstep(0.36, 0.5, d)) * (1.0 - core);
	float halo = pow(max(1.0 - d, 0.0), 2.0);
	float alpha = dark * 0.85 * alpha_mul * step(0.001, along);
	vec3 glow = (core_color * core * 1.6 + glow_color * halo) * glow_boost * alpha_mul * step(0.001, along);
	ALBEDO = glow;
	ALPHA = alpha;
}
