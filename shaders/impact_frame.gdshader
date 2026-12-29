shader_type canvas_item;
// Hiệu ứng Impact Frame toàn màn hình (kiểu anime/manga trong 1.mp4):
// Đẩy độ tương phản đen-trắng gắt + đường nét biên + tia tốc độ hướng tâm tụ về `impact_uv`,
// hỗ trợ 2 pha đảo cực (`invert = 0.0` nền trắng mực đen, `invert = 1.0` nền đen nét trắng)
// và tách kênh màu chromatic nhẹ ở rìa khi thoát impact.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform float invert : hint_range(0.0, 1.0) = 0.0;
uniform float chroma : hint_range(0.0, 0.03) = 0.0;
uniform vec2 impact_uv = vec2(0.5, 0.5);
uniform float threshold : hint_range(0.1, 0.9) = 0.42;
uniform float seed = 1.0;
uniform vec3 tint_color : source_color = vec3(0.92, 0.07, 0.18);
uniform float tint_mix : hint_range(0.0, 1.0) = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 vignette_color : source_color = vec3(0.45, 0.02, 0.08);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 to_uv = UV - impact_uv;
	float dist = length(to_uv);
	vec2 dir = dist > 0.0001 ? to_uv / dist : vec2(1.0, 0.0);
	float vig_r = smoothstep(0.30, 0.92, length(UV - vec2(0.5)) * 1.414);
	float vig_alpha = clamp(vig_r * vignette_strength, 0.0, 1.0);

	if (strength <= 0.001 && chroma <= 0.0002) {
		COLOR = vec4(vignette_color, vig_alpha * 0.62);
	} else {
		vec3 col;
		col.r = texture(screen_tex, SCREEN_UV + dir * chroma * dist).r;
		col.g = texture(screen_tex, SCREEN_UV).g;
		col.b = texture(screen_tex, SCREEN_UV - dir * chroma * dist).b;
		vec3 base_col = mix(col, vignette_color, vig_alpha * 0.62);

		if (strength <= 0.001) {
			COLOR = vec4(base_col, 1.0);
		} else {
			float lum = dot(col, vec3(0.299, 0.587, 0.114));
			float n1 = dot(texture(screen_tex, SCREEN_UV + vec2(SCREEN_PIXEL_SIZE.x * 2.0, 0.0)).rgb, vec3(0.333));
			float n2 = dot(texture(screen_tex, SCREEN_UV + vec2(0.0, SCREEN_PIXEL_SIZE.y * 2.0)).rgb, vec3(0.333));
			float edge = clamp(abs(lum - n1) + abs(lum - n2), 0.0, 1.0) * 3.2;
			float bw = step(threshold, lum + edge * 0.25);

			// Tia tốc độ hướng tâm & hạt mực nổ tụ về tâm va chạm
			float ang = atan(to_uv.y, to_uv.x);
			float streak_bin = floor(ang * 44.0 + seed * 3.1);
			float streak_noise = hash12(vec2(streak_bin, seed));
			float stipple = hash12(floor(UV * 260.0) + vec2(seed * 7.0));
			float radial_mask = smoothstep(0.07, 0.68, dist);
			float core_glow = 1.0 - smoothstep(0.02, 0.14, dist);

			float speed_line = step(0.75, streak_noise) * radial_mask;
			float ink_dots = step(0.72 + (1.0 - radial_mask) * 0.22, stipple) * radial_mask;
			float ink = clamp(bw * (1.0 - speed_line * 0.88) * (1.0 - ink_dots * 0.65) + core_glow, 0.0, 1.0);
			ink = mix(ink, 1.0 - ink, invert);

			float crimson_band = clamp(edge * 0.60 + speed_line * 0.90, 0.0, 1.0) * (1.0 - core_glow * 0.65);
			vec3 anime_col = mix(vec3(ink), tint_color, crimson_band * tint_mix);
			vec3 final_rgb = mix(base_col, anime_col, strength);
			COLOR = vec4(final_rgb, 1.0);
		}
	}
}
