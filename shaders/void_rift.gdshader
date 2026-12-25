shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Khe nứt hư không trên sàn: vài nhánh nứt ngoằn ngoèo từ tâm, lõi trắng, mép tím.

uniform vec3 edge_color : source_color = vec3(0.55, 0.15, 1.0);
uniform vec3 core_color : source_color = vec3(0.95, 0.85, 1.0);
uniform float power = 0.0; // 0..1: sáng dần khi sắp nổ
uniform float alpha = 1.0;

float noise(float x) {
	float i = floor(x);
	return mix(fract(sin(i * 91.7) * 437.5), fract(sin((i + 1.0) * 91.7) * 437.5), fract(x));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) / TAU + 0.5;
	float wobble = (noise(r * 9.0) - 0.5) * 0.09 + (noise(r * 23.0) - 0.5) * 0.04;
	float branch = abs(fract((a + wobble) * 5.0) - 0.5) / 5.0 * TAU * r;
	float width = 0.055 * (1.0 - r) + 0.008;
	float core = 1.0 - smoothstep(width * 0.3, width, branch);
	float glow = 1.0 - smoothstep(width, width * 4.0, branch);
	float fade = 1.0 - smoothstep(0.75, 1.0, r);
	float pulse = 0.85 + 0.15 * sin(TIME * (5.0 + 10.0 * power));
	ALBEDO = mix(edge_color, core_color, core) * (1.0 + 1.6 * power) * pulse;
	ALPHA = clamp(core + glow * 0.45, 0.0, 1.0) * fade * alpha * (0.55 + 0.45 * power);
}
