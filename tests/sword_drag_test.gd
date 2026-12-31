extends "res://tests/test_base.gd"
## Lết đại kiếm khi chạy bứt: có vệt cày mảnh và hạt; đứng yên thì tắt; reset dọn sạch.
## Chạy: godot --headless --fixed-fps 60 -s tests/sword_drag_test.gd

func _initialize() -> void:
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await physics_frame
		await process_frame


func _run() -> void:
	var world: Node = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await _wait(10)
	var player := world.get_node("Player") as CharacterBody3D
	var fx := player.find_children("*", "GreatswordFX", true, false)[0] as GreatswordFX
	var ground := world.get_node("GroundPhysicsFx") as GroundPhysicsFx
	_check(not fx.is_dragging() and ground.drag_mark_count() == 0, "dung yen: khong let kiem")

	# Chạy bứt = lướt (Q) khi đang giữ Shift.
	Input.action_press(&"sprint")
	Input.action_press(&"move_forward")
	await _wait(20)
	Input.action_press(&"roll")
	await _wait(6)
	Input.action_release(&"roll")
	var dragged := false
	for i in 90:
		await _wait(1)
		dragged = dragged or fx.is_dragging()
	_check(bool(player.call(&"is_rushing")), "giu Shift chay bang dai kiem thi vao rush")
	_check(dragged, "chay but: mui kiem sat san thi let")
	_check(ground.drag_mark_count() > 0, "let kiem de lai vet cay (%d)" % ground.drag_mark_count())
	_check(ground.drag_mark_count() <= GroundPhysicsFx.MAX_DRAG_MARKS, "tran vet cay")

	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _wait(60)
	_check(not fx.is_dragging(), "dung lai thi het let")
	ground.clear_active()
	_check(ground.drag_mark_count() == 0, "clear_active don vet cay")
	quit(1 if _failures > 0 else 0)
