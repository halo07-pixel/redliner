extends "res://tests/test_base.gd"
## Test hình ảnh NOVA (Hỏa Ngục Bùng Nổ): 3 lớp shader nova_blast (xung kích / lửa đất / cầu lửa),
## màu suy ra từ cặp màu hệ của SpellSkill, tiến độ theo thời gian, tự dọn và dọn khi `cleared`.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/nova_fx_test.gd

const KIND_SHOCK := 0
const KIND_FLAME := 1
const KIND_DOME := 2
const SAMPLE_FRAMES := 8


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
	var skill := book.skill_for(&"fire_nova")

	await _test_layers(arsenal, fx, skill)
	await _test_progress(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("nova_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, at: Vector3) -> void:
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.NOVA, 3, at, at, skill)


func _nova_fx(fx: ElementalSpellFx) -> Dictionary:
	for e: Dictionary in fx._effects:
		if e.get("type") == &"nova":
			return e
	return {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _test_layers(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(3, 0, 4))
	await _frames(2)
	var e := _nova_fx(fx)
	_check(not e.is_empty(), "NOVA tao 1 hieu ung")
	if e.is_empty():
		return
	var dome_mat := e["dome_mat"] as ShaderMaterial
	var shock_mat := e["shock_mat"] as ShaderMaterial
	var burn_mat := e["burn_mat"] as ShaderMaterial
	_check(dome_mat != null and shock_mat != null and burn_mat != null, "3 lop deu la ShaderMaterial")
	if dome_mat == null or shock_mat == null or burn_mat == null:
		return
	_check(dome_mat.shader == shock_mat.shader and shock_mat.shader == burn_mat.shader, "3 lop dung chung shader nova_blast")
	var names: Array = []
	for u: Dictionary in dome_mat.shader.get_shader_uniform_list():
		names.append(u["name"])
	for key in ["kind", "tint", "accent", "progress", "intensity", "fade", "seed"]:
		_check(key in names, "shader nova_blast co uniform %s (shader bien dich)" % key)
	_check(is_equal_approx(_num(dome_mat, "kind"), KIND_DOME), "lop cau lua kind = DOME")
	_check(is_equal_approx(_num(shock_mat, "kind"), KIND_SHOCK), "lop xung kich kind = SHOCK")
	_check(is_equal_approx(_num(burn_mat, "kind"), KIND_FLAME), "lop lua dat kind = FLAME")
	_check(fx._effects.size() == 1, "chi 1 hieu ung dang chay")
	arsenal.cleared.emit()
	await _frames(1)


func _test_progress(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3.ZERO)
	await _frames(SAMPLE_FRAMES)
	var e := _nova_fx(fx)
	if e.is_empty():
		_check(false, "NOVA con chay sau %d khung" % SAMPLE_FRAMES)
		return
	var shock_mat := e["shock_mat"] as ShaderMaterial
	var dome_mat := e["dome_mat"] as ShaderMaterial
	var burn_mat := e["burn_mat"] as ShaderMaterial
	var p1 := _num(shock_mat, "progress")
	var dome_fade1 := _num(dome_mat, "fade")
	var flame_fade1 := _num(burn_mat, "fade")
	await _frames(SAMPLE_FRAMES)
	var p2 := _num(shock_mat, "progress")
	var dome_fade2 := _num(dome_mat, "fade")
	var flame_fade2 := _num(burn_mat, "fade")
	_check(p1 > 0.0 and p2 > p1, "vanh xung kich gian ra theo thoi gian (%.3f -> %.3f)" % [p1, p2])
	_check(p2 <= 1.0, "tien do xung kich khong vuot 1")
	_check(dome_fade2 < dome_fade1, "cau lua tat dan (%.3f -> %.3f)" % [dome_fade1, dome_fade2])
	_check(flame_fade2 > flame_fade1, "lua dat moc dan o dau (%.3f -> %.3f)" % [flame_fade1, flame_fade2])
	_check(_num(burn_mat, "intensity") > 0.0, "lua dat co do sang")
	# Cháy đều: giữa vùng cháy lửa đạt đủ độ sáng và chưa tắt.
	await _frames(60)
	e = _nova_fx(fx)
	_check(not e.is_empty() and is_equal_approx(_num(e["burn_mat"] as ShaderMaterial, "fade"), 1.0), "giua thoi gian chay lua dat sang du (fade = 1)")
	arsenal.cleared.emit()
	await _frames(1)


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var blue := skill.duplicate() as SpellSkill
	blue.color_main = Color(0.1, 0.3, 1.0)
	blue.color_accent = Color(0.7, 0.9, 1.0)
	_trigger(arsenal, blue, Vector3.ZERO)
	await _frames(2)
	var e := _nova_fx(fx)
	if e.is_empty():
		_check(false, "NOVA mau khac tao hieu ung")
		return
	for key in ["dome_mat", "shock_mat", "burn_mat"]:
		var mat := e[key] as ShaderMaterial
		_check(_col(mat, "tint").is_equal_approx(blue.color_main), "%s: tint lay tu color_main cua skill" % key)
		_check(_col(mat, "accent").is_equal_approx(blue.color_accent), "%s: accent lay tu color_accent cua skill" % key)
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(-4, 0, 2))
	await _frames(4)
	var e := _nova_fx(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "NOVA co node goc")
	arsenal.cleared.emit()
	await _frames(2)
	_check(fx._effects.is_empty(), "cleared don het hieu ung")
	_check(node == null or not is_instance_valid(node), "cleared giai phong node goc")

	# Tự hết hạn: thời lượng = duration_for(level) + NOVA_FADE_TIME.
	_trigger(arsenal, skill, Vector3.ZERO)
	var total := skill.duration_for(3) + ElementalSpellFx.NOVA_FADE_TIME
	await _frames(int(total * 60.0) + 12)
	_check(fx._effects.is_empty(), "NOVA tu het han sau %.2f s" % total)


# Tham số shader chưa đặt trả về null: đọc qua hàm có giá trị mốc để test không dừng giữa chừng.
func _num(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v is float or v is int else -9999.0


func _col(mat: ShaderMaterial, key: String) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Color else Color(-1, -1, -1, -1)
