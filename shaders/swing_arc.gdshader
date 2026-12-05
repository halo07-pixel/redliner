shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Vệt vung gậy: một vòng cung sáng quét quanh mặt phẳng ngang, đầu sáng, đuôi mờ dần.
// `progress` (0..1) do PlayerCombat cập nhật mỗi khung vật lý; không phụ thuộc hướng UV.
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.45);
uniform float intensity = 2.2;
varying float top;

void vertex() {
	top = abs(NORMAL.y);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	float ang = atan(p.y, p.x) / TAU + 0.5;
	float ring = smoothstep(0.35, 0.6, r) * (1.0 - smoothstep(0.85, 1.0, r));
	float d = fract(progress * 1.0 - ang);
	float arc = exp(-d * 4.5) * step(ang, progress + 0.001) ;
	float head = smoothstep(0.0, 0.06, d) ;
	float fade = 1.0 - smoothstep(0.7, 1.0, progress);
	float a = ring * arc * head * fade * top;
	ALBEDO = tint * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
