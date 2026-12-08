extends SceneTree
## Test Loadout và StatModifier, không cần giao diện. Chạy: godot --headless -s tests/loadout_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _changed: int = 0


func _initialize() -> void:
	await process_frame
	var baton := _item(&"baton", &"hand_right", 10.0, true)
	var staff := _item(&"staff", &"hand_left", 4.0, true)
	var torch := _item(&"torch", &"hand_right", 0.0, false)
	var hat := _item(&"hat", &"head", 0.0, false)
	hat.modifiers = [_mod(StatModifier.Stat.MAX_MANA, StatModifier.Op.ADD, 20.0)]
	var belt := _item(&"belt", &"hip_left", 0.0, false)
	belt.modifiers = [
		_mod(StatModifier.Stat.MAX_MANA, StatModifier.Op.ADD, 10.0),
		_mod(StatModifier.Stat.MAX_MANA, StatModifier.Op.MULTIPLY, 1.5),
	]
	var ring := _item(&"ring", &"hip_right", 0.0, false)
	ring.modifiers = [_mod(StatModifier.Stat.MAX_MANA, StatModifier.Op.MULTIPLY, 2.0)]

	var inv := Inventory.new()
	inv.starting_items = [baton, staff, torch, hat, belt, ring]
	root.add_child(inv)
	var loadout := Loadout.new()
	loadout.inventory = inv
	loadout.changed.connect(func() -> void: _changed += 1)
	root.add_child(loadout)
	await process_frame

	_check(loadout.main_weapon() == null and not loadout.can_cast(), "tay khong: khong vu khi, khong niem phep")
	_check(loadout.stat(StatModifier.Stat.MAX_MANA, 100.0) == 100.0, "khong modifier ra gia tri goc")

	var before := _changed
	_check(inv.move(&"bag", 0, &"equip", &"hand_right"), "mac gay tay phai")
	_check(_changed == before + 1, "mac do phat changed")
	_check(loadout.main_weapon() == baton and loadout.can_cast(), "mac gay: vu khi chinh va niem duoc")

	var snap_weapon := loadout.main_weapon()
	_check(inv.move(&"bag", 1, &"equip", &"hand_left"), "mac gay phu tay trai")
	_check(loadout.main_weapon() == baton, "tay phai uu tien truoc tay trai")
	_check(snap_weapon == baton, "anh cu khong doi")

	_check(inv.move(&"equip", &"hand_right", &"bag", 0), "thao gay tay phai")
	_check(loadout.main_weapon() == staff and loadout.can_cast(), "con gay tay trai: dung gay tay trai")
	_check(inv.move(&"equip", &"hand_left", &"bag", 1), "thao gay tay trai")
	_check(loadout.main_weapon() == null and not loadout.can_cast(), "thao het gay: het danh va niem")

	_check(inv.move(&"bag", 2, &"equip", &"hand_right"), "mac den (khong sat thuong, khong enables_casting)")
	_check(loadout.main_weapon() == null and not loadout.can_cast(), "den khong phai vu khi, khong niem duoc")
	_check(inv.move(&"equip", &"hand_right", &"bag", 2), "thao den")

	_check(inv.move(&"bag", 3, &"equip", &"head"), "mac mu")
	_check(is_equal_approx(loadout.stat(StatModifier.Stat.MAX_MANA, 100.0), 120.0), "mu ma +20: 120")
	_check(loadout.stat(StatModifier.Stat.MANA_REGEN, 8.0) == 8.0, "chi so khac khong doi")
	_check(inv.move(&"bag", 4, &"equip", &"hip_left"), "mac day hong")
	_check(is_equal_approx(loadout.stat(StatModifier.Stat.MAX_MANA, 100.0), (100.0 + 20.0 + 10.0) * 1.5), "cong truoc roi nhan: (100+30)*1.5")
	_check(inv.move(&"bag", 5, &"equip", &"hip_right"), "mac nhan 2")
	_check(is_equal_approx(loadout.stat(StatModifier.Stat.MAX_MANA, 100.0), 130.0 * 1.5 * 2.0), "nhieu nhan: tich")
	_check(inv.move(&"equip", &"head", &"bag", 3), "thao mu")
	_check(is_equal_approx(loadout.stat(StatModifier.Stat.MAX_MANA, 100.0), 110.0 * 3.0), "thao mu: bo phan +20")

	print("loadout_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _item(id: StringName, socket: StringName, damage: float, casts: bool) -> ItemData:
	var item := ItemData.new()
	item.id = id
	item.socket = socket
	item.damage = damage
	item.enables_casting = casts
	if casts:
		item.equip_slots = [&"hand_right", &"hand_left"]
	elif damage <= 0.0 and socket == &"hand_right":
		item.equip_slots = [&"hand_right", &"hand_left"]
	return item


func _mod(stat: StatModifier.Stat, op: StatModifier.Op, value: float) -> StatModifier:
	var m := StatModifier.new()
	m.stat = stat
	m.op = op
	m.value = value
	return m


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
