shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Một vòng phép trên trời (Vạn Pháp Trận) hoặc một tầng của kết giới: tô màu texture (R sắc, G quầng gần, B quầng rộng).
// Từng vòng có thông số riêng (instance uniform) nên dùng chung một material cho cả đàn.

uniform sampler2D art : filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(0.45, 0.8, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.95, 1.0, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float glow_near = 0.28;
uniform float glow_far = 0.14;
// Vệt sáng quét quanh vòng.
uniform float sweep_strength = 0.7;

// 0 = ẩn, 1 = hiện đủ (mọc dần: quét theo góc kèm lan từ tâm).
instance uniform float reveal : hint_range(0.0, 1.0) = 1.0;
// Chớp sáng khi vòng bắn hoặc bị đánh.
instance uniform float flash : hint_range(0.0, 2.0) = 0.0;
// Góc quay (radian) của hoa văn, script cập nhật mỗi khung.
instance uniform float spin = 0.0;
instance uniform float seed = 0.0;

void fragment() {
	vec2 c = UV - vec2(0.5);
	float cs = cos(spin);
	float sn = sin(spin);
	vec2 q = vec2(c.x * cs - c.y * sn, c.x * sn + c.y * cs) + vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x) / TAU + 0.5;
	vec3 t = texture(art, q).rgb;
	float line = t.r + t.g * glow_near + t.b * glow_far;

	float coord = ang * 0.6 + r * 0.4;
	float shown = reveal >= 0.999 ? 1.0 : 1.0 - smoothstep(reveal - 0.06, reveal, coord);
	float front = reveal >= 0.999 || reveal <= 0.001 ? 0.0 : (1.0 - smoothstep(0.0, 0.08, reveal - coord)) * step(coord, reveal);

	float sweep = pow(max(0.0, cos((ang - fract(TIME * 0.35 + seed)) * TAU)), 12.0);
	float rim = 1.0 - smoothstep(0.95, 1.0, r);
	vec3 base = mix(tint.rgb, accent.rgb, clamp(t.r * 0.6, 0.0, 1.0));
	vec3 col = base * line * (1.0 + sweep * sweep_strength * 2.0);
	col += accent.rgb * (front * t.r * 2.5 + t.r * (0.3 + flash * 1.4)) ;
	col += tint.rgb * flash * 0.25 * line;
	ALBEDO = col * intensity * shown * rim;
	ALPHA = 1.0;
}
