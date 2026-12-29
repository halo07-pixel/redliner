extends "res://tests/test_base.gd"
## Cú bổ kết đại kiếm: impact frame, không chớp nổ; cú nện của gậy và cú đáp từ trên không giữ chớp nổ.


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _frames(30)
	var director: Node = world.find_children("*", "ArenaDirector", true, false)[0]
	var burst: Node = director.impact_burst
	var frame: ImpactFrameOverlay = director.impact_frame
	var player: Node = world.get_node("Player")
	var combat: PlayerCombat = player.get_node("Combat")
	var inventory: Inventory = player.get_node("Inventory")
	var at := Vector3(0, 1, -2)

	for case: Array in [
			["gậy", Vector3.FORWARD, false, true, true, false],
			["đại kiếm đánh hụt", Vector3.FORWARD, true, false, false, false],
			["đại kiếm trúng địch", Vector3.FORWARD, true, false, true, true],
			["đại kiếm đáp từ trên không", Vector3.UP, true, true, true, false]]:
		if not case[2] and combat.loadout.main_weapon().id != &"baton":
			inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
			await _frames(5)
		if case[2] and combat.loadout.main_weapon().id != &"greatsword":
			inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/greatsword.tres")))
			await _frames(5)
		burst.clear_active()
		frame.clear_active()
		combat._last_heavy_hit_enemy = case[5]
		combat.heavy_smashed.emit(at, case[1], 1.0)
		_check(frame.is_active() == case[4], "%s: impact frame = %s (đang %s)" % [case[0], case[4], frame.is_active()])
		_check((burst.active_count() > 0) == case[3], "%s: chớp nổ = %s (đang %d)" % [case[0], case[3], burst.active_count()])
		await _frames(40)

	print("greatsword_slam_test: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(1 if _failures > 0 else 0)
