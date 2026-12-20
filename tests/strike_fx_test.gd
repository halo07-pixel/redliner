extends "res://tests/test_base.gd"
## Test hình ảnh STRIKE (Lôi Đình): tia sét ống dựng bằng shader strike_bolt (lõi + quầng), thon dần về phía trời,
## có nhánh phụ, màu suy ra từ cặp màu hệ của SpellSkill, tắt dần, tia phụ (secondary_strike) yếu hơn, tự dọn.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/strike_fx_test.gd

const LEVEL := 3
const EPS := 0.0005


func _initialize() -> void:
	await process_frame
	var player := load("res://scenes/player/player.tscn").instantiate() as Node3D
	root.add_child(player)
	await process_frame
	await process_frame
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var fx := player.get_node_or_null("ElementalSpellFx") as ElementalSpellFx
	var book := player.get_node_or_null("SpellBook") as SpellBook
	_check(arsenal != null and fx != null and book != null, "co ElementalArsenal, ElementalSpellFx, SpellBook")
	if arsenal == null or fx == null or book == null:
		_finish()
		return
	var skill := book.skill_for(&"thunder_strike")
	_check(skill != null and skill.effect_kind == SpellSkill.EffectKind.STRIKE, "thunder_strike la STRIKE")
	await _test_layers_and_shape(arsenal, fx, skill)
	await _test_deterministic(arsenal, fx, skill)
	await _test_secondary_weaker(arsenal, fx, skill)
	await _test_fade_and_expiry(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("strike_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, at: Vector3) -> void:
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.STRIKE, LEVEL, at, at, skill)


func _strikes(fx: ElementalSpellFx) -> Array:
	var out: Array = []
	for e: Dictionary in fx._effects:
		if e.get("type") == &"strike":
			out.append(e)
	return out


func _strike(fx: ElementalSpellFx) -> Dictionary:
	var all := _strikes(fx)
	return all[0] if not all.is_empty() else {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _cyl(group: Node, index: int) -> CylinderMesh:
	return (group.get_child(index) as MeshInstance3D).mesh as CylinderMesh


func _test_layers_and_shape(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(3, 0, 4))
	await _frames(2)
	var e := _strike(fx)
	_check(not e.is_empty(), "STRIKE tao 1 hieu ung")
	if e.is_empty():
		return
	var core := e["core_mat"] as ShaderMaterial
	var glow := e["glow_mat"] as ShaderMaterial
	_check(core != null and glow != null, "loi va quang deu la ShaderMaterial")
	if core == null or glow == null:
		return
	_check(core.shader == glow.shader, "loi va quang dung chung shader strike_bolt")
	var names: Array = []
	for u: Dictionary in core.shader.get_shader_uniform_list():
		names.append(u["name"])
	for key in ["tint", "accent", "intensity", "fade", "heat_scale", "seed"]:
		_check(key in names, "shader strike_bolt co uniform %s (shader bien dich)" % key)
	_check(is_equal_approx(_num(core, "heat_scale"), 1.0), "loi tia heat_scale = 1")
	_check(is_equal_approx(_num(glow, "heat_scale"), ElementalSpellFx.STRIKE_GLOW_HEAT), "quang heat_scale = STRIKE_GLOW_HEAT")
	_check(_num(core, "intensity") > _num(glow, "intensity"), "loi sang hon quang")
	_check(absf(_num(core, "intensity") - ElementalSpellFx.STRIKE_CORE_INTENSITY) < EPS, "loi dat STRIKE_CORE_INTENSITY (power 1)")

	var bolt := e["bolt"] as Node3D
	var main_count := ElementalSpellFx.STRIKE_SEGMENTS * 2
	var branch_count := ElementalSpellFx.STRIKE_BRANCHES * ElementalSpellFx.STRIKE_BRANCH_SEGMENTS
	_check(bolt.get_child_count() == main_count + branch_count, "so doan = %d chinh + %d nhanh phu (%d)" % [main_count, branch_count, bolt.get_child_count()])
	if bolt.get_child_count() < main_count:
		return
	# Thon dần về phía trời: đầu trên đoạn đầu mảnh hơn đầu dưới đoạn cuối; các đoạn liền mạch.
	var first := _cyl(bolt, 0)
	var last := _cyl(bolt, main_count - 2)
	_check(first.top_radius < last.bottom_radius, "tia thon ve phia troi (%.3f < %.3f)" % [first.top_radius, last.bottom_radius])
	_check(first.top_radius < first.bottom_radius, "tung doan thon ve phia tren")
	for s in ElementalSpellFx.STRIKE_SEGMENTS - 1:
		var a := _cyl(bolt, s * 2)
		var b := _cyl(bolt, (s + 1) * 2)
		_check(absf(a.bottom_radius - b.top_radius) < EPS, "doan %d noi lien mach ban kinh voi doan %d" % [s, s + 1])
	arsenal.cleared.emit()
	await _frames(1)


func _positions(e: Dictionary) -> Array:
	var out: Array = []
	for c in (e["bolt"] as Node3D).get_children():
		out.append((c as Node3D).position)
	return out


func _test_deterministic(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(5, 0, 5))
	await _frames(1)
	var a := _positions(_strike(fx))
	arsenal.cleared.emit()
	await _frames(1)
	_trigger(arsenal, skill, Vector3(5, 0, 5))
	await _frames(1)
	var b := _positions(_strike(fx))
	arsenal.cleared.emit()
	await _frames(1)
	_trigger(arsenal, skill, Vector3(-6, 0, 2))
	await _frames(1)
	var c := _positions(_strike(fx))
	arsenal.cleared.emit()
	await _frames(1)
	var same := a.size() == b.size() and not a.is_empty()
	if same:
		for i in a.size():
			if not (a[i] as Vector3).is_equal_approx(b[i]):
				same = false
	_check(same, "cung vi tri thi hinh dang tia giong het (rng theo vi tri)")
	var differs := false
	if a.size() == c.size():
		for i in a.size():
			if not (a[i] as Vector3).is_equal_approx(c[i]):
				differs = true
	_check(differs, "khac vi tri thi hinh dang tia khac")


func _test_secondary_weaker(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	arsenal.secondary_strike.emit(Vector3.ZERO, Vector3(2, 0, 2), 2.0, skill)
	await _frames(1)
	var e := _strike(fx)
	_check(not e.is_empty(), "secondary_strike tao hieu ung STRIKE")
	if e.is_empty():
		return
	var expected := ElementalSpellFx.STRIKE_CORE_INTENSITY * 0.72
	_check(absf(_num(e["core_mat"] as ShaderMaterial, "intensity") - expected) < EPS, "tia phu yeu hon (power 0.72): %.3f" % expected)
	arsenal.cleared.emit()
	await _frames(1)


func _test_fade_and_expiry(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3.ZERO)
	await _frames(3)
	var e := _strike(fx)
	if e.is_empty():
		_check(false, "STRIKE con chay sau 3 khung")
		return
	var core := e["core_mat"] as ShaderMaterial
	var f1 := _num(core, "fade")
	await _frames(10)
	var f2 := _num(core, "fade")
	_check(f1 > 0.0 and f1 < 1.0, "dang tat dan tu dau (fade %.3f)" % f1)
	_check(f2 < f1, "tia tat dan theo thoi gian (%.3f -> %.3f)" % [f1, f2])
	_check(_num(e["glow_mat"] as ShaderMaterial, "fade") < 1.0, "quang tat dan cung loi")
	await _frames(int(ElementalSpellFx.STRIKE_DURATION * 60.0) + 8)
	_check(fx._effects.is_empty(), "STRIKE tu het han sau %.2f s" % ElementalSpellFx.STRIKE_DURATION)


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var gold := skill.duplicate() as SpellSkill
	gold.color_main = Color(1.0, 0.7, 0.1)
	gold.color_accent = Color(1.0, 0.95, 0.7)
	_trigger(arsenal, gold, Vector3.ZERO)
	await _frames(2)
	var e := _strike(fx)
	if e.is_empty():
		_check(false, "STRIKE mau khac tao hieu ung")
		return
	for key in ["core_mat", "glow_mat"]:
		var mat := e[key] as ShaderMaterial
		_check(_col(mat, "tint").is_equal_approx(gold.color_main), "%s: tint lay tu color_main cua skill" % key)
		_check(_col(mat, "accent").is_equal_approx(gold.color_accent), "%s: accent lay tu color_accent cua skill" % key)
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(-4, 0, 2))
	await _frames(3)
	var e := _strike(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "STRIKE co node goc")
	arsenal.cleared.emit()
	await _frames(2)
	_check(fx._effects.is_empty(), "cleared don het hieu ung")
	_check(node == null or not is_instance_valid(node), "cleared giai phong node goc")


# Tham số shader chưa đặt trả về null: đọc qua hàm có giá trị mốc để test không dừng giữa chừng.
func _num(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v is float or v is int else -9999.0


func _col(mat: ShaderMaterial, key: String) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Color else Color(-1, -1, -1, -1)
