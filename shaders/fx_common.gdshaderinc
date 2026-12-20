// Hàm dùng chung cho shader VFX phép (nova_blast, slash_blade, ...).
// Dùng: #include "res://shaders/fx_common.gdshaderinc" ở đầu shader, sau render_mode.
// Dải nhiệt tối -> giữa -> lõi sáng được suy ra từ MỘT màu hệ (tint, accent của SpellSkill).

float fx_hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float fx_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fx_hash21(i), fx_hash21(i + vec2(1.0, 0.0)), f.x),
			mix(fx_hash21(i + vec2(0.0, 1.0)), fx_hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 3 tầng nhiễu giá trị, chuẩn hóa về 0..1.
float fx_fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * fx_vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s / 0.875;
}

// h: 0 = tối (tint * dark_scale), 0.5 = màu hệ, 1 = lõi sáng (accent trộn trắng theo core_mix).
vec3 fx_heat_ramp(float h, vec3 tint, vec3 accent, float core_mix, float dark_scale) {
	vec3 dark = tint * dark_scale;
	vec3 core = mix(accent, vec3(1.0), core_mix);
	h = clamp(h, 0.0, 1.0);
	return h < 0.5 ? mix(dark, tint, h * 2.0) : mix(tint, core, (h - 0.5) * 2.0);
}
