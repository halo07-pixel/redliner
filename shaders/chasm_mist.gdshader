shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 mist_color : source_color = vec3(0.32, 0.42, 0.60);
uniform vec2 center_xz = vec2(0.0, -6.0);
uniform float inner_radius = 51.0;
uniform float outer_radius = 280.0;
uniform float density : hint_range(0.0, 1.0) = 0.55;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 rel = v_world_pos.xz - center_xz;
	float d = length(rel);
	float inner_fade = smoothstep(inner_radius, inner_radius + 18.0, d);
	float outer_fade = 1.0 - smoothstep(outer_radius * 0.62, outer_radius, d);
	float w1 = sin(v_world_pos.x * 0.045 + TIME * 0.12) * cos(v_world_pos.z * 0.040 - TIME * 0.09);
	float w2 = sin((v_world_pos.x + v_world_pos.z) * 0.025 - TIME * 0.07);
	float swirl = clamp(0.62 + 0.25 * w1 + 0.15 * w2, 0.2, 1.0);
	ALBEDO = mist_color * (0.85 + 0.25 * swirl);
	ALPHA = clamp(inner_fade * outer_fade * swirl * density, 0.0, 0.85);
}
