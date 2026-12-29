extends "res://tests/test_base.gd"
## Bộ test tích hợp vật lý 3D cho Gói 1B trên Jolt Physics:
## - Khớp ragdoll không gập ngược + ổn định toàn thân + đứng dậy sát cột không kẹt.
## - Đòn Boss cực nặng đánh ngã ragdoll ngắn + đẩy lùi 3D có quán tính.
## - Lăn Q bỏ xoay cứng, thu gọn capsule chui qua gầm thấp, giữ ngồi khi vướng trần, không xuyên tường.
## - Di chuyển 2D (deceleration), nhảy (jump-cut, coyote, jump buffer), leo bậc 0.16 m trên world.tscn.
## - Hit-stop cục bộ không chạm Engine.time_scale và không làm lag input.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/mannequin_physics_test.gd


func _initialize() -> void:
	await process_frame
	await _run_all()
	print("mannequin_physics_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_all() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)

	_check(await _test_ragdoll_joints_and_variant(player) == true, "Hoan thanh _test_ragdoll_joints_and_variant")
	_check(await _test_ragdoll_standup_clearance(world, player) == true, "Hoan thanh _test_ragdoll_standup_clearance")
	_check(await _test_heavy_hit_knockdown_and_inertia(director, player) == true, "Hoan thanh _test_heavy_hit_knockdown_and_inertia")
	_check(await _test_roll_capsule_ceiling_and_tunnel(world, director, player) == true, "Hoan thanh _test_roll_capsule_ceiling_and_tunnel")
	_check(await _test_planar_move_jump_and_steps(director, player) == true, "Hoan thanh _test_planar_move_jump_and_steps")
	_check(await _test_local_hit_stop_no_input_lag(director, player) == true, "Hoan thanh _test_local_hit_stop_no_input_lag")

	world.queue_free()
	await process_frame
	await process_frame


func _test_ragdoll_joints_and_variant(player: CharacterBody3D) -> bool:
	var ragdoll := player.get_node("Ragdoll") as RagdollController
	var variant := player.get_node("Variant") as CharacterVariant
	var skel: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	var col := player.get_node("Collision") as CollisionShape3D

	# Đồng bộ CharacterVariant -> RagdollController & capsule.
	variant.set_build(CharacterVariant.Build.TALL)
	await _wait_physics(2)
	_check((col.shape as CapsuleShape3D).height > 1.9, "Build TALL tang chieu cao capsule")
	_check(ragdoll._body_scale.y > 1.05, "RagdollController dong bo scale theo CharacterVariant")
	variant.set_build(CharacterVariant.Build.NORMAL)
	await _wait_physics(2)

	player.ragdoll(Vector3(3.0, 2.5, -4.0), player.global_position + Vector3(0.0, 1.3, 0.0))
	var max_knee_x := -999.0
	var min_elbow_x := 999.0
	for _i in 180:
		await physics_frame
		if player._state != player.State.RAGDOLL:
			break
		for side in ["L", "R"]:
			var ul := skel.find_bone("UpperLeg_" + side)
			var ll := skel.find_bone("LowerLeg_" + side)
			var rel_leg := skel.get_bone_global_pose(ul).basis.inverse() * skel.get_bone_global_pose(ll).basis
			max_knee_x = maxf(max_knee_x, rad_to_deg(rel_leg.get_euler().x))

			var ua := skel.find_bone("UpperArm_" + side)
			var la := skel.find_bone("LowerArm_" + side)
			var rel_arm := skel.get_bone_global_pose(ua).basis.inverse() * skel.get_bone_global_pose(la).basis
			min_elbow_x = minf(min_elbow_x, rad_to_deg(rel_arm.get_euler().x))
	_check(max_knee_x <= 8.0, "Goi ragdoll khong gap nguoc (max_x=%.1f deg)" % max_knee_x)
	_check(min_elbow_x >= -8.0, "Khuyu tay ragdoll khong gap nguoc (min_x=%.1f deg)" % min_elbow_x)
	_check(player._state == player.State.NORMAL or player._state == player.State.GETTING_UP,
		"Ragdoll tu on dinh va chuyen sang dung day / NORMAL (state=%d)" % player._state)
	await _wait_physics(65)
	_check(player._state == player.State.NORMAL, "Sau get_up tro ve State.NORMAL")
	return true


func _test_ragdoll_standup_clearance(world: Node, player: CharacterBody3D) -> bool:
	# Đặt cột đá ngay sát vị trí ragdoll để kiểm tra đứng dậy không kẹt vào cột.
	var pillar := StaticBody3D.new()
	pillar.collision_layer = 1
	var p_col := CollisionShape3D.new()
	var p_box := BoxShape3D.new()
	p_box.size = Vector3(1.2, 4.0, 1.2)
	p_col.shape = p_box
	p_col.position = Vector3(0.0, 2.0, 0.0)
	pillar.add_child(p_col)
	pillar.position = Vector3(4.0, 0.0, -2.0)
	world.add_child(pillar)
	await _wait_physics(2)

	player.global_position = Vector3(4.0, 0.0, -3.1)
	player.velocity = Vector3.ZERO
	player.ragdoll(Vector3(0.0, 0.5, 2.5))
	await _wait_physics(40)
	# Ép hông nằm sát tâm cột trước khi gọi _end_ragdoll để kiểm chứng đẩy thoát kẹt.
	var hips := (player.get_node("Ragdoll") as RagdollController)._find_bone(&"Hips")
	if hips:
		hips.global_position = Vector3(4.0, 0.25, -2.0)
	player._end_ragdoll()
	await _wait_physics(3)

	var space := player.get_world_3d().direct_space_state
	var cap := (player.get_node("Collision") as CollisionShape3D).shape as CapsuleShape3D
	var probe := CapsuleShape3D.new()
	probe.radius = cap.radius * 0.9
	probe.height = maxf(cap.height - 0.14, probe.radius * 2.0)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, player.global_position + Vector3.UP * (0.1 + probe.height * 0.5))
	query.collision_mask = 1
	query.exclude = [player.get_rid()]
	var hits := space.intersect_shape(query, 2)
	_check(hits.is_empty(), "Dung day sat cot khong bi ket/xuyen vao cot (hits=%d)" % hits.size())
	await _wait_physics(60)
	pillar.queue_free()
	return true


func _test_heavy_hit_knockdown_and_inertia(director: ArenaDirector, player: CharacterBody3D) -> bool:
	director.reset_encounter()
	await _wait_physics(4)
	var boss := director.boss as Boss
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO

	# 1. Đòn đẩy lùi có quán tính (không bị move_toward xóa sau 1 khung) + thành phần Y.
	player.apply_hit(15.0, Vector3(6.0, 3.0, 0.0), boss)
	_check(player.velocity.y >= 2.8, "Day lui 3D giu thanh phan truc Y (vy=%.2f)" % player.velocity.y)
	await _wait_physics(5)
	_check(player.velocity.x > 2.5, "Quan tinh day lui van con sau 5 khung (vx=%.2f)" % player.velocity.x)

	# 2. Đòn cực nặng từ Boss Hitbox (damage >= 28) đánh ngã sang RAGDOLL ngắn (~0.8-1.0 s) rồi đứng dậy.
	director.reset_encounter()
	await _wait_physics(4)
	boss = director.boss as Boss
	player.global_position = Vector3(0.0, 0.0, -3.0)
	var boss_hb := boss.get_node("Body/Hitbox") as Hitbox
	var p_hurt := player.get_node("Hurtbox") as Hurtbox
	boss_hb.damage = 30.0
	boss_hb.knockback = 10.0
	boss_hb.knockback_up = 3.2
	boss_hb.global_position = p_hurt.global_position + Vector3(0.0, 0.9, 0.0)
	boss_hb.activate()
	await _wait_physics(2)
	boss_hb.deactivate()
	_check(player._state == player.State.RAGDOLL, "Don Boss 30 dmg danh nga sang State.RAGDOLL")

	# Ragdoll đòn nặng tự kết thúc trong ~0.75-1.0 s (65 khung ~ 1.08 s).
	await _wait_physics(66)
	_check(player._state == player.State.GETTING_UP or player._state == player.State.NORMAL,
		"Ragdoll don nang tu thoat trong ~1s (state=%d)" % player._state)
	await _wait_physics(60)
	_check(player._state == player.State.NORMAL, "Sau khi dung day tro ve NORMAL")
	return true


func _test_roll_capsule_ceiling_and_tunnel(world: Node, director: ArenaDirector, player: CharacterBody3D) -> bool:
	director.reset_encounter()
	await _wait_physics(4)

	# Tạo gầm thấp cao 1.22 m (đáy ở y=1.22 m) và tường mỏng chống tunnel.
	var ceiling := StaticBody3D.new()
	ceiling.collision_layer = 1
	var c_col := CollisionShape3D.new()
	var c_box := BoxShape3D.new()
	c_box.size = Vector3(5.0, 0.4, 2.0)
	c_col.shape = c_box
	c_col.position = Vector3(0.0, 1.42, 0.0)  # đáy tại y = 1.22 m
	ceiling.add_child(c_col)
	ceiling.position = Vector3(0.0, 0.0, -3.0)
	world.add_child(ceiling)

	var thin_wall := StaticBody3D.new()
	thin_wall.collision_layer = 1
	var w_col := CollisionShape3D.new()
	var w_box := BoxShape3D.new()
	w_box.size = Vector3(6.0, 3.0, 0.16)
	w_col.shape = w_box
	w_col.position = Vector3(0.0, 1.5, 0.0)
	thin_wall.add_child(w_col)
	thin_wall.position = Vector3(8.0, 0.0, -3.0)
	world.add_child(thin_wall)
	await _wait_physics(2)

	# 1. Lăn qua gầm thấp 1.22 m: không xoay cứng Body.x, thu gọn capsule, đi xuyên gầm.
	player.global_position = Vector3(0.0, 0.0, -0.8)
	player.velocity = Vector3.ZERO
	Input.action_press(&"move_forward")
	var rolled_ok: bool = player.call(&"_try_roll")
	_check(rolled_ok, "Lan Q thanh cong")
	var cap := (player.get_node("Collision") as CollisionShape3D).shape as CapsuleShape3D
	_check(cap.height <= 1.05, "Capsule thu gon khi lan (h=%.2f)" % cap.height)
	var body := player.get_node("Body") as Node3D
	var zero_rot := true
	for _i in 34:
		await physics_frame
		if absf(body.rotation.x) > 0.001:
			zero_rot = false
	Input.action_release(&"move_forward")
	_check(zero_rot, "Bo xoay cung Body.rotation.x khi lan")
	_check(player.global_position.z < -4.0, "Lan chui qua gam thap 1.22m (z=%.2f)" % player.global_position.z)

	# 2. Lăn dừng ngay dưới gầm thấp -> tự giữ ngồi cho tới khi thoát ra ngoài.
	player.global_position = Vector3(0.0, 0.0, -1.6)
	player.velocity = Vector3.ZERO
	await _wait_physics(4)
	Input.action_press(&"move_forward")
	player.call(&"_try_roll")
	Input.action_release(&"move_forward")
	await _wait_physics(30)
	player.global_position = Vector3(0.0, 0.0, -3.0)  # đặt lại ngay giữa gầm z in [-4, -2] khi sắp kết thúc roll
	await _wait_physics(8)
	_check(player._crouching, "Ket thuc lan duoi gam thap -> giu ngoi, khong dung xuyen tran")
	# Dời ra khỏi gầm thấp -> tự đứng dậy.
	player.global_position = Vector3(0.0, 0.0, -5.0)
	await _wait_physics(4)
	_check(not player._crouching and cap.height >= 1.75, "Thoat gam thap -> tu dung day")

	# 3. Tunnel test: lao hết tốc lực lăn vào tường mỏng 0.16 m -> không xuyên qua.
	player.global_position = Vector3(8.0, 0.0, -1.8)
	player.velocity = Vector3.ZERO
	(player.get_node("Stamina") as Stamina).restore(100.0)
	Input.action_press(&"move_forward")
	player.call(&"_try_roll")
	await _wait_physics(38)
	Input.action_release(&"move_forward")
	_check(player.global_position.z > -3.0, "Tunnel test: lan khong xuyen qua tuong mong 0.16m (z=%.2f)" % player.global_position.z)

	ceiling.queue_free()
	thin_wall.queue_free()
	return true


func _test_planar_move_jump_and_steps(director: ArenaDirector, player: CharacterBody3D) -> bool:
	director.reset_encounter()
	await _wait_physics(4)

	# 1. Giảm tốc vector phẳng 2D giữ hướng thẳng và dừng gọn.
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3(5.0, 0.0, 5.0)
	var dir_before := Vector2(player.velocity.x, player.velocity.z).normalized()
	await _wait_physics(5)
	var dir_after := Vector2(player.velocity.x, player.velocity.z).normalized()
	_check(dir_before.is_equal_approx(dir_after), "Giam toc 2D giu nguyen phuong thang")
	await _wait_physics(15)
	_check(Vector2(player.velocity.x, player.velocity.z).length() < 0.05,
		"Deceleration ~30 m/s^2 dung gon trong <0.35s")

	# 2. Nhảy: jump-cut làm thấp đỉnh nhảy khi nhả Space sớm.
	player.velocity = Vector3.ZERO
	Input.action_press(&"jump")
	await _wait_physics(2)
	var max_y_full := 0.0
	for _i in 35:
		await physics_frame
		max_y_full = maxf(max_y_full, player.global_position.y)
	Input.action_release(&"jump")
	await _wait_physics(30)

	Input.action_press(&"jump")
	await _wait_physics(2)
	Input.action_release(&"jump")
	var max_y_cut := 0.0
	for _i in 35:
		await physics_frame
		max_y_cut = maxf(max_y_cut, player.global_position.y)
	_check(max_y_cut < max_y_full * 0.78,
		"Jump-cut khi nha Space som (cut=%.2fm < full=%.2fm)" % [max_y_cut, max_y_full])

	# 3. Coyote time: rơi khỏi mép trong < 0.12 s vẫn nhảy được.
	player.global_position = Vector3(0.0, 0.0, 0.0)
	await _wait_physics(4)
	player._coyote_left = 0.09
	player.velocity.y = -0.5
	# Giả lập rời sàn nhưng còn coyote_left > 0
	player.global_position.y = 0.5
	Input.action_press(&"jump")
	await _wait_physics(2)
	Input.action_release(&"jump")
	_check(player.velocity.y > 3.0, "Coyote time cho phep nhay sau khi roi mep (vy=%.2f)" % player.velocity.y)
	await _wait_physics(45)

	# 4. Jump buffer: bấm Space ngay trước khi chạm sàn -> tự bật nhảy khi đáp đất.
	player.global_position = Vector3(0.0, 0.25, 0.0)
	player.velocity = Vector3(0.0, -4.0, 0.0)
	await _wait_physics(1)
	Input.action_press(&"jump")
	await _wait_physics(6)
	Input.action_release(&"jump")
	_check(player.velocity.y > 2.5, "Jump buffer tu nhay khi vua cham dat (vy=%.2f)" % player.velocity.y)
	await _wait_physics(45)

	# 5. Leo bậc thềm 0.16 m của ArenaBuilder trên world.tscn mượt mà.
	# Bậc thềm phía +Z của ArenaBuilder nằm quanh z = -6 + (24 - 0.5) = 17.5 (mép trước ~16.95).
	player.global_position = Vector3(0.0, 0.0, 16.2)
	player.velocity = Vector3.ZERO
	player._on_camera_yaw_changed(PI)
	await _wait_physics(4)
	Input.action_press(&"move_forward")
	var climbed := false
	for _i in 55:
		await physics_frame
		if player.global_position.y >= 0.14:
			climbed = true
	Input.action_release(&"move_forward")
	_check(climbed and player.global_position.z > 17.6,
		"Di leo muot qua bac them 0.16m (y=%.2f, z=%.2f)" % [player.global_position.y, player.global_position.z])
	return true


func _test_local_hit_stop_no_input_lag(director: ArenaDirector, player: CharacterBody3D) -> bool:
	director.reset_encounter()
	await _wait_physics(4)
	var boss := director.boss as Boss
	player.global_position = Vector3(0.0, 0.0, 0.0)
	player.velocity = Vector3.ZERO
	player._on_camera_yaw_changed(0.0)
	var anim := player.get_node("Animator")

	# Gây đòn nặng lên Boss -> kích hoạt hit-stop cục bộ qua CinematicCamera.
	boss.health.take_damage(32.0, player)
	await _wait_physics(1)
	_check(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale luon = 1.0 khi hit-stop")
	_check(boss._hit_stop.left > 0.0, "Boss bi khung cuc bo trong luc hit-stop")
	_check(anim._hit_stop_left > 0.0, "PlayerAnimation bi khung cuc bo trong luc hit-stop")

	# Input di chuyển của Player trong lúc hit-stop vẫn phản hồi tức thì ở 144 Hz / 60 Hz.
	var z_before := player.global_position.z
	Input.action_press(&"move_forward")
	await _wait_physics(3)
	Input.action_release(&"move_forward")
	var z_after := player.global_position.z
	_check(z_before - z_after > 0.02, "Input di chuyen khong bi lag trong luc hit-stop (dz=%.3f)" % (z_before - z_after))
	_check(is_equal_approx(Engine.time_scale, 1.0), "Engine.time_scale van = 1.0 suot thoi gian hit-stop")

	await _wait_physics(15)
	_check(boss._hit_stop.left <= 0.0 and anim._hit_stop_left <= 0.0,
		"Boss va Animator hoi phuc toc do 1.0 sau hit-stop")
	return true


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _prints_pass() -> bool:
	return true
