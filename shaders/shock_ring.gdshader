shader_type spatial;
render_mode blend_add, depth_draw_never, depth_test_disabled, cull_disabled, unshaded;

// Vòng sóng lúc Phán Quyết nổ: viền mỏng lao ra rồi tắt. progress 0..1.
uniform vec3 color : source_color = vec3(1.0, 0.1, 0.22);
uniform float progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float front = mix(0.12, 0.94, 1.0 - pow(1.0 - progress, 3.0));
	float width = mix(0.22, 0.03, progress);
	float ring = smoothstep(front - width, front, r) * (1.0 - smoothstep(front, front + 0.04, r));
	float spikes = 0.65 + 0.35 * sin(atan(p.y, p.x) * 17.0 + progress * 11.0);
	ALBEDO = color * 3.2 + vec3(ring * ring);
	ALPHA = ring * spikes * (1.0 - progress);
}
