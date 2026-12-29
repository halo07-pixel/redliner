extends "res://tests/test_base.gd"
## Test Đại kiếm Đợt D:
## 1) Rage: tích, tiêu, tụt sau 6 s ngoài giao tranh, reset khi reset_encounter()
## 2) HUD đại kiếm hiện khi cầm đại kiếm, ẩn khi cầm gậy; SpellCaster nhường phím 1-2
## 3) Phím 1 (Chém Xoay): 40 Nộ, 25 thể lực, 2 nhịp quanh người 1.35x, SpinShot
## 4) Phím 2 (Lao Đâm): 50 Nộ, 30 thể lực, lao tới và đâm 2.6x, ThrustShot.

var _player: CharacterBody3D
var _tree: AnimationTree


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _run() -> void:
	_test_rage_unit()
	await _test_skills_and_hud()
	print("greatsword_rage_skills_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _test_rage_unit() -> void:
	var r := Rage.new()
	_check(r.current == 0.0, "Rage khởi đầu 0")
	r.add(30.0)
	_check(is_equal_approx(r.current, 30.0), "Rage tích 30")
	_check(not r.try_use(40.0) and is_equal_approx(r.current, 30.0), "Không đủ Nộ thì từ chối và không trừ")
	_check(r.try_use(20.0) and is_equal_approx(r.current, 10.0), "Đủ Nộ thì trừ đúng")
	r.tick(5.0)
	_check(is_equal_approx(r.current, 10.0), "Chưa tới 6 s chưa tụt Nộ")
	r.tick(1.5)
	_check(r.current < 10.0, "Qua 6 s bắt đầu tụt Nộ (con %.1f)" % r.current)
	r.reset()
	_check(r.current == 0.0, "Rage reset về 0")
	r.free()


func _test_skills_and_hud() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	var boss := director.boss as Boss
	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	var inventory: Inventory = _player.get_node("Inventory")
	var stamina: Stamina = _player.get_node("Stamina")
	var rage: Rage = _player.get_node("Rage")
	var skills: GreatswordSkills = _player.get_node("GreatswordSkills")
	var caster: SpellCaster = _player.get_node("Spell")
	var sword_guard: SwordGuard = _player.get_node("SwordGuard")
	var gs_hud: Control = _player.get_node("UI/GreatswordHud")
	var skill_hud: Control = _player.get_node("UI/SkillBarHud")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(5)

	_check(not gs_hud.visible and skill_hud.visible, "Cầm gậy: ẩn GreatswordHud, hiện SkillBarHud")
	_check(not skills.try_use(GreatswordSkills.SkillId.WHIRLWIND), "Cầm gậy: không dùng được kỹ năng đại kiếm")

	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(15)
	_check(gs_hud.visible and not skill_hud.visible, "Cầm đại kiếm: hiện GreatswordHud, ẩn SkillBarHud")

	# Nhường phím 1: SpellCaster không chọn slot khi cầm đại kiếm.
	var ev1 := InputEventAction.new()
	ev1.action = &"skill_1"
	ev1.pressed = true
	caster._unhandled_input(ev1)
	_check(caster.selected_slot == -1, "Cầm đại kiếm: SpellCaster bỏ qua phím 1")

	# Tích Nộ qua đòn đánh trúng & parry.
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.0, -1.8)
	var atk := InputEventAction.new()
	atk.action = &"attack"
	atk.pressed = true
	_player.get_node("Combat")._unhandled_input(atk)
	await _frames(26)
	_check(rage.current >= 12.0, "Đánh trúng bằng đại kiếm tích Nộ (%.1f)" % rage.current)
	await _frames(45)

	var rage_before_parry := rage.current
	Input.action_press("defense")
	await _frames(2)
	var p_hurt := _player.get_node("Hurtbox") as Hurtbox
	p_hurt.hit(30.0, Vector3.BACK * 4.0, boss)
	Input.action_release("defense")
	_check(sword_guard.was_parried() and rage.current >= rage_before_parry + 20.0,
		"Parry kiếm tích thêm 20 Nộ (%.1f -> %.1f)" % [rage_before_parry, rage.current])

	# Đủ 40 Nộ -> Phím 1: Chém Xoay (2 nhịp quanh người).
	rage.add(20.0)
	var r0 := rage.current
	var s0 := stamina.current
	var hp0 := boss.health.current
	boss.global_position = _player.global_position + Vector3(1.8, 0.0, 0.0)
	_check(skills.try_use(GreatswordSkills.SkillId.WHIRLWIND), "Kích hoạt Chém Xoay thành công")
	await _frames(4)
	_check(bool(_tree.get("parameters/SpinShot/active")), "Chém Xoay phát clip SpinShot")
	_check(absf((r0 - rage.current) - 40.0) < 0.5, "Chém Xoay tốn 40 Nộ")
	_check(absf((s0 - stamina.current) - 25.0) < 1.5, "Chém Xoay tốn 25 thể lực")
	await _frames(35)
	_check(absf((hp0 - boss.health.current) - 18.0 * GreatswordSkills.WHIRLWIND_MULT * 2.0) < 1.5,
		"Chém Xoay đánh 2 nhịp 1.35x quanh người (mất %.1f)" % (hp0 - boss.health.current))
	_check(skills.cooldown_left(GreatswordSkills.SkillId.WHIRLWIND) > 0.0, "Chém Xoay vào hồi chiêu")
	await _frames(15)

	# Đủ 50 Nộ -> Phím 2: Lao Đâm.
	rage.add(60.0)
	_player.global_position = Vector3(0.0, 0.0, 8.0)
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.0, 3.0)
	r0 = rage.current
	s0 = stamina.current
	hp0 = boss.health.current
	var pos0 := _player.global_position
	_check(skills.try_use(GreatswordSkills.SkillId.THRUST), "Kích hoạt Lao Đâm thành công")
	await _frames(4)
	_check(bool(_tree.get("parameters/ThrustShot/active")), "Lao Đâm phát clip ThrustShot")
	await _frames(26)
	_check(_player.global_position.distance_to(pos0) > 2.5,
		"Lao Đâm phóng tới trước (%.2f m)" % _player.global_position.distance_to(pos0))
	_check(absf((r0 - rage.current) - 50.0) < 0.5, "Lao Đâm tốn 50 Nộ")
	_check(boss.health.current < hp0, "Lao Đâm trúng Boss gây sát thương (%.1f)" % (hp0 - boss.health.current))

	# reset_encounter() phải reset Rage về 0.
	director.reset_encounter()
	await _frames(4)
	_check(rage.current == 0.0, "reset_encounter() đặt Rage về 0")

	world.queue_free()
	await _frames(2)
