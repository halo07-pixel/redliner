extends "res://tests/test_base.gd"
## Test hình ảnh SIPHON (Hấp Linh Trận): vành rune ngoài + trường hút dựng bằng shader siphon_field,
## màu suy ra từ cặp màu hệ của SpellSkill, xung mỗi nhịp hút `zone_ticked`, mờ dần ở cuối, tự dọn.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/siphon_fx_test.gd

const LEVEL := 2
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
	var skill := book.skill_for(&"spirit_siphon")
	_check(skill != null and skill.effect_kind == SpellSkill.EffectKind.SIPHON, "spirit_siphon la SIPHON")
	await _test_shader(arsenal, fx, skill)
	await _test_pulse(arsenal, fx, skill)
	await _test_fade_and_expiry(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("siphon_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, at: Vector3) -> void:
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.SIPHON, LEVEL, at, at, skill)


func _all(fx: ElementalSpellFx) -> Array:
	var out: Array = []
	for e: Dictionary in fx._effects:
		if e.get("type") == &"siphon":
			out.append(e)
	return out


func _one(fx: ElementalSpellFx) -> Dictionary:
	var a := _all(fx)
	return a[0] if not a.is_empty() else {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _test_shader(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(2, 0, 3))
	await _frames(20)
	var e := _one(fx)
	_check(not e.is_empty(), "SIPHON tao 1 hieu ung")
	if e.is_empty():
		return
	var mat := e["field_mat"] as ShaderMaterial
	_check(mat != null and mat.shader != null, "truong hut la ShaderMaterial")
	if mat == null:
		return
	var names: Array = []
	for u: Dictionary in mat.shader.get_shader_uniform_list():
		names.append(u["name"])
	for key in ["tint", "accent", "intensity", "fade", "seed", "pulse"]:
		_check(key in names, "shader siphon_field co uniform %s (shader bien dich)" % key)
	_check((e["field"] as MeshInstance3D).material_override == mat, "quad truong hut dung vat lieu shader")
	_check(_num(mat, "intensity") > 0.0, "truong hut sang sau khi hien (intensity %.2f)" % _num(mat, "intensity"))
	_check(absf(_num(mat, "intensity") - ElementalSpellFx.SIPHON_FIELD_INTENSITY) < EPS, "dat SIPHON_FIELD_INTENSITY khi hien du")
	arsenal.cleared.emit()
	await _frames(1)


func _test_pulse(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(0, 0, 0))
	_trigger(arsenal, skill, Vector3(30, 0, 0))
	await _frames(20)
	var all := _all(fx)
	_check(all.size() == 2, "2 tran hut dang chay")
	if all.size() != 2:
		return
	var near := all[0] as Dictionary
	var far := all[1] as Dictionary
	_check(_num(near["field_mat"] as ShaderMaterial, "pulse") == 0.0, "chua co nhip: pulse = 0")
	arsenal.zone_ticked.emit(SpellSkill.EffectKind.NOVA, Vector3.ZERO, 5.0, skill)
	await _frames(1)
	_check(_num(near["field_mat"] as ShaderMaterial, "pulse") == 0.0, "nhip NOVA khong gay xung o tran hut")
	arsenal.zone_ticked.emit(SpellSkill.EffectKind.SIPHON, Vector3.ZERO, 5.0, skill)
	await _frames(1)
	var p1 := _num(near["field_mat"] as ShaderMaterial, "pulse")
	_check(p1 > 0.5, "nhip hut tai goc xung tran gan nhat (pulse %.2f)" % p1)
	_check(_num(far["field_mat"] as ShaderMaterial, "pulse") == 0.0, "tran xa khong bi xung")
	await _frames(10)
	var p2 := _num(near["field_mat"] as ShaderMaterial, "pulse")
	_check(p2 < p1 and p2 >= 0.0, "xung tat dan (%.2f -> %.2f)" % [p1, p2])
	await _frames(int(1.0 / ElementalSpellFx.SIPHON_PULSE_DECAY * 60.0) + 10)
	_check(_num(near["field_mat"] as ShaderMaterial, "pulse") == 0.0, "xung tat hẳn ve 0")
	arsenal.cleared.emit()
	await _frames(1)


func _test_fade_and_expiry(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var quick := skill.duplicate() as SpellSkill
	quick.effect_duration_levels = PackedFloat32Array([1.0, 1.0, 1.0])
	_trigger(arsenal, quick, Vector3.ZERO)
	await _frames(int((1.0 + ElementalSpellFx.SIPHON_FADE_TIME * 0.5) * 60.0))
	var e := _one(fx)
	_check(not e.is_empty(), "van con trong cua so mo dan")
	if not e.is_empty():
		var mat := e["field_mat"] as ShaderMaterial
		var f := _num(mat, "intensity")
		_check(f > 0.0 and f < ElementalSpellFx.SIPHON_FIELD_INTENSITY, "truong hut mo dan o cuoi (intensity %.2f)" % f)
		_check(_num(e["outer_mat"] as ShaderMaterial, "intensity") < ElementalSpellFx.SIPHON_RUNE_INTENSITY, "vanh rune cung mo dan")
	await _frames(30)
	_check(fx._effects.is_empty(), "SIPHON tu het han sau thoi gian hut + mo dan")


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var gold := skill.duplicate() as SpellSkill
	gold.color_main = Color(1.0, 0.7, 0.1)
	gold.color_accent = Color(0.7, 0.9, 1.0)
	_trigger(arsenal, gold, Vector3.ZERO)
	await _frames(2)
	var e := _one(fx)
	if e.is_empty():
		_check(false, "SIPHON mau khac tao hieu ung")
		return
	var mat := e["field_mat"] as ShaderMaterial
	_check(_col(mat, "tint").is_equal_approx(gold.color_main), "tint lay tu color_main cua skill")
	_check(_col(mat, "accent").is_equal_approx(gold.color_accent), "accent lay tu color_accent cua skill")
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, Vector3(-4, 0, 2))
	await _frames(3)
	var e := _one(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "SIPHON co node goc")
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
