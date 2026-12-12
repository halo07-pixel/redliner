extends SceneTree
## Test chuỗi phím của phép và dữ liệu. Chạy: godot --headless -s tests/rune_sequence_test.gd

var _failures: int = 0


func _initialize() -> void:
	_test_rules()
	_test_effective()
	_test_catalog()
	_test_real_data()
	print("RuneSequence test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(1 if _failures > 0 else 0)


func _test_rules() -> void:
	var pool := KeyPool.new()
	_check(pool.keys() == PackedInt32Array([KEY_Z, KEY_X, KEY_V, KEY_B, KEY_G, KEY_C]), "bo mac dinh Z X V B G C")
	_check(RuneSequence.error_for("ZZ") == "" and RuneSequence.error_for("ZXVBGCZX") == "", "dai 2 va 8 hop le")
	_check(RuneSequence.error_for("ZC") == "" and RuneSequence.error_for("CCX") == "", "phim C hop le")
	_check(not pool.has(KEY_F), "F khong nam trong bo")
	_check(not KeyPool.new([KEY_Z, KEY_F]).has(KEY_F), "F bi chan du duoc dua vao")
	_check(KeyPool.FORBIDDEN_KEYS.has(KEY_F), "F nam trong FORBIDDEN_KEYS")
	_check(RuneSequence.error_for("ZF") != "", "chuoi co F bi tu choi")
	for bad in ["", "Z", "ZXVBGCZXV", "ZQ", "Z X", "ZF", "Z1"]:
		_check(RuneSequence.error_for(bad) != "" and RuneSequence.keys_for(bad).is_empty(), "tu choi '%s'" % bad)
	_check(RuneSequence.keys_for(" zzx ") == PackedInt32Array([KEY_Z, KEY_Z, KEY_X]), "chu thuong va lap phim")


func _test_effective() -> void:
	_check(RuneSequence.effective("ZXV", false) == "ZXV", "tat toan Z: giu nguyen")
	_check(RuneSequence.effective("ZXV", true) == "ZZZ", "bat toan Z: ZXV thanh ZZZ")
	_check(RuneSequence.effective(" zzxvxb ", true) == "ZZZZZZ", "chuan hoa roi doi: do dai giu nguyen")
	_check(RuneSequence.effective("zx", false) == "ZX", "tat: van chuan hoa chu hoa")
	_check(RuneSequence.effective("ZX", true).length() == 2 and RuneSequence.error_for(RuneSequence.effective("ZXVBGCZX", true)) == "", "chuoi doi van hop le, dai 8")
	_check(RuneSequence.effective("ZF", true) == "ZF", "chuoi loi khong bi che loi (van de error_for bao)")
	_check(RuneSequence.effective("", true) == "", "chuoi rong van rong")
	_check(RuneSequence.keys_for(RuneSequence.effective("ZXVB", true)) == PackedInt32Array([KEY_Z, KEY_Z, KEY_Z, KEY_Z]), "keys_for ra 4 phim Z")
	var profile := ChallengeProfile.new()
	var a := _skill(&"a", "ZX", profile)
	var b := _skill(&"b", "ZV", profile)
	_check(RuneSequence.catalog_errors([a, b]).is_empty(), "kiem trung tren chuoi goc: ZX va ZV khac nhau du ca hai thanh ZZ")


func _test_catalog() -> void:
	var profile := ChallengeProfile.new()
	_check(RuneSequence.catalog_errors([_skill(&"a", "ZX", profile), _skill(&"b", "ZXV", profile)]).is_empty(), "khac chuoi thi on")
	_check(RuneSequence.catalog_errors([_skill(&"a", "ZX", profile), _skill(&"b", "zx", profile)]).size() == 1, "trung chuoi bi bao")
	_check(RuneSequence.catalog_errors([_skill(&"a", "", profile)]).size() == 1, "co challenge ma thieu chuoi")
	_check(RuneSequence.catalog_errors([_skill(&"a", "ZX", null)]).size() == 1, "co chuoi ma thieu challenge")
	_check(RuneSequence.catalog_errors([_skill(&"a", "", null), null]).is_empty(), "phep kieu cu bo qua")


func _test_real_data() -> void:
	var skills: Array = []
	for file in DirAccess.get_files_at("res://data/skills"):
		if file.ends_with(".tres"):
			skills.append(load("res://data/skills/" + file))
	_check(skills.size() >= 2, "doc duoc phep")
	var errors := RuneSequence.catalog_errors(skills)
	_check(errors.is_empty(), "du lieu phep hop le: %s" % ", ".join(errors))
	_check(skills.all(func(s: SpellSkill) -> bool: return s.challenge != null), "phep nao cung co chuoi")
	var lifetimes: Array = []
	for name in ["tier1_small", "tier2_medium", "tier3_grand"]:
		var profile: ChallengeProfile = load("res://data/challenges/%s.tres" % name)
		lifetimes.append(profile.glyph_lifetime)
		_check(profile.level3_ratio == 0.35 and profile.level2_ratio == 0.65, "nguong cap trong du lieu")
	_check(lifetimes == [1.6, 1.3, 1.0], "thoi gian song theo tang: %s" % [lifetimes])


func _skill(id: StringName, sequence: String, profile: ChallengeProfile) -> SpellSkill:
	var skill := SpellSkill.new()
	skill.id = id
	skill.sequence = sequence
	skill.challenge = profile
	return skill


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)
