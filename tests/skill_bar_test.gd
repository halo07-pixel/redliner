extends SceneTree
## Test SkillBar (5 ô phím 1-5). Chạy: godot --headless -s tests/skill_bar_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _changed: int = 0


func _initialize() -> void:
	await process_frame
	var a := _skill(&"a")
	var b := _skill(&"b")
	var c := _skill(&"c")
	var book := SpellBook.new()
	book.catalog = [a, b, c]
	book.starting_known = [&"a", &"b"]
	root.add_child(book)
	var bar := SkillBar.new()
	bar.book = book
	bar.changed.connect(func() -> void: _changed += 1)
	root.add_child(bar)
	await process_frame

	_check(SkillBar.SLOT_COUNT == 5, "co 5 o")
	_check(bar.skill_at(0) == a and bar.skill_at(1) == b, "phep khoi dau tu dien o trong theo thu tu")
	_check(bar.skill_at(2) == null and bar.skill_at(4) == null, "o con lai rong")
	_check(bar.skill_at(-1) == null and bar.skill_at(5) == null, "o ngoai khoang tra null")

	var before := _changed
	_check(bar.assign(2, &"a"), "chuyen a sang o 3")
	_check(_changed == before + 1, "assign phat changed")
	_check(bar.skill_at(2) == a and bar.skill_at(0) == null, "a roi o cu (moi phep toi da mot o)")

	_check(bar.assign(1, &"a"), "gan a vao o dang co b")
	_check(bar.skill_at(1) == a and bar.skill_at(2) == b, "hai phep doi cho")

	before = _changed
	_check(bar.assign(1, &"a"), "gan lai dung o cu van true")
	_check(_changed == before, "khong doi gi thi khong phat changed")

	_check(not bar.assign(0, &"c"), "phep chua hoc khong gan duoc")
	_check(not bar.assign(5, &"a") and not bar.assign(-1, &"a"), "o ngoai khoang bi tu choi")
	_check(not bar.assign(0, &"zzz"), "id la bi tu choi")

	_check(bar.unassign(1), "bo gan o 2")
	_check(bar.skill_at(1) == null and bar.skill_at(2) == b, "bo gan chi xoa o do")
	_check(not bar.unassign(1), "bo gan o rong tra false")

	_check(book.learn(&"c"), "hoc phep c")
	_check(bar.skill_at(0) == c, "phep moi hoc tu dien o trong dau tien")
	_check(bar.id_at(0) == &"c" and bar.id_at(4) == &"", "id_at tra id hoac rong")

	print("skill_bar_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _skill(id: StringName) -> SpellSkill:
	var s := SpellSkill.new()
	s.id = id
	return s


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
