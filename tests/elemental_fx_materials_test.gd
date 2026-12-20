extends "res://tests/test_base.gd"
## Test ElementalFxMaterials: các hàm dựng material/mesh/hạt dùng chung trả đúng tham số.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/elemental_fx_materials_test.gd

const MAIN := Color(1.0, 0.38, 0.1)
const ACCENT := Color(1.0, 0.88, 0.45)


func _initialize() -> void:
	var add := ElementalFxMaterials.additive_mat(MAIN, 2.5, 0.4)
	_check(add.blend_mode == BaseMaterial3D.BLEND_MODE_ADD, "additive_mat: blend cong sang")
	_check(add.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "additive_mat: unshaded")
	_check(add.cull_mode == BaseMaterial3D.CULL_DISABLED, "additive_mat: khong cull")
	_check(is_equal_approx(add.emission_energy_multiplier, 2.5), "additive_mat: emission_energy = 2.5")
	_check(add.emission.is_equal_approx(MAIN), "additive_mat: emission = mau he")
	_check(is_equal_approx(add.albedo_color.a, 0.4), "additive_mat: alpha = 0.4")

	var ice := ElementalFxMaterials.make_ice_material(MAIN, ACCENT, 1.5, 2.8)
	_check(ice.shader != null and ice.shader.get_shader_uniform_list().size() > 0, "make_ice_material: shader bien dich (co uniform)")
	_check(_col(ice, "tint").is_equal_approx(MAIN) and _col(ice, "accent").is_equal_approx(ACCENT), "make_ice_material: tint/accent")
	_check(is_equal_approx(_num(ice, "seed"), 1.5) and is_equal_approx(_num(ice, "pillar_height"), 2.8), "make_ice_material: seed/pillar_height")
	_check(is_equal_approx(_num(ice, "fade"), 1.0) and is_equal_approx(_num(ice, "intensity"), 1.0), "make_ice_material: fade/intensity mac dinh 1")

	var sp := ElementalFxMaterials.make_siphon_material(MAIN, ACCENT, 2.5, 1.8)
	_check(sp.shader != null and sp.shader.get_shader_uniform_list().size() > 0, "make_siphon_material: shader bien dich (co uniform)")
	_check(_col(sp, "tint").is_equal_approx(MAIN) and _col(sp, "accent").is_equal_approx(ACCENT), "make_siphon_material: tint/accent")
	_check(is_equal_approx(_num(sp, "seed"), 2.5) and is_equal_approx(_num(sp, "intensity"), 1.8), "make_siphon_material: seed/intensity")
	_check(is_equal_approx(_num(sp, "pulse"), 0.0) and is_equal_approx(_num(sp, "fade"), 1.0), "make_siphon_material: pulse 0, fade 1")

	var quad := ElementalFxMaterials.make_circle_quad(load("res://assets/spell/ring_outer.png"), 3.0)
	var qm := quad.material_override as ShaderMaterial
	_check(qm != null and qm.shader != null, "make_circle_quad: co ShaderMaterial")
	_check(qm.shader.get_shader_uniform_list().size() > 0, "make_circle_quad: shader bien dich (co uniform)")
	_check(is_equal_approx(_num(qm, "sweep_strength"), 0.25), "make_circle_quad: sweep_strength 0.25")
	_check((quad.mesh as QuadMesh).size.is_equal_approx(Vector2(6.0, 6.0)), "make_circle_quad: kich thuoc 2r")
	ElementalFxMaterials.tint_circle(qm, MAIN, ACCENT, 1.7)
	_check(is_equal_approx(_num(qm, "intensity"), 1.7), "tint_circle: intensity 1.7")
	_check(_col(qm, "tint").is_equal_approx(MAIN), "tint_circle: tint")
	_check(_col(qm, "accent").is_equal_approx(ACCENT), "tint_circle: accent")
	_check(is_equal_approx(_num(qm, "reveal"), 1.0), "tint_circle: reveal 1")
	quad.free()

	var tap := ElementalFxMaterials.make_segment(Vector3.ZERO, Vector3(0, -4, 0), 0.1, add, 0.3)
	_check(is_equal_approx((tap.mesh as CylinderMesh).top_radius, 0.1) and is_equal_approx((tap.mesh as CylinderMesh).bottom_radius, 0.3), "make_segment: radius_b = ban kinh dau duoi")
	tap.free()
	var seg := ElementalFxMaterials.make_segment(Vector3.ZERO, Vector3(0, -4, 0), 0.2, add)
	_check(is_equal_approx((seg.mesh as CylinderMesh).bottom_radius, 0.2), "make_segment: mac dinh radius_b = radius")
	_check(is_equal_approx((seg.mesh as CylinderMesh).height, 4.0), "make_segment: chieu dai = khoang cach 2 diem")
	_check(seg.position.is_equal_approx(Vector3(0, -2, 0)), "make_segment: dat o trung diem")
	_check(seg.material_override == add, "make_segment: giu material")
	seg.free()

	var cres := ElementalFxMaterials.make_crescent_mesh(4.0, 1.2, 0.42, 0.14)
	_check(cres.get_surface_count() == 1, "make_crescent_mesh: 1 surface")
	_check(cres.surface_get_array_len(0) == 14 * 12, "make_crescent_mesh: 14 doan x 12 dinh")
	_check(is_equal_approx(cres.get_aabb().size.x, 4.0), "make_crescent_mesh: rong = width")
	var uvs := cres.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	_check(uvs.size() == 14 * 12, "make_crescent_mesh: moi dinh co UV (%d)" % uvs.size())
	var v_min := 9.0
	var v_max := -9.0
	var u_min := 9.0
	var u_max := -9.0
	for uv in uvs:
		v_min = minf(v_min, uv.y)
		v_max = maxf(v_max, uv.y)
		u_min = minf(u_min, uv.x)
		u_max = maxf(u_max, uv.x)
	_check(is_equal_approx(v_min, 0.0) and is_equal_approx(v_max, 1.0), "make_crescent_mesh: UV.y 0 (mep truoc) .. 1 (mep sau)")
	_check(is_equal_approx(u_min, 0.0) and is_equal_approx(u_max, 1.0), "make_crescent_mesh: UV.x 0..1 doc luoi")

	var slash := ElementalFxMaterials.make_slash_material(MAIN, ACCENT, 1.5, 0.55)
	_check(slash.shader != null and slash.shader.get_shader_uniform_list().size() > 0, "make_slash_material: shader bien dich (co uniform)")
	_check(_col(slash, "tint").is_equal_approx(MAIN) and _col(slash, "accent").is_equal_approx(ACCENT), "make_slash_material: tint/accent")
	_check(is_equal_approx(_num(slash, "heat_scale"), 0.55), "make_slash_material: heat_scale 0.55")
	_check(is_equal_approx(_num(slash, "seed"), 1.5), "make_slash_material: seed 1.5")

	var parts := ElementalFxMaterials.make_particles(40, 0.9, 0.2, MAIN, 3.0, 4.0)
	var pm := parts.process_material as ParticleProcessMaterial
	_check(parts.amount == 40 and is_equal_approx(parts.lifetime, 0.9), "make_particles: amount/lifetime")
	_check(is_equal_approx(pm.emission_ring_radius, 3.0), "make_particles: ban kinh vong")
	_check(is_equal_approx(pm.initial_velocity_max, 4.0), "make_particles: toc do toi da")
	_check(pm.color.is_equal_approx(MAIN), "make_particles: mau")
	_check(parts.draw_pass_1 != null and (parts.draw_pass_1 as QuadMesh).material != null, "make_particles: co draw pass + material")
	parts.free()

	var bh := ElementalFxMaterials.make_black_hole_material(ElementalFxMaterials.BLACK_HOLE_KIND_DISC, MAIN, ACCENT, 2.5, 0.21)
	_check(bh.shader != null and bh.shader.get_shader_uniform_list().size() > 0, "make_black_hole_material: shader bien dich (co uniform)")
	_check(is_equal_approx(_num(bh, "kind"), ElementalFxMaterials.BLACK_HOLE_KIND_DISC), "make_black_hole_material: kind")
	_check(_col(bh, "tint").is_equal_approx(MAIN) and _col(bh, "accent").is_equal_approx(ACCENT), "make_black_hole_material: tint/accent")
	_check(is_equal_approx(_num(bh, "inner_radius"), 0.21) and is_equal_approx(_num(bh, "seed"), 2.5), "make_black_hole_material: inner_radius/seed")

	var st := ElementalFxMaterials.make_strike_material(MAIN, ACCENT, 3.5, 0.55, 2.0)
	_check(st.shader != null and st.shader.get_shader_uniform_list().size() > 0, "make_strike_material: shader bien dich (co uniform)")
	_check(_col(st, "tint").is_equal_approx(MAIN) and _col(st, "accent").is_equal_approx(ACCENT), "make_strike_material: tint/accent")
	_check(is_equal_approx(_num(st, "heat_scale"), 0.55) and is_equal_approx(_num(st, "intensity"), 2.0) and is_equal_approx(_num(st, "seed"), 3.5), "make_strike_material: heat_scale/intensity/seed")

	var light := ElementalFxMaterials.make_light(ACCENT, 6.0, 9.0)
	_check(is_equal_approx(light.light_energy, 6.0) and is_equal_approx(light.omni_range, 9.0), "make_light: energy/range")
	_check(not light.shadow_enabled, "make_light: khong do bong")
	light.free()

	print("elemental_fx_materials_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


# Tham số shader chưa đặt trả về null: đọc qua hàm có giá trị mốc để không dừng giữa chừng.
func _num(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v is float or v is int else -9999.0


func _col(mat: ShaderMaterial, key: String) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Color else Color(-1, -1, -1, -1)
