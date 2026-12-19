shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Hỏa Ngục Bùng Nổ (NOVA): ba lớp dùng chung một dải nhiệt tối -> giữa -> lõi sáng suy ra từ MỘT màu hệ.
//   kind 0 = SHOCK: vành xung kích giãn trên quad nằm ngang (cạnh trước sắc, phía sau tan dần).
//   kind 1 = FLAME: lửa cuộn trên mặt đất (quad nằm ngang), nhiễu cuộn ra ngoài, mép than hồng.
//   kind 2 = DOME : cầu lửa bùng ban đầu (SphereMesh), viền Fresnel nóng + nhiễu bề mặt.
// Mọi thông số do ElementalSpellFx điều khiển theo thời gian; pha nhấp nháy theo seed, không dùng random.

const int KIND_SHOCK = 0;
const int KIND_FLAME = 1;
const int KIND_DOME = 2;

uniform int kind = 0;
uniform vec4 tint : source_color = vec4(1.0, 0.38, 0.1, 1.0);
uniform vec4 accent : source_color = vec4(1.0, 0.88, 0.45, 1.0);
// SHOCK: bán kính vành (0..1 theo nửa quad). FLAME/DOME: không dùng.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity = 1.0;
// Độ tàn dần chung (1 = còn nguyên, 0 = tắt hẳn); tách khỏi intensity để than hồng tắt sau cùng.
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// Độ đậm lõi trắng nóng so với màu hệ (giữ thấp để bloom Forward+ không cháy lóa).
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
	vec3 dark = tint.rgb * 0.22;
	vec3 mid = tint.rgb;
	vec3 core = mix(accent.rgb, vec3(1.0), core_mix);
	h = clamp(h, 0.0, 1.0);
	return h < 0.5 ? mix(dark, mid, h * 2.0) : mix(mid, core, (h - 0.5) * 2.0);
}

void fragment() {
	vec3 col = vec3(0.0);
	if (kind == KIND_SHOCK) {
		vec2 c = UV - vec2(0.5);
		float r = length(c) * 2.0;
		float ang = atan(c.y, c.x) / TAU + 0.5;
		// Mép vành lởm chởm theo góc, không tròn tuyệt đối.
		float wobble = (fbm(vec2(ang * 14.0, seed * 3.1)) - 0.5) * 0.06 * (1.0 - progress);
		float ring_r = progress + wobble;
		float width = mix(0.11, 0.045, progress);
		float behind = ring_r - r;
		float front = smoothstep(0.0, 0.018, behind);
		float trail = exp(-max(behind, 0.0) / width) * front;
		float edge = exp(-pow(behind / 0.022, 2.0)) * step(-0.02, behind);
		float h = clamp(trail * 0.55 + edge * 0.9, 0.0, 1.0);
		float outer = 1.0 - smoothstep(0.96, 1.0, r);
		col = heat_ramp(h) * (trail * 0.7 + edge * 1.5) * outer;
	} else if (kind == KIND_FLAME) {
		vec2 c = UV - vec2(0.5);
		float r = length(c) * 2.0;
		float ang = atan(c.y, c.x) / TAU + 0.5;
		// Nhiễu cuộn ra ngoài theo bán kính, xoay chậm theo góc.
		float n = fbm(vec2(ang * 7.0 + TIME * 0.15, r * 4.5 - TIME * 1.4) + seed * 5.0);
		float body = 1.0 - smoothstep(0.55, 0.98, r);
		float flame = smoothstep(0.52, 0.86, n * body * 1.35 + (1.0 - r) * 0.12);
		float ember_ring = exp(-pow((r - 0.88) / 0.05, 2.0)) * (0.5 + 0.5 * n);
		float h = clamp(n * 0.55 + (1.0 - r) * 0.45, 0.0, 1.0);
		col = heat_ramp(h) * flame + heat_ramp(0.55) * ember_ring * 0.8;
		col *= 1.0 - smoothstep(0.97, 1.0, r);
	} else {
		float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.2);
		float n = fbm(UV * vec2(8.0, 4.0) + vec2(TIME * 0.6, -TIME * 1.1) + seed * 5.0);
		float h = clamp(fres * 0.75 + n * 0.45, 0.0, 1.0);
		float facing = FRONT_FACING ? 1.0 : 0.45;
		col = heat_ramp(h) * (0.28 + fres * 1.1 + n * 0.3) * facing;
	}
	ALBEDO = col * intensity * fade;
	ALPHA = 1.0;
}
