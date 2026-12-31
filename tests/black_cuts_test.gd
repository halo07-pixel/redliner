extends "res://tests/test_base.gd"
## Phán Quyết: đòn nhẹ đại kiếm để vết trên boss, đòn kết kích nổ đúng sát thương sau một nhịp,
## tối đa 4 vết, vết tự tan, gậy baton không để vết.

var _player: CharacterBody3D
var _combat: PlayerCombat
var _cuts: BlackCuts
var _fx: BlackCutsFx
var _boss: Boss
var _events: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _place() -> void:
	_boss.global_position = Vector3(0.0, 0.0, -1.9)
	_player.global_position = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0


## Vung đòn `step` và chờ tới lúc boss mất máu (tối đa 60 khung).
func _strike(step: int) -> void:
	_player.get_node("Stamina").restore(100.0)
	_place()
	await _frames(2)
	var before := _boss.health.current
	_combat._start_swing(step)
	for i in 60:
		await _frames(1)
		if _boss.health.current < before:
			return


func _run() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_boss = director.boss as Boss
	_combat = _player.get_node("Combat")
	_cuts = _player.get_node("BlackCuts")
	_fx = _player.get_node("BlackCutsFx")
	_cuts.mark_added.connect(func(_t: Node3D, count: int) -> void: _events.append(["mark", count]))
	_cuts.detonation_started.connect(func(_t: Node3D, count: int, _d: float) -> void:
		_events.append(["start", count, _boss.health.current]))
	_cuts.detonated.connect(func(_t: Node3D, count: int, damage: float) -> void:
		_events.append(["boom", count, _boss.health.current, damage]))
	_cuts.marks_cleared.connect(func(_t: Node3D) -> void: _events.append(["cleared"]))

	var inventory: Inventory = _player.get_node("Inventory")
	var loadout: Loadout = _player.get_node("Loadout")
	var sword: ItemData = loadout.main_weapon()  # đại kiếm mặc sẵn
	_check(sword != null and sword.two_handed_heavy, "nhân vật cầm đại kiếm")
	var base := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, sword.damage)

	await _strike(0)
	_check(_cuts.mark_count(_boss) == 1 and _fx.mark_nodes(_boss) == 1, "đòn 1 để 1 vết (%d)" % _cuts.mark_count(_boss))
	await _frames(50)
	await _strike(1)
	_check(_cuts.mark_count(_boss) == 2 and _fx.mark_nodes(_boss) == 2, "đòn 2 để vết thứ hai (%d)" % _cuts.mark_count(_boss))
	await _frames(50)

	_events.clear()
	await _strike(2)
	_check(_events.size() == 1 and _events[0][0] == "start" and _events[0][1] == 2, "đòn kết kích nổ 2 vết: %s" % str(_events))
	_check(_cuts.mark_count(_boss) == 0, "vết đã gom để nổ")
	await _frames(45)
	var booms := _events.filter(func(e: Array) -> bool: return e[0] == "boom")
	var expected := 2.0 * BlackCuts.DAMAGE_PER_MARK * base
	_check(booms.size() == 1 and is_equal_approx(booms[0][3], expected), "nổ một lần, %.1f sát thương: %s" % [expected, str(booms)])
	if booms.size() == 1:
		_check(is_equal_approx(_events[0][2] - booms[0][2], expected), "boss mất đúng phần nổ (%.1f)" % (_events[0][2] - booms[0][2]))
	_check(_fx.mark_nodes(_boss) == 0, "vết trên thân đã biến mất")
	await _frames(60)

	# Đòn kết không có vết: không nổ.
	_events.clear()
	await _strike(2)
	await _frames(40)
	_check(_events.is_empty(), "không vết thì không nổ: %s" % str(_events))
	await _frames(40)

	# Tối đa 4 vết.
	var hurtbox: Hurtbox = _boss.get_node("Hurtbox")
	for i in 6:
		_combat.greatsword_hit.emit(hurtbox, false)
	_check(_cuts.mark_count(_boss) == BlackCuts.MAX_MARKS and _fx.mark_nodes(_boss) == BlackCuts.MAX_MARKS,
			"tối đa %d vết" % BlackCuts.MAX_MARKS)

	# Vết tự tan.
	_events.clear()
	await _frames(int(BlackCuts.MARK_LIFE * 60.0) + 30)
	_check(_cuts.mark_count(_boss) == 0 and _fx.mark_nodes(_boss) == 0 and _events == [["cleared"]],
			"vết tự tan sau %.0f s: %s" % [BlackCuts.MARK_LIFE, str(_events)])

	# Gậy baton không để vết.
	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(20)
	_check(loadout.main_weapon() != null and not loadout.main_weapon().two_handed_heavy, "đã đổi sang baton")
	_place()
	await _frames(2)
	var hp := _boss.health.current
	_combat.try_attack()
	await _frames(40)
	_check(_boss.health.current < hp and _cuts.mark_count(_boss) == 0, "baton trúng nhưng không để vết")

	world.queue_free()
	await _frames(2)
	print("black_cuts_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
