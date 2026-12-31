// Bụi cát mềm cho hạt: quad billboard, viền nhiễu kiểu khói, sáng trên tối dưới, hòa vào sàn theo độ sâu.
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.5, 0.45, 0.4, 0.5);
uniform float fade_distance = 0.35; // m: độ sâu chuyển tiếp khi hạt cắt sàn
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying flat float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	seed = float(INSTANCE_ID) * 7.31;
	mat4 look = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 size = mat4(
			vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
			vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0),
			vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * look * size;
}

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float n = noise(UV * 4.0 + seed) * 0.65 + noise(UV * 9.0 - seed) * 0.35;
	float body = smoothstep(1.0, 0.15, r + (n - 0.5) * 0.8);

	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float soft = clamp((VERTEX.z - scene.z / scene.w) / fade_distance, 0.0, 1.0);

	ALBEDO = tint.rgb * COLOR.rgb * mix(1.25, 0.55, UV.y) * (0.8 + 0.4 * n);
	ALPHA = tint.a * COLOR.a * body * soft;
}
