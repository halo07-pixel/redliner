extends "res://tests/test_base.gd"
## Test hình ảnh SLASH (Nguyệt Ảnh Kiếm Khí): 2 lớp shader slash_blade (lưỡi chính / quầng ngoài),
## màu suy ra từ cặp màu hệ của SpellSkill, đuôi tan theo tuổi đời, tự dọn và dọn khi `cleared`.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/slash_fx_test.gd

const SAMPLE_FRAMES := 6
const WAVE_SPEED := 18.0
const WAVE_RANGE := 9.0
const FADE_WINDOW_FRAMES := 6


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
	var skill := book.skill_for(&"crescent_slash")
	_check(skill != null and skill.effect_kind == SpellSkill.EffectKind.SLASH, "crescent_slash la SLASH")
	await _test_layers(arsenal, fx, skill)
	await _test_progress(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("slash_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, at: Vector3) -> void:
	arsenal.slash_wave_spawned.emit(at, Vector3(0, 0, -WAVE_SPEED), 3.0, 0.0, WAVE_RANGE, skill)


func _slash_fx(fx: ElementalSpellFx) -> Dictionary:
	for e: Dictionary in fx._effects:
		if e.get("type") == &"slash":
			return e
	return {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _test_layers(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(2, 1, 3))
	await _frames(2)
	var e := _slash_fx(fx)
	_check(not e.is_empty(), "SLASH tao 1 hieu ung")
	if e.is_empty():
		return
	var blade := e["blade_mat"] as ShaderMaterial
	var aura := e["aura_mat"] as ShaderMaterial
	_check(blade != null and aura != null, "2 lop deu la ShaderMaterial")
	if blade == null or aura == null:
		return
	_check(blade.shader == aura.shader, "2 lop dung chung shader slash_blade")
	var names: Array = []
	for u: Dictionary in blade.shader.get_shader_uniform_list():
		names.append(u["name"])
	for key in ["tint", "accent", "progress", "intensity", "fade", "heat_scale", "seed"]:
		_check(key in names, "shader slash_blade co uniform %s (shader bien dich)" % key)
	_check(is_equal_approx(_num(blade, "heat_scale"), 1.0), "luoi chinh heat_scale = 1")
	_check(_num(aura, "heat_scale") < _num(blade, "heat_scale"), "quang ngoai nong it hon luoi chinh")
	_check(_num(blade, "intensity") > _num(aura, "intensity"), "luoi chinh sang hon quang ngoai")
	_check(not is_equal_approx(_num(blade, "seed"), _num(aura, "seed")), "2 lop lech seed")
	arsenal.cleared.emit()
	await _frames(1)


func _test_progress(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3.ZERO)
	await _frames(SAMPLE_FRAMES)
	var e := _slash_fx(fx)
	if e.is_empty():
		_check(false, "SLASH con chay sau %d khung" % SAMPLE_FRAMES)
		return
	var blade := e["blade_mat"] as ShaderMaterial
	var root_node := e["root"] as Node3D
	var p1 := _num(blade, "progress")
	var z1 := root_node.global_position.z
	await _frames(SAMPLE_FRAMES)
	var p2 := _num(blade, "progress")
	_check(p1 > 0.0 and p2 > p1, "duoi tan theo tuoi doi (progress %.3f -> %.3f)" % [p1, p2])
	_check(_num(blade, "fade") == 1.0, "dang bay thi chua mo (fade = 1)")
	_check(root_node.global_position.z < z1, "luoi bay theo van toc")
	# Hết tầm bay: vào cửa sổ mờ dần (hiệu ứng phải còn tồn tại, không bỏ qua check khi đã hết hạn).
	var travel := WAVE_RANGE / WAVE_SPEED
	var elapsed := SAMPLE_FRAMES * 2
	await _frames(maxi(int(travel * 60.0) - elapsed, 0) + FADE_WINDOW_FRAMES)
	e = _slash_fx(fx)
	_check(not e.is_empty(), "SLASH con ton tai trong cua so mo dan")
	if not e.is_empty():
		var fade := _num(e["blade_mat"] as ShaderMaterial, "fade")
		_check(fade < 1.0 and fade > 0.0, "het tam bay thi mo dan (fade = %.3f)" % fade)
	arsenal.cleared.emit()
	await _frames(1)


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var red := skill.duplicate() as SpellSkill
	red.color_main = Color(1.0, 0.1, 0.2)
	red.color_accent = Color(1.0, 0.8, 0.8)
	_trigger(arsenal, red, Vector3.ZERO)
	await _frames(2)
	var e := _slash_fx(fx)
	if e.is_empty():
		_check(false, "SLASH mau khac tao hieu ung")
		return
	for key in ["blade_mat", "aura_mat"]:
		var mat := e[key] as ShaderMaterial
		_check(_col(mat, "tint").is_equal_approx(red.color_main), "%s: tint lay tu color_main cua skill" % key)
		_check(_col(mat, "accent").is_equal_approx(red.color_accent), "%s: accent lay tu color_accent cua skill" % key)
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(-4, 1, 2))
	await _frames(3)
	var e := _slash_fx(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "SLASH co node goc")
	arsenal.cleared.emit()
	await _frames(2)
	_check(fx._effects.is_empty(), "cleared don het hieu ung")
	_check(node == null or not is_instance_valid(node), "cleared giai phong node goc")

	_trigger(arsenal, skill, Vector3.ZERO)
	var total := WAVE_RANGE / WAVE_SPEED + ElementalSpellFx.SLASH_FADE_TIME
	await _frames(int(total * 60.0) + 12)
	_check(fx._effects.is_empty(), "SLASH tu het han sau %.2f s" % total)


# Tham số shader chưa đặt trả về null: đọc qua hàm có giá trị mốc để test không dừng giữa chừng.
func _num(mat: ShaderMaterial, key: String) -> float:
	var v: Variant = mat.get_shader_parameter(key)
	return float(v) if v is float or v is int else -9999.0


func _col(mat: ShaderMaterial, key: String) -> Color:
	var v: Variant = mat.get_shader_parameter(key)
	return v if v is Color else Color(-1, -1, -1, -1)
