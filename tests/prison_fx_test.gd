extends "res://tests/test_base.gd"
## Test hình ảnh PRISON (Đóng Băng Ngục): cột băng dựng bằng shader ice_pillar, màu suy ra từ cặp màu hệ của SpellSkill,
## số cột theo cấp, FX sống đúng thời gian làm chậm Boss (skill.duration_for, không ngắn hơn PRISON_MIN_DURATION),
## mờ dần ở cuối, tự dọn.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/prison_fx_test.gd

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
	var skill := book.skill_for(&"frost_prison")
	_check(skill != null and skill.effect_kind == SpellSkill.EffectKind.PRISON, "frost_prison la PRISON")
	await _test_shader_and_pillars(arsenal, fx, skill)
	await _test_lifetime_follows_chill(arsenal, fx, skill)
	await _test_fade_at_end(arsenal, fx, skill)
	await _test_palette_from_skill(arsenal, fx, skill)
	await _test_cleanup(arsenal, fx, skill)
	_finish()


func _finish() -> void:
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("prison_fx_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _trigger(arsenal: ElementalArsenal, skill: SpellSkill, level: int) -> void:
	arsenal.elemental_triggered.emit(SpellSkill.EffectKind.PRISON, level, Vector3.ZERO, Vector3(3, 0, 4), skill)


func _prison(fx: ElementalSpellFx) -> Dictionary:
	for e: Dictionary in fx._effects:
		if e.get("type") == &"prison":
			return e
	return {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _test_shader_and_pillars(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var expected := {1: 4, 2: 6, 3: 8}
	for level: int in expected:
		_trigger(arsenal, skill, level)
		await _frames(2)
		var e := _prison(fx)
		_check(not e.is_empty(), "PRISON cap %d tao 1 hieu ung" % level)
		if e.is_empty():
			continue
		_check((e["pillars"] as Array).size() == expected[level], "cap %d co %d cot (%d)" % [level, expected[level], (e["pillars"] as Array).size()])
		if level == 3:
			var mat := e["pillar_mat"] as ShaderMaterial
			_check(mat != null, "cot bang la ShaderMaterial")
			if mat != null:
				var names: Array = []
				for u: Dictionary in mat.shader.get_shader_uniform_list():
					names.append(u["name"])
				for key in ["tint", "accent", "intensity", "fade", "seed", "pillar_height"]:
					_check(key in names, "shader ice_pillar co uniform %s (shader bien dich)" % key)
				_check(is_equal_approx(_num(mat, "pillar_height"), ElementalSpellFx.PRISON_PILLAR_HEIGHT), "pillar_height = PRISON_PILLAR_HEIGHT")
				var first := (e["pillars"] as Array)[0] as MeshInstance3D
				_check(first.material_override == mat, "cot dung vat lieu shader bang")
		arsenal.cleared.emit()
		await _frames(1)


func _test_lifetime_follows_chill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	for level in [1, 3]:
		_trigger(arsenal, skill, level)
		await _frames(2)
		var e := _prison(fx)
		var want := maxf(skill.duration_for(level), ElementalSpellFx.PRISON_MIN_DURATION)
		_check(not e.is_empty() and absf(float(e["duration"]) - want) < EPS, "cap %d: FX song %.2f s (bang thoi gian lam cham)" % [level, want])
		arsenal.cleared.emit()
		await _frames(1)
	var short := skill.duplicate() as SpellSkill
	short.effect_duration_levels = PackedFloat32Array([0.4, 0.4, 0.4])
	_trigger(arsenal, short, 1)
	await _frames(2)
	var s := _prison(fx)
	_check(not s.is_empty() and absf(float(s["duration"]) - ElementalSpellFx.PRISON_MIN_DURATION) < EPS, "thoi gian ngan hon san thi lay PRISON_MIN_DURATION")
	arsenal.cleared.emit()
	await _frames(1)


func _test_fade_at_end(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var quick := skill.duplicate() as SpellSkill
	quick.effect_duration_levels = PackedFloat32Array([1.6, 1.6, 1.6])
	_trigger(arsenal, quick, 3)
	await _frames(20)
	var e := _prison(fx)
	_check(not e.is_empty(), "van con sau 0.33 s")
	if e.is_empty():
		return
	var mat := e["pillar_mat"] as ShaderMaterial
	_check(is_equal_approx(_num(mat, "fade"), 1.0), "giua thoi gian chua mo (fade %.3f)" % _num(mat, "fade"))
	await _frames(int((1.6 - ElementalSpellFx.PRISON_FADE_TIME * 0.5) * 60.0) - 20)
	e = _prison(fx)
	_check(not e.is_empty(), "van con trong cua so mo dan")
	if not e.is_empty():
		var f := _num(e["pillar_mat"] as ShaderMaterial, "fade")
		_check(f > 0.0 and f < 1.0, "mo dan o cuoi (fade %.3f)" % f)
		_check(_num(e["ring_mat"] as ShaderMaterial, "intensity") < ElementalSpellFx.PRISON_RING_INTENSITY, "vong rune cung mo dan")
	await _frames(30)
	_check(fx._effects.is_empty(), "PRISON tu het han")


func _test_palette_from_skill(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	var gold := skill.duplicate() as SpellSkill
	gold.color_main = Color(1.0, 0.7, 0.1)
	gold.color_accent = Color(1.0, 0.95, 0.7)
	_trigger(arsenal, gold, 2)
	await _frames(2)
	var e := _prison(fx)
	if e.is_empty():
		_check(false, "PRISON mau khac tao hieu ung")
		return
	var mat := e["pillar_mat"] as ShaderMaterial
	_check(_col(mat, "tint").is_equal_approx(gold.color_main), "tint lay tu color_main cua skill")
	_check(_col(mat, "accent").is_equal_approx(gold.color_accent), "accent lay tu color_accent cua skill")
	arsenal.cleared.emit()
	await _frames(1)


func _test_cleanup(arsenal: ElementalArsenal, fx: ElementalSpellFx, skill: SpellSkill) -> void:
	_trigger(arsenal, skill, 3)
	await _frames(3)
	var e := _prison(fx)
	var node := e.get("root") as Node if not e.is_empty() else null
	_check(node != null and is_instance_valid(node), "PRISON co node goc")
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
