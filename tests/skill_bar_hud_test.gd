extends SceneTree
## Test logic hiển thị của SkillBarHud (trạng thái từng ô), không kiểm hình vẽ.
## Chạy: godot --headless -s tests/skill_bar_hud_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	var skill := SpellSkill.new()
	skill.id = &"beam"
	skill.mana_cost = 20.0
	skill.cooldown = 2.0
	var baton := ItemData.new()
	baton.id = &"baton"
	baton.socket = &"hand_right"
	baton.damage = 10.0
	baton.enables_casting = true
	baton.equip_slots = [&"hand_right", &"hand_left"]

	var inv := Inventory.new()
	inv.starting_items = [baton]
	root.add_child(inv)
	var loadout := Loadout.new()
	loadout.inventory = inv
	root.add_child(loadout)
	var mana := Mana.new()
	root.add_child(mana)
	var book := SpellBook.new()
	book.catalog = [skill]
	book.starting_known = [&"beam"]
	root.add_child(book)
	var bar := SkillBar.new()
	bar.book = book
	root.add_child(bar)
	var caster := SpellCaster.new()
	caster.loadout = loadout
	caster.skill_bar = bar
	caster.mana = mana
	root.add_child(caster)
	var hud := SkillBarHud.new()
	hud.bar = bar
	hud.caster = caster
	hud.loadout = loadout
	hud.mana = mana
	root.add_child(hud)
	await process_frame

	var empty := hud.slot_state(3)
	_check(empty["skill"] == null and not empty["usable"] and empty["cooldown"] == 0.0, "o rong: khong dung duoc")
	var no_staff := hud.slot_state(0)
	_check(no_staff["skill"] == skill and not no_staff["usable"], "chua mac gay: o mo")

	inv.move(&"bag", 0, &"equip", &"hand_right")
	_check(hud.slot_state(0)["usable"], "mac gay du mana: dung duoc")
	mana.current = 5.0
	_check(not hud.slot_state(0)["usable"], "thieu mana: o mo")
	mana.current = mana.max_mana

	_check(caster.begin(skill), "bat dau phep")
	caster.cancel()
	var cooling := hud.slot_state(0)
	_check(cooling["cooldown"] > 0.0 and cooling["cooldown"] <= 1.0, "dang hoi chieu: ti le trong (0,1]")
	caster.tick(5.0)
	_check(hud.slot_state(0)["cooldown"] == 0.0, "het gio: khong con hoi chieu")
	_check(hud.slot_state(-1)["skill"] == null and hud.slot_state(9)["skill"] == null, "o ngoai khoang an toan")

	_check(caster.select_slot(0) and hud.slot_state(0)["selected"], "chon o 1: HUD to sang")
	_check(not caster.select_slot(0) and not hud.slot_state(0)["selected"], "bam lai o 1: bo chon")

	print("skill_bar_hud_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
