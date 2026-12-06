shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Vệt vung gậy: một vòng cung sáng quét quanh mặt phẳng ngang, đầu sáng, đuôi mờ dần.
// `progress` (0..1) do PlayerCombat cập nhật mỗi khung vật lý; không phụ thuộc hướng UV.
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Mỗi đòn PlayerCombat đặt lại màu, chiều quét (flip 0/1) và độ dài đuôi (trail, lớn = đuôi ngắn).
instance uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.45);
instance uniform float flip : hint_range(0.0, 1.0) = 0.0;
instance uniform float trail = 4.5;
uniform float intensity = 2.2;
varying float top;

void vertex() {
	top = abs(NORMAL.y);
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	float ang = atan(p.y, p.x) / TAU + 0.5;
	ang = mix(ang, 1.0 - ang, flip);
	float ring = smoothstep(0.35, 0.6, r) * (1.0 - smoothstep(0.85, 1.0, r));
	float d = fract(progress * 1.0 - ang);
	float arc = exp(-d * trail) * step(ang, progress + 0.001);
	float head = smoothstep(0.0, 0.06, d) ;
	float fade = 1.0 - smoothstep(0.7, 1.0, progress);
	float a = ring * arc * head * fade * top;
	// đầu vệt trắng nóng, đuôi giữ màu của đòn
	float hot = exp(-d * 18.0);
	ALBEDO = mix(tint, vec3(1.0), hot * 0.7) * intensity * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
