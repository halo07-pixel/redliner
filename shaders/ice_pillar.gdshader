shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled;
#include "res://shaders/fx_common.gdshaderinc"
// Cột băng của Đóng Băng Ngục (PRISON): thủy tinh trong, viền Fresnel sáng, vết nứt sáng bên trong,
// chân cột đậm - ngọn cột trong và sáng. Dải màu suy ra từ MỘT cặp màu hệ (tint / accent).
// `fade` (0..1) làm cột mờ dần khi hết thời gian làm chậm; `crack_glow` nhấp nhô chậm để băng "thở".

uniform vec4 tint : source_color = vec4(0.45, 0.88, 1.0, 1.0);
uniform vec4 accent : source_color = vec4(0.9, 0.98, 1.0, 1.0);
uniform float intensity = 1.0;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;
// Chiều cao mesh gốc (CylinderMesh.height) để chuẩn hóa độ cao 0 (chân) .. 1 (ngọn).
uniform float pillar_height = 2.8;
uniform float crack_scale = 3.2;
uniform float base_alpha = 0.5;

varying float v_height01;
varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
	// CylinderMesh: đầu trên (top) ở +y/2; chân cột (bottom_radius lớn) ở -y/2.
	v_height01 = clamp(VERTEX.y / pillar_height + 0.5, 0.0, 1.0);
}

void fragment() {
	float fres = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 2.2);
	// Vết nứt: đường mảnh quanh mức 0.5 của nhiễu fbm (ridge), không đứt ở đường nối góc nhờ lấy mẫu theo x/z.
	vec2 cp = vec2(v_local.x * crack_scale + v_local.z * crack_scale * 0.7, v_local.y * crack_scale * 1.4) + seed * 7.0;
	float cn = fx_fbm(cp);
	float crack = 1.0 - smoothstep(0.0, 0.07, abs(cn - 0.5));
	crack *= 0.65 + 0.35 * sin(TIME * 1.6 + seed * 3.0 + v_height01 * 6.0);
	// Thân: chân đậm màu hệ, ngọn nhạt dần về accent.
	vec3 body = mix(tint.rgb * 0.28, tint.rgb * 0.8, v_height01);
	vec3 col = body + accent.rgb * (fres * 1.1 + crack * 0.9);
	col += accent.rgb * pow(v_height01, 6.0) * 0.5;
	float a = clamp(base_alpha + fres * 0.45 + crack * 0.25, 0.0, 1.0);
	ALBEDO = col * intensity;
	ALPHA = a * fade;
}
