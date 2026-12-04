extends SceneTree
## Test logic Inventory, không cần giao diện. Chạy: godot --headless -s tests/inventory_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0


func _initialize() -> void:
	var baton: ItemData = load("res://data/items/baton.tres")
	var flash: ItemData = load("res://data/items/flashlight.tres")
	var hat: ItemData = load("res://data/items/hat.tres")
	var pack: ItemData = load("res://data/items/backpack.tres")

	var inv := Inventory.new()
	inv.starting_items = [baton, flash, hat]
	inv.worn_items = [pack]
	root.add_child(inv)

	_check(inv.bag[0] == baton and inv.bag[1] == flash and inv.bag[2] == hat, "bag ban dau")
	_check(inv.hotbar[0] == baton and inv.hotbar[2] == hat, "hotbar ban dau")
	_check(inv.equipment.get(&"back") == pack, "ba lo mac san o lung")

	_check(not inv.move(&"bag", 2, &"equip", &"hand_left"), "mu khong mac duoc o tay")
	_check(inv.move(&"bag", 0, &"equip", &"hand_left"), "gay -> tay trai")
	_check(inv.equipment[&"hand_left"] == baton and inv.bag[0] == null, "gay roi khoi ba lo")
	_check(inv.hotbar[0] == null, "gay roi ba lo thi het gan phim")

	_check(inv.move(&"bag", 1, &"equip", &"hand_left"), "den pin doi cho gay")
	_check(inv.equipment[&"hand_left"] == flash and inv.bag[1] == baton, "doi cho khi o dich co do")

	_check(inv.move(&"bag", 2, &"equip", &"head"), "mu -> dau")
	_check(not inv.move(&"equip", &"head", &"bag", 1), "mu doi gay o ba lo bi tu choi (gay khong doi duoc dau)")
	_check(inv.equipment[&"head"] == hat and inv.bag[1] == baton, "tu choi thi khong doi gi")
	_check(not inv.can_move(&"equip", &"hand_left", &"equip", &"head"), "den pin khong dat duoc o dau")

	_check(inv.quick_transfer(&"equip", &"back"), "shift+click thao ba lo")
	_check(inv.bag[0] == pack and inv.equipment.get(&"back") == null, "ba lo ve o trong dau tien")
	_check(inv.quick_transfer(&"bag", 0), "shift+click mac lai ba lo")
	_check(inv.equipment.get(&"back") == pack, "ba lo len lung")

	_check(inv.move(&"bag", 1, &"hotbar", 1), "gan gay vao phim 2")
	_check(inv.hotbar[1] == baton, "hotbar[1] la gay")
	_check(inv.move(&"hotbar", 1, &"equip", &"hand_right"), "keo tu hotbar sang o trang bi")
	_check(inv.equipment.get(&"hand_right") == baton and inv.hotbar[1] == null, "gay len tay phai, het gan phim")

	_check(not inv.move(&"bag", 5, &"equip", &"head"), "o ba lo trong khong keo duoc")
	_check(not inv.move(&"equip", &"head", &"hotbar", 0), "do dang mac khong gan thang vao hotbar")

	print("inventory_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
