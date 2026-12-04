extends SceneTree
## Test chọn chiêu của boss và dữ liệu chiêu. Chạy: godot --headless -s tests/boss_attack_test.gd
## Thoát với mã 0 nếu đạt hết, 1 nếu có lỗi.

var _failures: int = 0


func _initialize() -> void:
	var slam: BossAttack = load("res://data/boss/slam.tres")
	var sweep: BossAttack = load("res://data/boss/sweep.tres")
	var lunge: BossAttack = load("res://data/boss/lunge.tres")
	var combo: BossAttack = load("res://data/boss/combo.tres")
	var jump: BossAttack = load("res://data/boss/jump_slam.tres")
	var all: Array = [slam, sweep, lunge, combo, jump]

	for attack: BossAttack in all:
		_check(attack.clip != &"" and attack.id == attack.clip, "%s: co id va clip" % attack.id)
		var sorted := true
		for i in range(1, attack.hit_times.size()):
			if attack.hit_times[i] < attack.hit_times[i - 1]:
				sorted = false
		_check(sorted and attack.hit_times.size() > 0, "%s: moc don trung tang dan" % attack.id)

	_check(BossAttack.choose(all, 2.0, 1, null, 0, 0.0) == slam, "gan, giai doan 1, roll 0 -> slam")
	_check(BossAttack.choose(all, 2.0, 1, null, 0, 0.99) == sweep, "gan, giai doan 1, roll cao -> sweep")
	_check(BossAttack.choose(all, 8.0, 1, null, 0, 0.5) == lunge, "xa 8m giai doan 1 -> chi co lunge")
	_check(BossAttack.choose(all, 20.0, 2, null, 0, 0.5) == null, "qua xa -> khong chon chieu")
	_check(BossAttack.choose(all, 2.0, 1, slam, 2, 0.0) == sweep, "slam lap 2 lan thi bo ra")
	_check(BossAttack.choose(all, 2.0, 1, slam, 1, 0.0) == slam, "slam moi lap 1 lan thi van chon duoc")
	for i in 20:
		var near := BossAttack.choose(all, 2.0, 1, null, 0, i / 20.0)
		var far := BossAttack.choose(all, 8.0, 1, null, 0, i / 20.0)
		_check(near != combo and near != jump and far != jump, "giai doan 1 khong dung chieu giai doan 2")
	var far2 := BossAttack.choose(all, 8.0, 2, null, 0, 0.99)
	_check(far2 == jump, "xa 8m giai doan 2, roll cao -> nhay dap")
	_check(BossAttack.choose(all, 2.0, 2, null, 0, 0.99) == combo, "gan, giai doan 2, roll cao -> combo")

	_check(is_equal_approx(combo.damage_for_hit(2), 18.0 * 1.8) and combo.damage_for_hit(0) == 18.0, "combo: don cuoi nang hon")
	_check(slam.damage_for_hit(5) == 30.0, "khong co he so thi bang nhau")
	_check(jump.is_jump() and not slam.is_jump(), "chi jump_slam la chieu nhay")

	print("boss_attack_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)
