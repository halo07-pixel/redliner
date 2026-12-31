shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded;

// Cung chém lưỡi liềm. UV.x dọc cung, UV.y từ trong (0) ra ngoài (1):
// sợi khói đỏ -> viền đỏ trong -> lõi đen đặc -> sống lưỡi trắng nóng -> quầng đỏ.
// Lõi đen kẹp giữa hai đường sáng nên vẫn đọc được trên sàn đấu tối.
// progress 0..1 theo tuổi: đầu nét chạy hết cung ở ~1/6 đời, sau đó rách thành sợi rồi tắt.
uniform vec3 core_color : source_color = vec3(0.012, 0.0, 0.016);
uniform vec3 glow_color : source_color = vec3(1.0, 0.06, 0.18);
uniform vec3 hot_color : source_color = vec3(1.0, 0.82, 0.78);
uniform float glow_boost : hint_range(0.5, 8.0) = 3.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float flip : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 0.0;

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
	float u = mix(UV.x, 1.0 - UV.x, flip);
	float v = UV.y;
	float head = 0.55 + progress * 2.8;  // khung đầu đã có nửa cung, không bao giờ trống
	float drawn = 1.0 - smoothstep(head - 0.05, head, u);
	float fresh = exp(-max(head - u, 0.0) * 4.0);  // sát đầu nét
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	float n = noise(vec2(u * 12.0 + seed, v * 7.0 + TIME * 3.0));
	float streak = noise(vec2(u * 3.0 - TIME * 9.0 + seed, v * 26.0));
	float torn = smoothstep(-0.12, 0.12, fade - n * (1.0 - fade) * 1.4);
	float taper = smoothstep(0.0, 0.12, UV.x) * smoothstep(0.0, 0.12, 1.0 - UV.x);
	float ragged = (n - 0.5) * 0.12;  // mép trong lởm chởm
	float wisp = smoothstep(0.55, 0.9, streak) * smoothstep(0.0, 0.2, v) * (1.0 - smoothstep(0.28, 0.42, v));
	float inner = smoothstep(0.24, 0.33, v + ragged) * (1.0 - smoothstep(0.36, 0.46, v + ragged));
	float core = smoothstep(0.32, 0.44, v + ragged) * (1.0 - smoothstep(0.82, 0.87, v));
	float edge = smoothstep(0.81, 0.86, v) * (1.0 - smoothstep(0.9, 0.94, v));
	float halo = smoothstep(0.88, 0.92, v) * (1.0 - smoothstep(0.92, 1.0, v));
	float alpha = drawn * core * torn * taper * 0.96 * clamp(fade * 1.6, 0.0, 1.0);
	vec3 glow = glow_color * glow_boost * (inner * 0.7 + wisp * 0.55 + halo * 1.2) * torn
		+ hot_color * glow_boost * edge * (0.45 + 0.9 * fresh) * torn;
	ALBEDO = core_color * alpha + glow * drawn * taper * fade;
	ALPHA = alpha;
}
