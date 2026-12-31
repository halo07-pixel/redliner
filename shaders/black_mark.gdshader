shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded;

// Vết Phán Quyết bám trên thân: lõi đen lởm chởm, viền đỏ thở theo nhịp. heat = 1: trắng nóng (vừa cắt / sắp nổ).
uniform vec3 glow_color : source_color = vec3(1.0, 0.05, 0.16);
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_mul : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 41.3);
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
	float along = pow(max(sin(UV.x * PI), 0.0), 0.8);
	float jag = (noise(vec2(UV.x * 13.0 + seed, floor(TIME * 12.0) * 0.37)) - 0.5) * 0.22;
	float d = abs(UV.y - 0.5 + jag * along) * 2.0 / max(along, 0.001);
	float mask = step(0.001, along) * alpha_mul;
	float core = 1.0 - smoothstep(0.2, 0.3, d);
	float rim = smoothstep(0.2, 0.3, d) * (1.0 - smoothstep(0.38, 0.55, d));
	float halo = pow(max(1.0 - d, 0.0), 2.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 8.0 + seed);
	vec3 glow = glow_color * (rim * 3.4 * pulse + halo * 0.7) + vec3(1.0, 0.82, 0.78) * heat * (core * 3.2 + rim * 1.5);
	ALBEDO = glow * mask;
	ALPHA = core * (1.0 - heat) * 0.97 * mask;
}
