shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Một lớp vòng phép: tô màu texture (R = nét sắc, G = quầng gần, B = quầng rộng) và cộng sáng.
// Mọi thông số được script spell_rig.gd điều khiển theo thời gian.

uniform sampler2D art : filter_linear, repeat_disable;
uniform vec4 tint : source_color = vec4(0.25, 1.0, 0.7, 1.0);
uniform vec4 accent : source_color = vec4(0.9, 1.0, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float glow_near = 0.09;
uniform float glow_far = 0.025;
// Nét sắc trắng nóng ở đường vẽ chính (giữ cạnh vòng rõ khi quầng đã giảm).
uniform float edge_hot = 0.34;
// Hiện dần: quét theo góc kết hợp lan từ tâm ra (0 = ẩn hết, 1 = hiện hết).
uniform float reveal : hint_range(0.0, 1.0) = 1.0;
// Tan dần thành hạt (0 = nguyên vẹn, 1 = biến mất).
uniform float dissolve : hint_range(0.0, 1.0) = 0.0;
// Vệt sáng quét quanh vòng (kiểu radar) và độ sáng của nó.
uniform float sweep_speed = 1.2;
uniform float sweep_strength = 0.8;
uniform float scan_strength = 0.12;
uniform float seed = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x) / TAU + 0.5;
	vec3 t = texture(art, UV).rgb;
	float sharp = pow(clamp(t.r * 1.45, 0.0, 1.0), 0.85);
	float line = sharp + t.g * glow_near + t.b * glow_far;

	// hiện dần
	float coord = ang * 0.65 + r * 0.35;
	float shown = 1.0 - smoothstep(reveal - 0.05, reveal + 0.001, coord);
	float edge = smoothstep(0.0, 0.07, reveal - coord) ;
	edge = 1.0 - edge; // gần mép đang hiện thì sáng hơn
	edge *= step(coord, reveal) * step(0.001, reveal) * (1.0 - step(0.999, reveal));
	if (reveal >= 0.999) {
		shown = 1.0;
	}

	// tan dần: nhiễu theo ô, mép tan phát sáng
	vec2 cell = floor(UV * 90.0) + seed;
	float n = hash21(cell);
	float keep = smoothstep(dissolve, dissolve + 0.12, n * 0.9 + 0.1 * (1.0 - r));
	float burn = (1.0 - smoothstep(0.0, 0.1, n * 0.9 + 0.1 * (1.0 - r) - dissolve)) * step(0.001, dissolve);
	keep = dissolve <= 0.001 ? 1.0 : keep;

	// vệt quét quanh vòng
	float sweep = pow(max(0.0, cos((ang - fract(TIME * sweep_speed + seed * 0.37)) * TAU)), 10.0);
	// vạch quét ngang rất nhẹ (cảm giác hình chiếu)
	float scan = 1.0 - scan_strength * (0.5 + 0.5 * sin(UV.y * 240.0 + TIME * 6.0));
	// mờ dần sát mép ảnh
	float rim = 1.0 - smoothstep(0.96, 1.0, r);

	vec3 base = mix(tint.rgb, accent.rgb, clamp(sharp * 0.65, 0.0, 1.0));
	vec3 col = base * line * (1.0 + sweep * sweep_strength * 2.0);
	col += accent.rgb * (edge * sharp * 2.5 + burn * sharp * 2.0 + sharp * edge_hot);
	col *= intensity * shown * keep * scan * rim;
	ALBEDO = col;
	ALPHA = 1.0;
}
