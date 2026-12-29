shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Cánh lửa hắc ám lỏng (3 lớp FBM + sóng đỉnh động) của Black Asta: lõi đen sâu hút sáng, viền đỏ rực liếm dọc đỉnh lông cánh.
uniform vec3 core_color : source_color = vec3(0.010, 0.008, 0.018);
uniform vec3 mid_color : source_color = vec3(0.24, 0.02, 0.06);
uniform vec3 vein_color : source_color = vec3(0.96, 0.09, 0.22);
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float wave_amp : hint_range(0.0, 0.35) = 0.13;

float hash21(vec2 p) {
	p = fract(p * vec2(191.3, 337.7));
	p += dot(p, p + 29.1);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = p * 2.13 + vec2(17.1, 9.7);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	float tip_mask = UV.x * UV.x * strength;
	float wave = sin(UV.x * 7.5 - TIME * 7.8 + UV.y * 5.0) * 0.65 + cos(UV.x * 12.0 - TIME * 11.2) * 0.35;
	VERTEX.z += wave * wave_amp * tip_mask;
	VERTEX.y += cos(UV.x * 6.0 - TIME * 6.5 + UV.y * 4.0) * (wave_amp * 0.55) * tip_mask;
}

void fragment() {
	vec2 flow = vec2(UV.x * 4.2 - TIME * 3.8, UV.y * 4.6 - sin(TIME * 1.8) * 0.35);
	float warp_x = fbm(flow);
	float warp_y = fbm(flow + vec2(5.2, 1.3));
	float flame_n = fbm(flow + vec2(warp_x, warp_y) * 0.55);

	float span_mask = smoothstep(0.0, 0.24, 1.0 - abs(UV.y * 2.0 - 1.0));
	float root_mask = smoothstep(0.0, 0.10, UV.x);
	float tip_dissolve = smoothstep(0.14, 0.66, flame_n + (1.0 - UV.x) * 0.52) * (1.0 - smoothstep(0.80, 1.0, UV.x));
	float body = clamp(span_mask * root_mask * tip_dissolve * 1.25, 0.0, 1.0);

	// Lõi đen hút sáng ở giữa dải lửa; mép ngọn lửa & rìa tan cháy đỏ thẫm
	float rim_band = smoothstep(0.56, 0.88, flame_n) + (1.0 - span_mask) * 0.65 + smoothstep(0.60, 0.94, UV.x);
	rim_band = clamp(rim_band, 0.0, 1.0);
	float core_dark = smoothstep(0.28, 0.65, span_mask) * (1.0 - smoothstep(0.45, 0.92, UV.x));

	vec3 col = mix(core_color, mid_color, clamp(rim_band * 0.75, 0.0, 1.0));
	col = mix(col, vein_color * 1.45, smoothstep(0.42, 0.95, rim_band) * (1.0 - core_dark * 0.55));
	ALBEDO = col;
	ALPHA = strength * body * mix(0.86, 0.98, rim_band);
}
