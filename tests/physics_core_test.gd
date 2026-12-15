extends SceneTree
## Test Gói 1A: bật Jolt Physics + physics_interpolation, gỡ phím R (ragdoll),
## tách layer va chạm Player/Boss và kiểm chứng Hitbox/Hurtbox/CameraRig trên Jolt.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/physics_core_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	_check_project_settings()
	await _test_world_jolt_and_layers()
	print("physics_core_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _check_project_settings() -> void:
	_check(ProjectSettings.get_setting("physics/common/physics_interpolation") == true,
		"bat physics_interpolation = true")
	_check(str(ProjectSettings.get_setting("physics/3d/physics_engine")) == "Jolt Physics",
		"bat 3d physics_engine = Jolt Physics")
	_check(not InputMap.has_action("ragdoll"), "da go bo action ragdoll (phim R)")


func _test_world_jolt_and_layers() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(3)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var boss := director.boss as CharacterBody3D
	var cam_rig := player.get_node("CameraRig") as CameraRig

	_check(player.collision_layer == 8 and player.collision_mask == 1,
		"Player dung layer 8, mask 1 (khong dinh capsule Boss)")
	_check(boss.collision_layer == 32 and boss.collision_mask == 1,
		"Boss dung layer 32, mask 1 (khong dinh capsule Player)")
	_check(cam_rig.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF,
		"CameraRig tat physics_interpolation tren node top_level (doc transform noi suy cua Player)")

	# Player thả rơi ngay trên đầu Boss -> không đứng được trên đầu Boss, rơi xuống sàn.
	boss.global_position = Vector3(0.0, 0.0, -6.0)
	player.global_position = Vector3(0.0, 3.2, -6.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(65)
	_check(player.global_position.y < 0.25 and player.is_on_floor(),
		"Player khong dung duoc tren dau Boss, roi xuong san (y=%.2f)" % player.global_position.y)

	# Hitbox Boss -> Hurtbox Player và Hitbox Player -> Hurtbox Boss vẫn hoạt động trên Jolt.
	var p_health := player.get_node("Health") as Health
	var b_health := boss.get_node("Health") as Health
	var p_hp_before := p_health.current
	var b_hp_before := b_health.current
	var boss_hitbox := boss.get_node("Body/Hitbox") as Hitbox
	var p_hurtbox := player.get_node("Hurtbox") as Hurtbox
	boss_hitbox.global_position = p_hurtbox.global_position + Vector3(0.0, 0.9, 0.0)
	boss_hitbox.activate()
	await _wait_physics(3)
	boss_hitbox.deactivate()
	_check(p_health.current < p_hp_before, "Jolt: Boss Hitbox van trung Player Hurtbox")

	var player_hitbox := player.get_node("Body/Hitbox") as Hitbox
	var b_hurtbox := boss.get_node("Hurtbox") as Hurtbox
	player_hitbox.global_position = b_hurtbox.global_position + Vector3(0.0, 1.4, 0.0)
	player_hitbox.activate()
	await _wait_physics(3)
	player_hitbox.deactivate()
	_check(b_health.current < b_hp_before, "Jolt: Player Hitbox van trung Boss Hurtbox")

	world.queue_free()
	await process_frame
	await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
