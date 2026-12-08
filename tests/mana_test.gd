extends SceneTree
## Test Mana. Chạy: godot --headless -s tests/mana_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0
var _changed_count: int = 0
var _last_current: float = -1.0
var _last_max: float = -1.0


func _initialize() -> void:
	await process_frame
	var m := Mana.new()
	m.max_mana = 100.0
	m.regen_rate = 8.0
	m.regen_delay = 1.5
	m.changed.connect(_on_changed)
	root.add_child(m)
	m.current = m.max_mana  # _ready của node thêm vào root chưa chắc đã chạy ở đây
	_check(m.current == 100.0, "day mana luc dau")

	var before := _changed_count
	_check(m.try_use(30.0) and m.current == 70.0, "tru 30")
	_check(_changed_count == before + 1 and _last_current == 70.0 and _last_max == 100.0, "phat changed khi tru")

	_check(not m.try_use(80.0) and m.current == 70.0, "thieu mana thi tu choi va khong tru")
	before = _changed_count
	m.try_use(80.0)
	_check(_changed_count == before, "tu choi khong phat changed")
	_check(m.try_use(70.0) and m.current == 0.0, "du chinh xac thi xuong 0")
	_check(not m.try_use(1.0) and m.current == 0.0, "het mana thi tu choi, khong am")
	_check(m.try_use(0.0), "chi phi 0 luon duoc")

	m.tick(1.0)
	_check(m.current == 0.0, "trong thoi gian cho chua hoi")
	m.tick(0.5)
	m.tick(1.0)
	_check(is_equal_approx(m.current, 8.0), "het cho thi hoi theo regen_rate")
	m.tick(100.0)
	_check(m.current == 100.0, "hoi khong vuot toi da")

	m.try_use(60.0)
	m.refund(20.0)
	_check(is_equal_approx(m.current, 60.0), "refund cong lai")
	m.refund(500.0)
	_check(m.current == 100.0, "refund khong vuot toi da")
	m.refund(-10.0)
	_check(m.current == 100.0, "refund am bi bo qua")

	m.apply_stats(150.0, 10.0)
	_check(m.max_mana == 150.0 and m.regen_rate == 10.0, "apply_stats doi max va hoi")
	_check(_last_max == 150.0, "apply_stats phat changed voi max moi")
	m.apply_stats(50.0, 10.0)
	_check(m.current == 50.0, "giam max thi current bi cat")
	m.apply_stats(0.0, -5.0)
	_check(m.max_mana >= 0.0 and m.regen_rate >= 0.0 and m.current >= 0.0, "apply_stats khong ra gia tri am")

	await _test_with_loadout()

	print("Mana test: %s" % ("OK" if _failures == 0 else "%d loi" % _failures))
	quit(0 if _failures == 0 else 1)


func _test_with_loadout() -> void:
	var hat := ItemData.new()
	hat.id = &"hat"
	hat.socket = &"head"
	var up := StatModifier.new()
	up.stat = StatModifier.Stat.MAX_MANA
	up.op = StatModifier.Op.ADD
	up.value = 20.0
	var regen := StatModifier.new()
	regen.stat = StatModifier.Stat.MANA_REGEN
	regen.op = StatModifier.Op.MULTIPLY
	regen.value = 2.0
	hat.modifiers = [up, regen]
	var inv := Inventory.new()
	inv.starting_items = [hat]
	root.add_child(inv)
	var loadout := Loadout.new()
	loadout.inventory = inv
	root.add_child(loadout)
	var m := Mana.new()
	m.loadout = loadout
	root.add_child(m)
	await process_frame
	_check(m.max_mana == 100.0 and m.current == 100.0, "chua mac mu: mana goc")
	_check(inv.move(&"bag", 0, &"equip", &"head"), "mac mu mana")
	_check(m.max_mana == 120.0 and m.regen_rate == 16.0, "mac mu: toi da 120, hoi x2")
	_check(m.current == 100.0, "mac mu: current giu nguyen")
	_check(inv.move(&"equip", &"head", &"bag", 0), "thao mu")
	_check(m.max_mana == 100.0 and m.regen_rate == 8.0, "thao mu: ve nhu cu")


func _on_changed(current: float, maximum: float) -> void:
	_changed_count += 1
	_last_current = current
	_last_max = maximum


func _check(ok: bool, name: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", name)
