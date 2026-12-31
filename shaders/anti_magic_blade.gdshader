shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.20, 0.21, 0.24);
uniform vec3 edge_tint : source_color = vec3(0.58, 0.60, 0.66);
uniform vec3 void_color : source_color = vec3(0.02, 0.015, 0.03);
uniform vec3 crimson_color : source_color = vec3(0.92, 0.10, 0.22);
uniform float is_edge : hint_range(0.0, 1.0) = 0.0;
uniform float anti_magic_ratio : hint_range(0.0, 1.0) = 0.0;
uniform float divider_boost : hint_range(0.0, 1.0) = 0.0;
uniform float swing_glow : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float grit = noise2d(uv * vec2(16.0, 40.0));
	float scratch = noise2d(vec2(uv.x * 6.0, uv.y * 78.0));

	vec3 steel = mix(base_color, edge_tint, is_edge);
	steel *= 0.88 + 0.22 * grit;
	steel = mix(steel, steel * 1.32, smoothstep(0.72, 0.92, scratch) * is_edge);

	// Mạch Anti-Magic chỉ bò lên khi anti_magic_ratio > 0.15 (Nộ hoặc tụ lực)
	float active_am = smoothstep(0.15, 1.0, anti_magic_ratio);
	float reach = smoothstep(uv.y - 0.14, uv.y + 0.04, active_am * 1.15);
	float vein_wave = sin(uv.y * 24.0 - TIME * 4.8 + noise2d(uv * 9.0) * 4.5);
	float vein_mask = smoothstep(0.84, 0.98, abs(vein_wave)) * reach;
	float dark_creep = reach * (0.35 * active_am + 0.55 * divider_boost);

	vec3 dark_steel = mix(steel, void_color, clamp(dark_creep, 0.0, 0.88));
	ALBEDO = dark_steel;
	METALLIC = mix(0.78, 0.92, is_edge) * (1.0 - dark_creep * 0.40);
	ROUGHNESS = clamp(mix(0.46, 0.24, is_edge) + (grit - 0.5) * 0.12, 0.18, 0.75);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	float edge_rim = fresnel * (0.25 * active_am + 0.75 * divider_boost) * (0.5 + 0.5 * is_edge);
	float vein_glow = vein_mask * (0.45 * active_am + 1.10 * divider_boost);
	float swing = swing_glow * (0.75 * is_edge + 0.35 * fresnel);  // lưỡi ửng đỏ lúc vung
	EMISSION = crimson_color * (edge_rim + vein_glow + swing) + edge_tint * (fresnel * 0.16 + 0.025 * is_edge);
}
