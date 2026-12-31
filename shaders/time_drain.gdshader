shader_type canvas_item;

// Né hoàn hảo: cả thế giới mất màu, chỉ còn sắc đỏ; viền màn tối đỏ.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;
	float grey = dot(col, vec3(0.299, 0.587, 0.114));
	float red = clamp((col.r - max(col.g, col.b)) * 3.0, 0.0, 1.0);
	vec3 drained = mix(vec3(grey) * vec3(0.9, 0.94, 1.06), col * vec3(1.15, 0.85, 0.85), red);
	drained = (drained - 0.5) * 1.12 + 0.5;
	float edge = smoothstep(0.32, 0.75, length(UV - vec2(0.5)));
	drained = mix(drained, drained * vec3(0.55, 0.06, 0.05), edge * 0.85);
	COLOR = vec4(mix(col, clamp(drained, 0.0, 1.0), amount), 1.0);
}
