shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 core_color : source_color = vec3(0.02, 0.015, 0.03);
uniform vec3 body_color : source_color = vec3(0.32, 0.03, 0.08);
uniform vec3 edge_color : source_color = vec3(0.95, 0.11, 0.25);
uniform float emission_boost : hint_range(0.5, 4.0) = 2.0;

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
	// COLOR.a mang độ mờ theo tuổi đoạn vệt (1 -> 0).
	float life = COLOR.a;
	// UV.y: 0.0 = gần chuôi, 0.7 = lõi đen đặc, 1.0 = viền lưỡi rực đỏ.
	float inner_fade = smoothstep(0.0, 0.24, UV.y);
	float rim_band = smoothstep(0.68, 0.96, UV.y);
	float streak_n = noise(vec2(UV.x * 18.0 - TIME * 9.0, UV.y * 8.0));
	float jagged = smoothstep(0.28, 0.86, streak_n);

	vec3 dark_body = mix(core_color, body_color, smoothstep(0.35, 0.78, UV.y) * jagged);
	vec3 col = mix(dark_body, edge_color * emission_boost, rim_band * (0.65 + 0.35 * life));
	ALBEDO = col;
	ALPHA = life * inner_fade * clamp(0.58 + 0.36 * jagged + 0.30 * rim_band, 0.0, 0.94);
}
