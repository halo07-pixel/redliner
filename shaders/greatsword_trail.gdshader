shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded;

// Vệt theo lưỡi kiếm thật: thân đen rách mép, viền đỏ, sống trắng nóng ở mũi.
// UV.x dọc vệt (0 cũ -> 1 mới), UV.y từ chuôi (0) ra mũi (1), COLOR.a độ mờ theo tuổi.
uniform vec3 core_color : source_color = vec3(0.012, 0.0, 0.016);
uniform vec3 edge_color : source_color = vec3(1.0, 0.07, 0.2);
uniform vec3 hot_color : source_color = vec3(1.0, 0.78, 0.74);
uniform float emission_boost : hint_range(0.5, 6.0) = 2.4;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float life = COLOR.a;
	float v = UV.y;
	float n = noise(vec2(UV.x * 16.0 - TIME * 8.0, v * 9.0));
	float keep = smoothstep(-0.12, 0.16, life - n * 0.5);  // rách dần khi già
	float tail = smoothstep(0.0, 0.3, UV.x);  // đuôi vệt thon lại
	float core = smoothstep(0.15, 0.55, v) * (1.0 - smoothstep(0.86, 0.92, v));
	float rim = smoothstep(0.68, 0.84, v) * (1.0 - smoothstep(0.9, 0.95, v));
	float edge = smoothstep(0.89, 0.93, v) * (1.0 - smoothstep(0.97, 1.0, v));
	float alpha = core * keep * tail * life * 0.85;
	float behind = 1.0 - 0.7 * smoothstep(0.7, 1.0, UV.x);  // ngay trên lưỡi thì dịu, không thành cục sáng
	vec3 glow = (edge_color * rim * 0.8 + hot_color * edge * (0.2 + 0.7 * life)) * emission_boost * keep * tail * life * behind;
	ALBEDO = core_color * alpha + glow;
	ALPHA = alpha;
}
