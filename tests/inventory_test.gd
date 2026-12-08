extends SceneTree
## Test logic Inventory (ba lô + ô trang bị), không cần giao diện.
## Chạy: godot --headless -s tests/inventory_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _equip_signals: int = 0


func _initialize() -> void:
	await process_frame
	var baton: ItemData = load("res://data/items/baton.tres")
	var flash: ItemData = load("res://data/items/flashlight.tres")
	var hat: ItemData = load("res://data/items/hat.tres")
	var pack: ItemData = load("res://data/items/backpack.tres")

	var inv := Inventory.new()
	inv.starting_items = [flash, hat]
	inv.worn_items = [pack, baton]
	inv.equipment_changed.connect(func(_s: StringName, _i: ItemData) -> void: _equip_signals += 1)
	root.add_child(inv)
	await process_frame

	_check(inv.bag[0] == flash and inv.bag[1] == hat and inv.bag[2] == null, "bag ban dau")
	_check(inv.equipment.get(&"back") == pack, "ba lo mac san o lung")
	_check(inv.equipment.get(&"hand_right") == baton, "gay mac san o tay phai")
	_check(_equip_signals == 2, "phat equipment_changed cho do mac san")

	_check(not inv.move(&"bag", 1, &"equip", &"hand_left"), "mu khong mac duoc o tay")
	_check(inv.move(&"bag", 0, &"equip", &"hand_left"), "den pin -> tay trai")
	_check(inv.equipment[&"hand_left"] == flash and inv.bag[0] == null, "den pin roi khoi ba lo")

	_check(inv.move(&"equip", &"hand_right", &"bag", 0), "thao gay ve o trong")
	_check(inv.equipment.get(&"hand_right") == null and inv.bag[0] == baton, "gay ve ba lo, tay phai trong")
	_check(inv.move(&"bag", 0, &"equip", &"hand_left"), "gay doi cho den pin o tay trai")
	_check(inv.equipment[&"hand_left"] == baton and inv.bag[0] == flash, "doi cho khi o dich co do")

	_check(inv.move(&"bag", 1, &"equip", &"head"), "mu -> dau")
	_check(not inv.move(&"equip", &"head", &"bag", 0), "mu doi den pin o ba lo bi tu choi (den pin khong doi duoc dau)")
	_check(inv.equipment[&"head"] == hat and inv.bag[0] == flash, "tu choi thi khong doi gi")
	_check(not inv.can_move(&"equip", &"hand_left", &"equip", &"head"), "gay khong dat duoc o dau")

	_check(inv.quick_transfer(&"equip", &"back"), "shift+click thao ba lo")
	_check(inv.bag[1] == pack and inv.equipment.get(&"back") == null, "ba lo ve o trong dau tien")
	_check(inv.quick_transfer(&"bag", 1), "shift+click mac lai ba lo")
	_check(inv.equipment.get(&"back") == pack, "ba lo len lung")

	_check(inv.quick_transfer(&"equip", &"hand_left"), "shift+click thao gay")
	_check(inv.equipment.get(&"hand_left") == null, "tay trai trong sau khi thao")
	_check(inv.quick_transfer(&"bag", inv.bag.find(baton)), "shift+click mac gay lai")
	_check(inv.equipment.get(&"hand_right") == baton, "gay len tay phai (o trong uu tien)")

	_check(not inv.move(&"bag", 5, &"equip", &"head"), "o ba lo trong khong keo duoc")
	_check(inv.item_at(&"hotbar", 0) == null, "khong con loai o hotbar")
	_check(not inv.can_move(&"bag", 0, &"hotbar", 0), "khong keo vao hotbar duoc nua")

	print("inventory_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
