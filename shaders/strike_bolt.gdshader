shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"
// Lôi Đình (STRIKE): vẽ từng đoạn ống của tia sét. Tâm ống (nhìn thẳng vào mặt ống) nóng nhất, mép chuyển sang màu hệ;
// nhiễu chạy dọc tia theo độ cao thế giới tạo cảm giác điện giật, không nhấp nháy đồng loạt bằng sin.
// Dải nhiệt tối -> giữa -> lõi sáng suy ra từ MỘT màu hệ. `heat_scale` 1.0 cho lõi tia, thấp hơn cho quầng ngoài.

uniform vec4 tint : source_color = vec4(0.5, 0.7, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float heat_scale : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// Độ đậm lõi trắng so với màu hệ (giữ thấp để bloom Forward+ không cháy lóa).
uniform float core_mix : hint_range(0.0, 1.0) = 0.3;
uniform float crackle_speed = 26.0;
uniform float crackle_scale = 0.9;

varying float world_y;

vec3 heat_ramp(float h) {
	return fx_heat_ramp(h, tint.rgb, accent.rgb, core_mix, 0.2);
}

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float facing = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float center = pow(facing, 2.2);
	// Nhiễu chạy từ trên xuống theo thời gian; mỗi tia lệch theo seed.
	float crackle = fx_vnoise(vec2(world_y * crackle_scale - TIME * crackle_speed, seed * 3.0));
	float surge = 0.8 + 0.4 * fx_vnoise(vec2(TIME * 45.0, seed * 7.0));
	float h = clamp((center * 0.85 + crackle * 0.3) * heat_scale, 0.0, 1.0);
	float amount = (0.25 + center * 1.3) * (0.7 + 0.5 * crackle) * surge;
	ALBEDO = heat_ramp(h) * amount * intensity * fade;
	ALPHA = 1.0;
}
