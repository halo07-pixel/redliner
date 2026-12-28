extends "res://tests/test_base.gd"
## Test Đại kiếm Đợt C:
## 1) Dư ảnh lướt đại kiếm màu xám (không xanh), có giữ lại kiếm trong BoneAttachment3D
## 2) Phát bụi + tia lửa khi lướt đại kiếm và có stream SoundSynth.make_heavy_dash()
## 3) Chạy bứt chuyển animation sang HeavyRush.

var _player: CharacterBody3D
var _tree: AnimationTree


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _state() -> StringName:
	return (_tree.get("parameters/States/playback") as AnimationNodeStateMachinePlayback).get_current_node()


func _run() -> void:
	var dash_wav := SoundSynth.make_heavy_dash()
	_check(dash_wav != null and dash_wav.data.size() > 0, "SoundSynth.make_heavy_dash() sinh WAV hợp lệ")

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(10)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	var inventory: Inventory = _player.get_node("Inventory")
	var motion_fx: Node = _player.get_node("MotionFx")
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(sword))
	await _frames(15)

	# 1. Lướt Q với đại kiếm -> dư ảnh xám có kiếm + tia lửa.
	Input.action_press("move_forward")
	Input.action_press("sprint")
	Input.action_press("roll")
	await _frames(4)
	Input.action_release("roll")
	await _frames(4)

	var ghosts := motion_fx.find_children("*", "Skeleton3D", false, false)
	_check(not ghosts.is_empty(), "Lướt đại kiếm sinh dư ảnh Skeleton3D")
	if not ghosts.is_empty():
		var g := ghosts[0] as Skeleton3D
		var attachments := g.find_children("*", "BoneAttachment3D", false, false)
		_check(not attachments.is_empty(), "Dư ảnh giữ lại BoneAttachment3D (tay cầm kiếm)")
		var sword_meshes := []
		for att in attachments:
			sword_meshes.append_array(att.find_children("*", "MeshInstance3D", true, false))
		_check(not sword_meshes.is_empty(), "Dư ảnh có mesh đại kiếm bên trong BoneAttachment3D")
		if not sword_meshes.is_empty():
			var mat := (sword_meshes[0] as MeshInstance3D).material_override as StandardMaterial3D
			_check(mat != null and absf(mat.albedo_color.r - mat.albedo_color.b) < 0.12,
				"Dư ảnh có màu xám (không còn màu xanh): %s" % str(mat.albedo_color if mat else Color.BLACK))

	# 2. Giữ Shift chạy bứt -> HeavyRush.
	await _frames(35)
	_check(_player.is_rushing(), "Đang chạy bứt")
	_check(_state() == &"HeavyRush", "Chạy bứt dùng dáng HeavyRush riêng (đang %s)" % _state())

	Input.action_release("move_forward")
	Input.action_release("sprint")
	world.queue_free()
	await _frames(2)
	print("greatsword_rush_fx_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
