shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
// Viền hư không quanh thân Boss hợp thể: sáng ở mép, gợn chạy lên.

uniform vec3 rim_color : source_color = vec3(0.72, 0.3, 1.0);
uniform float power = 2.4;
uniform float strength = 1.6;

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), power);
	float ripple = 0.75 + 0.25 * sin(height * 9.0 - TIME * 4.0);
	ALBEDO = rim_color * edge * ripple * strength;
}
