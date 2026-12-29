shader_type spatial;
render_mode cull_back, unshaded;

// Lớp phủ Hắc Ám & Mạch Anti-Magic bò dọc cánh tay phải Asta.
uniform vec3 core_color : source_color = vec3(0.014, 0.009, 0.024);
uniform vec3 vein_color : source_color = vec3(0.95, 0.07, 0.21);
uniform float creep : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
uniform float inflate : hint_range(0.0, 0.03) = 0.0045;
uniform float phase_offset = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(11.3, 7.1);
		a *= 0.48;
	}
	return v;
}

void vertex() {
	VERTEX += NORMAL * inflate;
}

void fragment() {
	float n = fbm(vec2(UV.x * 5.0 + TIME * 0.6 + phase_offset, UV.y * 6.0 - TIME * 1.4));
	float mask = smoothstep(0.0, 0.28, creep * 1.32 - n * 0.44);
	ALPHA = mask;
	ALPHA_SCISSOR_THRESHOLD = 0.34;

	float border = 1.0 - smoothstep(0.34, 0.58, mask);
	float v_noise = noise(vec2(UV.x * 9.0 + n * 2.4, UV.y * 12.0 - TIME * 2.8 + phase_offset));
	float vein_ridge = pow(1.0 - abs(v_noise * 2.0 - 1.0), 5.0);
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);

	float beat = 0.85 + 0.35 * sin(TIME * 9.0 + phase_offset) + pulse * 0.55;
	float glow_factor = clamp(vein_ridge * 1.35 + border * 1.5 + fresnel * 0.65, 0.0, 1.6);

	ALBEDO = mix(core_color, vein_color * (1.25 + beat * 0.45), clamp(glow_factor * 0.72, 0.0, 1.0));
}
