shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, cull_back;

// Bóng ở lại khi né hoàn hảo: ruột đen, viền đỏ, mờ dần.
uniform vec3 rim_color : source_color = vec3(1.0, 0.0, 0.0);
uniform float amount : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 0.9);
	ALBEDO = mix(vec3(0.015, 0.0, 0.0), rim_color * 1.1, rim);
	ALPHA = amount * (0.85 + 0.15 * rim);
}
