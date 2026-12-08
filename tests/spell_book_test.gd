extends SceneTree
## Test SpellBook (phép đã học). Chạy: godot --headless -s tests/spell_book_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _learned: Array[StringName] = []


func _initialize() -> void:
	await process_frame
	var a := _skill(&"a")
	var b := _skill(&"b")
	var c := _skill(&"c")
	var book := SpellBook.new()
	book.catalog = [a, b, c]
	book.starting_known = [&"a"]
	book.learned.connect(func(skill: SpellSkill) -> void: _learned.append(skill.id))
	root.add_child(book)
	await process_frame

	_check(book.is_known(&"a"), "phep khoi dau da hoc")
	_check(not book.is_known(&"b"), "phep chua hoc")
	_check(book.known_skills() == [a], "danh sach da hoc chi co a")
	_check(_learned == [&"a"], "phep khoi dau phat learned")

	_check(book.learn(&"b"), "hoc phep co trong catalog")
	_check(book.is_known(&"b") and _learned == [&"a", &"b"], "hoc xong: biet va phat learned")
	_check(not book.learn(&"b"), "hoc lai bi tu choi")
	_check(_learned.size() == 2, "hoc lai khong phat learned")
	_check(not book.learn(&"zzz"), "id ngoai catalog bi tu choi")
	_check(not book.is_known(&"zzz"), "id ngoai catalog khong duoc coi la da hoc")
	_check(book.known_skills() == [a, b], "thu tu hoc giu nguyen")
	_check(book.skill_for(&"c") == c and book.skill_for(&"zzz") == null, "skill_for tra phep trong catalog")

	print("spell_book_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _skill(id: StringName) -> SpellSkill:
	var s := SpellSkill.new()
	s.id = id
	return s


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
