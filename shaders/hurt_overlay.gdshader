shader_type canvas_item;
// Viền đỏ khi bị đánh: `edge` là độ đậm quanh mép màn hình, `dir_strength` là vệt cung chỉ hướng đòn tới.
// Góc 0 = phía trước (mép trên), PI = sau lưng (mép dưới), dương = bên phải.

uniform vec4 tint : source_color = vec4(0.85, 0.04, 0.02, 1.0);
uniform float edge : hint_range(0.0, 1.0) = 0.0;
uniform float dir_strength : hint_range(0.0, 1.0) = 0.0;
uniform float dir_angle = 0.0;
uniform float dir_half_width = 0.45; // rad

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float vignette = smoothstep(0.55, 1.35, length(p)) * edge;
	float angle = atan(p.x, -p.y);
	float diff = abs(atan(sin(angle - dir_angle), cos(angle - dir_angle)));
	float ring = smoothstep(0.52, 0.64, length(p)) * (1.0 - smoothstep(0.74, 0.86, length(p)));
	float arc = ring * (1.0 - smoothstep(dir_half_width * 0.5, dir_half_width, diff)) * dir_strength;
	COLOR = vec4(tint.rgb, clamp(max(vignette, arc), 0.0, 1.0));
}
