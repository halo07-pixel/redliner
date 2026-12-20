extends "res://tests/test_base.gd"
## Test hình ảnh BLACK_HOLE (Hư Không Hố Đen): lõi đen + vành sáng + đĩa bồi tụ (shader black_hole),
## màu suy ra từ cặp màu hệ của SpellSkill, xung mỗi nhịp `zone_ticked`, tự dọn và dọn khi `cleared`.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/black_hole_fx_test.gd

const KIND_RIM := 0
const KIND_DISC := 1
const LEVEL := 3
const EPS := 0.001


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
	var skill := book.skill_for(&"void_singularity")
	_check(skill != null and skill.effect_kind == SpellSkill.EffectKind.BLACK_HOLE, "void_singularity la BLACK_HOLE")
	await _test_layers(arsenal, fx, skill)
	await _test_reveal_and_fade(arsenal, fx, skill)
	await _test_pulse(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("black_hole_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, at: Vector3) -> void:
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.BLACK_HOLE, LEVEL, at, at, skill)


func _holes(fx: ElementalSpellFx) -> Array:
	var out: Array = []
	for e: Dictionary in fx._effects:
		if e.get("type") == &"black_hole":
			out.append(e)
	return out


func _hole(fx: ElementalSpellFx) -> Dictionary:
	var all := _holes(fx)
	return all[0] if not all.is_empty() else {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _test_layers(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(3, 0, 4))
	await _frames(2)
	var e := _hole(fx)
	_check(not e.is_empty(), "BLACK_HOLE tao 1 hieu ung")
	if e.is_empty():
		return
	var rim_mat := e["rim_mat"] as ShaderMaterial
	var disc_mat := e["disc_mat"] as ShaderMaterial
	_check(rim_mat != null and disc_mat != null, "vanh va dia deu la ShaderMaterial")
	if rim_mat == null or disc_mat == null:
		return
	_check(rim_mat.shader == disc_mat.shader, "vanh va dia dung chung shader black_hole")
	var names: Array = []
	for u: Dictionary in rim_mat.shader.get_shader_uniform_list():
		names.append(u["name"])
	for key in ["kind", "tint", "accent", "intensity", "fade", "seed", "pulse", "inner_radius"]:
		_check(key in names, "shader black_hole co uniform %s (shader bien dich)" % key)
	_check(is_equal_approx(_num(rim_mat, "kind"), KIND_RIM), "lop vanh kind = RIM")
	_check(is_equal_approx(_num(disc_mat, "kind"), KIND_DISC), "lop dia kind = DISC")
	var disc_radius := skill.length_for(LEVEL) * ElementalSpellFx.BH_DISC_RADIUS_RATIO
	_check(absf(_num(disc_mat, "inner_radius") - ElementalSpellFx.BH_CORE_RADIUS / disc_radius) < EPS, "mep trong dia dan sat loi (inner_radius = ban kinh loi / ban kinh dia)")
	for key in ["core", "rim", "disc"]:
		_check(is_equal_approx((e[key] as Node3D).position.y, ElementalSpellFx.BH_HOVER_HEIGHT), "%s lo lung o do cao BH_HOVER_HEIGHT" % key)
	_check((e["rune"] as Node3D).position.y < ElementalSpellFx.BH_HOVER_HEIGHT, "vong co ngu nam duoi loi")
	_check(is_equal_approx((e["disc"] as Node3D).rotation.x, ElementalSpellFx.BH_DISC_TILT), "dia nghieng BH_DISC_TILT")
	arsenal.cleared.emit()
	await _frames(1)


func _test_reveal_and_fade(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3.ZERO)
	await _frames(2)
	var e := _hole(fx)
	if e.is_empty():
		_check(false, "BLACK_HOLE con chay sau 2 khung")
		return
	var disc_mat := e["disc_mat"] as ShaderMaterial
	var rim_mat := e["rim_mat"] as ShaderMaterial
	var early := _num(disc_mat, "intensity")
	_check(early >= 0.0 and early < ElementalSpellFx.BH_DISC_INTENSITY * 0.9, "dau doi: dia dang hien dan (%.3f)" % early)
	await _frames(40)
	_check(absf(_num(disc_mat, "intensity") - ElementalSpellFx.BH_DISC_INTENSITY) < EPS, "giua doi: dia dat BH_DISC_INTENSITY")
	_check(absf(_num(rim_mat, "intensity") - ElementalSpellFx.BH_RIM_INTENSITY) < EPS, "giua doi: vanh dat BH_RIM_INTENSITY")
	# Vào cửa sổ tàn: intensity giảm nhưng hiệu ứng còn tồn tại.
	var active := skill.duration_for(LEVEL)
	var elapsed := 42
	await _frames(maxi(int(active * 60.0) - elapsed, 0) + 8)
	e = _hole(fx)
	_check(not e.is_empty(), "BLACK_HOLE con ton tai trong cua so tan")
	if not e.is_empty():
		var tail := _num(e["disc_mat"] as ShaderMaterial, "intensity")
		_check(tail > 0.0 and tail < ElementalSpellFx.BH_DISC_INTENSITY, "cuoi doi: dia tat dan (%.3f)" % tail)
	arsenal.cleared.emit()
	await _frames(1)


func _test_pulse(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(0, 0, 0))
	_trigger(arsenal, skill, Vector3(30, 0, 0))
	await _frames(40)
	var all := _holes(fx)
	_check(all.size() == 2, "2 ho den dang chay")
	if all.size() != 2:
		return
	var near := all[0] as Dictionary
	var far := all[1] as Dictionary
	_check(_num(near["disc_mat"] as ShaderMaterial, "pulse") == 0.0, "chua co nhip: pulse = 0")
	# Nhịp của loại khác không gây xung.
	arsenal.zone_ticked.emit(SpellSkill.EffectKind.NOVA, Vector3.ZERO, 5.0, skill)
	await _frames(1)
	_check(_num(near["disc_mat"] as ShaderMaterial, "pulse") == 0.0, "nhip NOVA khong gay xung o ho den")
	# Nhịp hố đen tại gốc chỉ xung hố gần nhất.
	arsenal.zone_ticked.emit(SpellSkill.EffectKind.BLACK_HOLE, Vector3.ZERO, 5.0, skill)
	await _frames(1)
	var p_near := _num(near["disc_mat"] as ShaderMaterial, "pulse")
	_check(p_near > 0.5 and p_near <= 1.0, "nhip hố đen: ho gan nhat xung (pulse = %.3f)" % p_near)
	_check(_num(near["rim_mat"] as ShaderMaterial, "pulse") > 0.5, "vanh cung xung theo nhip")
	_check(_num(far["disc_mat"] as ShaderMaterial, "pulse") == 0.0, "ho xa khong xung")
	await _frames(10)
	var p_later := _num(near["disc_mat"] as ShaderMaterial, "pulse")
	_check(p_later < p_near and p_later > 0.0, "xung tat dan (%.3f -> %.3f)" % [p_near, p_later])
	await _frames(40)
	_check(_num(near["disc_mat"] as ShaderMaterial, "pulse") == 0.0, "xung tat hẳn sau ~0.3 s")
	arsenal.cleared.emit()
	await _frames(1)


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var green := skill.duplicate() as SpellSkill
	green.color_main = Color(0.1, 1.0, 0.3)
	green.color_accent = Color(0.8, 1.0, 0.8)
	_trigger(arsenal, green, Vector3.ZERO)
	await _frames(2)
	var e := _hole(fx)
	if e.is_empty():
		_check(false, "BLACK_HOLE mau khac tao hieu ung")
		return
	for key in ["rim_mat", "disc_mat"]:
		var mat := e[key] as ShaderMaterial
		_check(_col(mat, "tint").is_equal_approx(green.color_main), "%s: tint lay tu color_main cua skill" % key)
		_check(_col(mat, "accent").is_equal_approx(green.color_accent), "%s: accent lay tu color_accent cua skill" % key)
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(-4, 0, 2))
	await _frames(4)
	var e := _hole(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "BLACK_HOLE co node goc")
	arsenal.cleared.emit()
	await _frames(2)
	_check(fx._effects.is_empty(), "cleared don het hieu ung")
	_check(node == null or not is_instance_valid(node), "cleared giai phong node goc")

	_trigger(arsenal, skill, Vector3.ZERO)
	var total := skill.duration_for(LEVEL) + ElementalSpellFx.BH_FADE_TIME
	await _frames(int(total * 60.0) + 12)
	_check(fx._effects.is_empty(), "BLACK_HOLE tu het han sau %.2f s" % total)


# Tham số shader chưa đặt trả về null: đọc qua hàm có giá trị mốc để test không dừng giữa chừng.
func _num(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v is float or v is int else -9999.0


func _col(mat: ShaderMaterial, key: String) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Color else Color(-1, -1, -1, -1)
