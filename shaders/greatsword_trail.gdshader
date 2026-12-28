shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 core_color : source_color = vec3(1.0, 0.97, 0.90);
uniform vec3 body_color : source_color = vec3(0.95, 0.48, 0.16);
uniform vec3 edge_color : source_color = vec3(0.55, 0.12, 0.04);
uniform float emission_boost : hint_range(0.5, 4.0) = 1.65;

void fragment() {
	// COLOR.a mang độ mờ theo tuổi đoạn vệt (1 -> 0).
	float life = COLOR.a;
	// UV.y: 0.0 = gần chuôi, 0.7 = thân ngoài, 1.0 = mũi kiếm.
	float tip_band = smoothstep(0.55, 0.96, UV.y);
	float inner_fade = smoothstep(0.0, 0.35, UV.y);
	float edge_noise = 0.85 + 0.15 * sin(UV.x * 28.0 + TIME * 14.0);
	vec3 ramp = mix(edge_color, body_color, inner_fade);
	ramp = mix(ramp, core_color, tip_band * life);
	ALBEDO = ramp * mix(1.0, emission_boost, tip_band);
	ALPHA = life * inner_fade * edge_noise * 0.92;
}
