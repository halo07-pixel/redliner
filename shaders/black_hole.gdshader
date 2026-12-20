shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"
// Hư Không Hố Đen (BLACK_HOLE): lõi đen do ElementalSpellFx giữ (cầu StandardMaterial3D tối), shader này vẽ phần SÁNG quanh lõi.
//   kind 0 = RIM : vành sáng Fresnel trên cầu lớn hơn lõi một chút (photon ring), nhiễu chập chờn.
//   kind 1 = DISC: đĩa bồi tụ trên quad nằm ngang qua tâm lõi; cánh xoắn ốc quay nhanh ở trong, chậm ở ngoài,
//                  mép trong (lip) nóng nhất dán sát lõi.
// Dải nhiệt tối -> giữa -> lõi sáng suy ra từ MỘT màu hệ. `pulse` (0..1) là xung mỗi nhịp sát thương (zone_ticked).

const int KIND_RIM = 0;
const int KIND_DISC = 1;

uniform int kind = 0;
uniform vec4 tint : source_color = vec4(0.55, 0.25, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.9, 0.7, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 0.0;
// Độ đậm lõi trắng so với màu hệ (giữ thấp để bloom Forward+ không cháy lóa).
uniform float core_mix : hint_range(0.0, 1.0) = 0.3;
// DISC: bán kính lõi tính theo nửa quad (0..1), để mép trong đĩa dán sát lõi đen.
uniform float inner_radius : hint_range(0.05, 0.6) = 0.21;
uniform float swirl = 3.2;
uniform float spin = 0.9;
uniform float arms = 3.0;

vec3 heat_ramp(float h) {
	return fx_heat_ramp(h, tint.rgb, accent.rgb, core_mix, 0.15);
}

void fragment() {
	vec3 col = vec3(0.0);
	if (kind == KIND_RIM) {
		float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.6);
		float n = fx_fbm(UV * vec2(10.0, 5.0) + vec2(TIME * 0.8, TIME * 0.5) + seed * 5.0);
		float facing = FRONT_FACING ? 1.0 : 0.4;
		float ring = fres * (0.7 + 0.6 * n) * facing;
		col = heat_ramp(0.35 + ring * 0.9 + pulse * 0.3) * ring * (1.0 + pulse * 0.8);
	} else {
		vec2 c = UV - vec2(0.5);
		float r = length(c) * 2.0;
		float ang = atan(c.y, c.x) / TAU;
		// Trong quay nhanh hơn ngoài (1 / (r + 0.25)); cánh xoắn theo bán kính.
		float flow = ang + r * swirl - TIME * spin / (r + 0.25);
		float arm = pow(0.5 + 0.5 * sin(flow * TAU * arms), 2.0);
		// Lấy mẫu nhiễu theo cos/sin của `flow` để không có đường nối ở góc 0.
		float n = fx_fbm(vec2(cos(flow * TAU), sin(flow * TAU)) * 1.6 + vec2(r * 4.0 - TIME * 0.5, seed * 3.0));
		float outer = 1.0 - smoothstep(0.55, 0.98, r);
		float edge_cut = 1.0 - smoothstep(0.97, 1.0, r);
		float inner_mask = smoothstep(inner_radius * 0.95, inner_radius * 1.25, r);
		float lip = exp(-pow((r - inner_radius * 1.18) / 0.045, 2.0));
		float body = arm * n * outer * (1.0 - r * 0.5);
		float h = clamp(lip * 0.9 + body * 0.9 + pulse * lip * 0.4, 0.0, 1.0);
		col = heat_ramp(h) * (lip * 1.6 * (1.0 + pulse) + body * 1.3) * inner_mask * edge_cut;
	}
	ALBEDO = col * intensity * fade;
	ALPHA = 1.0;
}
