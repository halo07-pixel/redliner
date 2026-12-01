shader_type spatial;
render_mode cull_back;

uniform vec3 base_color : source_color = vec3(0.30, 0.32, 0.34);
uniform vec3 line_color : source_color = vec3(0.52, 0.55, 0.58);
uniform float cell_size = 2.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 coord = world_pos.xz / cell_size;
	vec2 w = max(fwidth(coord), vec2(0.0001));
	vec2 g = abs(fract(coord - 0.5) - 0.5) / w;
	float line = 1.0 - min(min(g.x, g.y), 1.0);
	// Mờ dần lưới ở xa để tránh nhiễu hạt (moire)
	line *= 1.0 - smoothstep(0.35, 0.5, max(w.x, w.y));
	ALBEDO = mix(base_color, line_color, line);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
