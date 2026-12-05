shader_type spatial;
render_mode cull_back;

// Mặt sàn tối giản: màu nhạt dịu, ô caro rất nhẹ và đường lưới mờ.
// Vẽ hoàn toàn bằng shader (không texture) nên rất nhẹ; chi tiết tự nhạt dần ở xa.
uniform vec3 base_color : source_color = vec3(0.70, 0.76, 0.78);
uniform vec3 line_color : source_color = vec3(0.60, 0.67, 0.70);
uniform float cell_size = 2.0;
uniform float checker_strength : hint_range(0.0, 0.2) = 0.03;
uniform float line_strength : hint_range(0.0, 1.0) = 0.6;
uniform sampler2D normal_map : hint_normal, repeat_enable;
uniform float normal_scale : hint_range(0.0, 2.0) = 0.5;
uniform float normal_tiling = 0.15;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 coord = world_pos.xz / cell_size;
	vec2 w = max(fwidth(coord), vec2(0.0001));
	float fade = 1.0 - smoothstep(0.25, 0.5, max(w.x, w.y));

	vec2 g = abs(fract(coord - 0.5) - 0.5) / w;
	float line = (1.0 - min(min(g.x, g.y), 1.0)) * fade * line_strength;

	float checker = mod(floor(coord.x) + floor(coord.y), 2.0) * checker_strength * fade;

	vec3 color = base_color * (1.0 - checker);
	ALBEDO = mix(color, line_color, line);
	NORMAL_MAP = texture(normal_map, world_pos.xz * normal_tiling).rgb;
	NORMAL_MAP_DEPTH = normal_scale * fade;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
