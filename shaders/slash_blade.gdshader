shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Nguyệt Ảnh Kiếm Khí (SLASH): lưỡi liềm có mép trước sắc nóng, thân đổi màu dần, đuôi tan thành nhiễu.
// UV do ElementalFxMaterials.make_crescent_mesh cấp: x dọc lưỡi (0..1), y = 0 mép trước, 1 mép sau.
// Dải nhiệt tối -> giữa -> lõi sáng suy ra từ MỘT màu hệ (tint/accent của SpellSkill).
// `heat_scale` 1.0 cho lưỡi chính (tới lõi sáng), nhỏ hơn cho quầng ngoài (chỉ tối -> giữa).

uniform vec4 tint : source_color = vec4(0.45, 0.92, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.95, 1.0, 1.0, 1.0);
// Tuổi đời 0..1: đuôi tan dần theo giá trị này.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float heat_scale : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// Độ đậm lõi trắng so với màu hệ (giữ thấp để bloom Forward+ không cháy lóa).
uniform float core_mix : hint_range(0.0, 1.0) = 0.35;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s / 0.875;
}

// h: 0 = tối, 0.5 = màu hệ, 1 = lõi sáng.
vec3 heat_ramp(float h) {
	vec3 dark = tint.rgb * 0.2;
	vec3 mid = tint.rgb;
	vec3 core = mix(accent.rgb, vec3(1.0), core_mix);
	h = clamp(h, 0.0, 1.0);
	return h < 0.5 ? mix(dark, mid, h * 2.0) : mix(mid, core, (h - 0.5) * 2.0);
}

void fragment() {
	float u = UV.x * 2.0 - 1.0;
	float v = UV.y;
	// Mép trước nóng nhất, nóng dần phai về phía sau.
	float edge = pow(1.0 - v, 5.0);
	float body = 0.3 + 0.7 * pow(1.0 - v, 1.3);
	// Vệt xước dọc theo hướng bay: nhiễu kéo dài theo v, thưa theo u.
	float streak = fbm(vec2(u * 9.0 + seed * 3.0, v * 2.2 - TIME * 3.0));
	// Đuôi tan: ngưỡng tăng theo tuổi đời, mép sau tan trước.
	float dissolve_t = progress * 0.6;
	float keep = smoothstep(dissolve_t, dissolve_t + 0.18, streak * 0.5 + (1.0 - v) * 0.5 + 0.2);
	// Hai đầu lưỡi thon nhọn.
	float tip = 1.0 - smoothstep(0.55, 1.0, abs(u));
	float h = clamp((edge * 0.85 + body * 0.4 + streak * 0.2) * heat_scale, 0.0, 1.0);
	float amount = (edge * 1.4 + body * 0.95) * keep * (0.5 + 0.5 * tip);
	ALBEDO = heat_ramp(h) * amount * intensity * fade;
	ALPHA = 1.0;
}
