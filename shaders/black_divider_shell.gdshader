shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 core_color : source_color = vec3(0.015, 0.010, 0.025);
uniform vec3 rim_color : source_color = vec3(0.95, 0.10, 0.24);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float glow_boost : hint_range(0.5, 4.0) = 1.8;

float hash21(vec2 p) {
	p = fract(p * vec2(213.17, 541.89));
	p += dot(p, p + 31.7);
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
	float n = noise(vec2(UV.x * 7.0, UV.y * 16.0 - TIME * 8.0));
	// Chỉ rực đỏ ở mép ngoài lưỡi kiếm (UV.x gần 1.0) và viền Fresnel, lõi giữ đen đặc sắc nét
	float edge_band = smoothstep(0.68, 0.96, UV.x);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	float crackle = smoothstep(0.76, 0.94, n) * (0.4 + 0.6 * edge_band);
	float rim_factor = clamp(edge_band * 0.72 + fresnel * 0.55 + crackle * 0.65, 0.0, 1.0);

	float fade_base = smoothstep(0.0, 0.12, UV.y);
	float fade_tip = 1.0 - smoothstep(0.90, 1.0, UV.y);

	ALBEDO = mix(core_color, rim_color * glow_boost, rim_factor);
	ALPHA = intensity * fade_base * fade_tip * mix(0.86, 0.96, rim_factor);
}
