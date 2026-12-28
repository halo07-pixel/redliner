extends "res://tests/test_base.gd"
## Test Đại kiếm Đợt B:
## 1) Tụ lực: giữ chuột trái >= 0,22 s -> vào HeavyCharge (khóa di chuyển), hủy được bằng Q, nhả ra bổ 2.4x + heavy_smashed (35 thể lực).
## 2) Chém đà: từ chạy bứt (is_rushing) bấm chuột trái -> trượt 2-3 m, chém 1.5x (25 thể lực), nối tiếp được đòn 2.

var _player: CharacterBody3D
var _tree: AnimationTree
var _combat: PlayerCombat
var _smashed_count: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _state() -> StringName:
	return (_tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback).get_current_node()


func _press_attack(pressed: bool) -> void:
	if pressed:
		Input.action_press("attack")
	else:
		Input.action_release("attack")
	var ev := InputEventAction.new()
	ev.action = &"attack"
	ev.pressed = pressed
	_combat._unhandled_input(ev)


func _run() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	var boss := director.boss as Boss
	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	_combat = _player.get_node("Combat")
	var inventory: Inventory = _player.get_node("Inventory")
	var stamina: Stamina = _player.get_node("Stamina")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(15)

	_combat.heavy_smashed.connect(func(_o: Vector3, _d: Vector3, _p: float) -> void: _smashed_count += 1)
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.0, -2.0)

	# 1. Tụ lực rồi hủy bằng Q.
	_press_attack(true)
	await _frames(28)
	_check(_combat.is_gs_charging() and _player.is_gs_charging(), "Giữ chuột trái >= 0,22 s: vào pha Tụ lực")
	_check(_state() == &"HeavyCharge", "Tụ lực: animation chuyển sang HeavyCharge (đang %s)" % _state())
	var pos0 := _player.global_position
	Input.action_press("move_right")
	await _frames(10)
	_check(_player.global_position.distance_to(pos0) < 0.08, "Tụ lực: khóa di chuyển")
	Input.action_release("move_right")
	Input.action_press("roll")
	await _frames(3)
	Input.action_release("roll")
	_press_attack(false)
	_check(not _combat.is_gs_charging() and not _player.is_gs_charging(), "Q hủy tụ lực")
	await _frames(45)

	# 2. Tụ lực rồi nhả chuột trái -> bổ nặng Lv1 (1.6x) + heavy_smashed.
	_player.global_position = Vector3(0.0, 0.0, 0.0)
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(0.0, 0.0, -1.9)
	var stam0 := stamina.current
	var hp0 := boss.health.current
	_smashed_count = 0
	_press_attack(true)
	await _frames(20)
	_check(_combat.is_gs_charging(), "Vào tụ lực lần 2")
	_press_attack(false)
	await _frames(28)
	_check(absf((hp0 - boss.health.current) - 18.0 * _combat.GS_CHARGE_MULTS[0]) < 1.0,
		"Bổ tụ lực Lv1 gây 1.6x sát thương (mất %.1f)" % (hp0 - boss.health.current))
	_check(_smashed_count == 1, "Bổ tụ lực kích hoạt heavy_smashed")
	_check(absf((stam0 - stamina.current) - _combat.GS_CHARGE_STAMINA) < 1.5,
		"Bổ tụ lực tốn 35 thể lực (mất %.1f)" % (stam0 - stamina.current))
	await _frames(120)

	# 3. Chém đà từ chạy bứt (is_rushing).
	_player.global_position = Vector3(0.0, 0.0, 8.0)
	_player.get_node("Body").rotation.y = 0.0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	Input.action_press("roll")
	await _frames(4)
	Input.action_release("roll")
	await _frames(30)
	_check(_player.is_rushing(), "Đã vào chạy bứt trước khi chém đà")

	var rush_pos := _player.global_position
	boss.global_position = rush_pos + Vector3(0.0, 0.0, -2.6)
	hp0 = boss.health.current
	stam0 = stamina.current
	_press_attack(true)
	Input.action_release("move_forward")
	Input.action_release("sprint")
	await _frames(2)
	_press_attack(false)
	await _frames(24)
	var slide_dist := _player.global_position.distance_to(rush_pos)
	_check(slide_dist >= 1.8 and slide_dist <= 3.6, "Chém đà trượt tới ~2-3 m (%.2f m)" % slide_dist)
	_check(absf((hp0 - boss.health.current) - 18.0 * _combat.GS_DASH_MULT) < 1.0,
		"Chém đà gây 1.5x sát thương (mất %.1f)" % (hp0 - boss.health.current))
	_check(absf((stam0 - stamina.current) - _combat.GS_DASH_STAMINA) < 1.5,
		"Chém đà tốn 25 thể lực (mất %.1f)" % (stam0 - stamina.current))

	# Nối tiếp đòn 2 sau chém đà.
	await _frames(6)
	_press_attack(true)
	await _frames(2)
	_press_attack(false)
	await _frames(4)
	_check(bool(_tree.get("parameters/Slash2Shot/active")), "Sau chém đà nối tiếp được đòn 2")

	world.queue_free()
	await _frames(2)
	print("greatsword_charge_dash_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
