extends "res://tests/test_base.gd"
## Kiểm thử M1.2b:
## - Bay Phong Thăng đâm tường: không gây ragdoll hay mất máu người chơi; trượt góc lệch / bật nảy trực diện,
##   bật bụi + tia lửa MotionFx, rung camera, làm nứt/vỡ công trình yếu (DestructibleProp).
## - SpringArm3D dùng SphereShape3D + collision_mask = 1|16 (chống xuyên tường & mặt sàn layer 16).
## - Kiểm tra camera khi khóa Boss (không kẹt sau giáp/tường & không giật theo EnemyBody) và khi đi/bay dưới vòm cổng.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_2b_test.gd


func _initialize() -> void:
	await process_frame
	await _run_checks()
	print("map1_m1_2b_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_checks() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	var arena := world.get_node("Arena") as ArenaBuilder
	var built := arena.get_node("BuiltArena")
	var player := director.player as CharacterBody3D
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	var boss := director.boss as Boss
	var rig := player.get_node("CameraRig") as CameraRig
	var arm := rig.get_node("SpringArm3D") as SpringArm3D
	var cam := rig.camera_node()
	var health := player.get_node("Health") as Health
	var flight := player.get_node("Flight") as FlightController
	var mana := player.get_node("Mana") as Mana
	var motion_fx := player.get_node("MotionFx") as MotionFx
	mana.current = mana.max_mana

	# 1. Cấu hình SpringArm3D: collision_mask = 1|16 (17) + SphereShape3D
	_check(arm.collision_mask == (1 | 16), "SpringArm3D.collision_mask = 1|16 (got %d)" % arm.collision_mask)
	_check(arm.shape is SphereShape3D, "SpringArm3D dung SphereShape3D")
	_check(arm.margin >= 0.25, "SpringArm3D.margin >= 0.25 (got %.2f)" % arm.margin)

	# 2. Chống camera xuyên xuống dưới sàn thuần layer 16
	var layer16_floor := StaticBody3D.new()
	layer16_floor.collision_layer = 16
	layer16_floor.collision_mask = 0
	var fcol := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(12.0, 0.4, 12.0)
	fcol.shape = fbox
	layer16_floor.add_child(fcol)
	world.add_child(layer16_floor)
	layer16_floor.global_position = Vector3(0.0, 3.0, 0.0)

	player.global_position = Vector3(0.0, 3.25, 0.0)
	if player.has_method(&"reset_physics_interpolation"):
		player.reset_physics_interpolation()
	rig.set_flying(true)
	rig.look(Vector2(0.0, -1.15))  # nhìn ngẩng lên -> arm chúc xuống nền layer 16 phía sau
	await _wait_ticks_and_frames(4)
	_check(cam.global_position.y >= 3.2,
		"Camera khong xuyen xuong duoi san layer 16 (cam_y=%.2f >= 3.20)" % cam.global_position.y)
	rig.set_flying(false)
	layer16_floor.queue_free()

	# 3. Camera khi khóa Boss (Lock-on)
	boss.global_position = arena.center + Vector3(0.0, 0.48, 30.0)
	player.global_position = arena.center + Vector3(0.0, 0.48, 36.0)
	rig.set_lock_target(boss)
	rig._zoom_length = 6.0
	# Đưa Boss thoáng ngang vùng ngay phía sau? Kẻ địch layer 32 không làm arm giật thu ngắn lại
	await _wait_ticks_and_frames(18)
	var open_hit := arm.get_hit_length()
	_check(open_hit >= 5.5, "Khi khoa Boss ngoai san trong, arm giu khoang cach (hit=%.2f)" % open_hit)

	# Đứng áp lưng ra rìa lan can (+Z) trong lúc khóa Boss ở trong sân -> arm thu ngắn tránh tường chắn lan can
	var r := arena.active_radius()
	player.global_position = arena.center + Vector3(0.0, 0.48, r - 1.45)
	boss.global_position = arena.center + Vector3(0.0, 0.48, r - 14.0)
	await _wait_ticks_and_frames(20)
	var parapet_hit := arm.get_hit_length()
	var cam_r := Vector2(cam.global_position.x - arena.center.x, cam.global_position.z - arena.center.z).length()
	var p_model := player.get_node("Body/Model") as Node3D
	_check(parapet_hit < 5.0 and cam_r <= r + 0.1 and not p_model.visible,
		"Khi khoa Boss sat lan can, camera thu ngan tranh xuyen ria va an Model tranh che tam nhin (hit=%.2f, cam_r=%.2f <= %.1f, model_vis=%s)" % [parapet_hit, cam_r, r, str(p_model.visible)])
	rig.set_lock_target(null)
	player.global_position = arena.center + Vector3(0.0, 0.0, 4.0)
	await _wait_ticks_and_frames(4)
	_check(p_model.visible, "Roi tuong ra khoang thoang, Model hien lai binh thuong")

	# 4. Camera khi đi bộ và bay dưới vòm cổng (ArchLintel)
	var arch_lintel := built.find_child("ArchLintel*", true, false) as StaticBody3D
	_check(arch_lintel != null, "Tim thay ArchLintel tren Map 1")
	if arch_lintel:
		var under_ground := Vector3(arch_lintel.global_position.x, 0.48, arch_lintel.global_position.z)
		var radial_out := Vector3(under_ground.x - arena.center.x, 0.0, under_ground.z - arena.center.z).normalized()
		var walk_yaw := atan2(-radial_out.x, -radial_out.z)
		player.global_position = under_ground - radial_out * 2.5
		rig._yaw = walk_yaw
		rig.rotation.y = walk_yaw
		rig._set_pitch(-0.2)
		rig._zoom_length = 5.0
		await _wait_ticks_and_frames(6)
		_check(arm.get_hit_length() >= 4.5, "Di bo duoi vom cong giu tam nhin thoang (hit=%.2f)" % arm.get_hit_length())

		# Bay áp sát dưới xà ngang ArchLintel & ngẩng camera xuống -> SpringArm đụng xà ngang không chui vào khối đá
		var lintel_box := (arch_lintel.get_child(1) as CollisionShape3D).shape as BoxShape3D
		var bottom_y := arch_lintel.global_position.y - lintel_box.size.y * 0.5
		player.global_position = Vector3(arch_lintel.global_position.x, bottom_y - 2.1, arch_lintel.global_position.z)
		rig.set_flying(true)
		rig._set_pitch(-0.62)
		rig._zoom_length = 6.5
		await _wait_ticks_and_frames(6)
		var local_cam := arch_lintel.to_local(cam.global_position)
		var inside_lintel := absf(local_cam.x) < lintel_box.size.x * 0.48 \
			and absf(local_cam.y) < lintel_box.size.y * 0.48 \
			and absf(local_cam.z) < lintel_box.size.z * 0.48
		_check(not inside_lintel and arm.get_hit_length() < 6.4,
			"Bay ap duoi xà vòm: camera thu ngan tranh xuyen vao ArchLintel (hit=%.2f, inside=%s)" % [arm.get_hit_length(), str(inside_lintel)])
		rig.set_flying(false)

	# 5. Bay Phong Thăng đâm tường / công trình: không ragdoll, không mất máu, trượt/bật nảy + bụi + rung + phá công trình yếu
	boss.global_position = arena.center + Vector3(0.0, 0.0, -35.0)
	var impact_log := {"count": 0, "speed": 0.0, "pos": Vector3.ZERO, "dust_active": false}
	player.flight_wall_impacted.connect(func(p: Vector3, _n: Vector3, sp: float) -> void:
		impact_log["count"] = int(impact_log["count"]) + 1
		impact_log["speed"] = sp
		impact_log["pos"] = p
		if motion_fx._impact_dust:
			impact_log["dust_active"] = motion_fx._impact_dust.global_position.distance_to(p) < 0.8
	)

	var weak_pillar := DestructibleProp.new()
	weak_pillar.prop_size = Vector3(2.4, 6.0, 2.4)
	weak_pillar.max_health = 35.0
	weak_pillar.visual_kind = DestructibleProp.VisualKind.RUNE_PILLAR
	world.add_child(weak_pillar)
	weak_pillar.global_position = arena.center + Vector3(0.0, 0.0, -6.0)
	await _wait_physics(3)

	# 5a. Bay thường (HORIZONTAL_SPEED = 9 m/s < 10.5) quệt tường tĩnh -> trượt êm, không nảy gắt / không phát va chạm mạnh
	var hp_before := health.current
	mana.current = mana.max_mana
	flight.start(3)
	player.global_position = arena.center + Vector3(-1.4, 3.0, -2.5)
	player.velocity = Vector3(0.0, 0.0, -9.0)
	rig._yaw = 0.0
	rig.rotation.y = 0.0
	rig._set_pitch(FlightMotion.REST_PITCH)
	rig.yaw_changed.emit(0.0)
	rig.pitch_changed.emit(FlightMotion.REST_PITCH)
	await _wait_physics(2)
	Input.action_press(&"move_forward")
	await _wait_physics(25)
	Input.action_release(&"move_forward")
	_check(int(impact_log["count"]) == 0 and weak_pillar.is_intact(),
		"Bay thuong 9 m/s truot nhe khong kich va cham manh / vo tru (impacts=%d)" % int(impact_log["count"]))

	# 5b. Lướt Phong Thăng Q (DASH_SPEED = 18 m/s) lao thẳng vào trụ yếu 35 HP -> phá vỡ, bật nảy, bụi, rung, không ragdoll/mất máu
	player.global_position = arena.center + Vector3(0.0, 3.0, -1.5)
	player.velocity = Vector3(0.0, 0.0, -17.5)
	player._dash_left = 0.25
	await _wait_physics(16)
	_check(int(impact_log["count"]) >= 1 and float(impact_log["speed"]) >= 13.0,
		"Luot Phong Thang Q dam tru kich hoat flight_wall_impacted (count=%d, sp=%.2f)" % [int(impact_log["count"]), float(impact_log["speed"])])
	_check(not weak_pillar.is_intact(), "Dam toc do cao pha vo duoc DestructibleProp yeu (35 HP)")
	_check(player._state == player.State.FLY and is_equal_approx(health.current, hp_before),
		"Khong ragdoll va khong mat mau khi dam tuong (state=%d, hp=%.1f)" % [player._state, health.current])
	_check(rig.get_trauma() > 0.0 and bool(impact_log["dust_active"]),
		"Dam tuong kich hoat rung camera (trauma=%.2f) va bui MotionFx tai diem va cham" % rig.get_trauma())

	# 5c. Va chạm tường tĩnh kiên cố: quẹt góc (10.5..13 m/s -> trượt dọc) & đâm trực diện (>= 13 m/s -> bật nảy)
	var solid_wall := StaticBody3D.new()
	solid_wall.collision_layer = 1
	solid_wall.collision_mask = 0
	var wcol := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(12.0, 6.0, 1.5)
	wcol.shape = wbox
	solid_wall.add_child(wcol)
	world.add_child(solid_wall)
	solid_wall.global_position = arena.center + Vector3(12.0, 3.0, -6.0)
	await _wait_physics(2)

	# 5c-1. Quẹt chéo ~11.8 m/s vào tường -> phát hiệu ứng & giữ đà trượt ngang dọc theo tường
	impact_log["count"] = 0
	player._flight_wall_cd = 0.0
	player.global_position = arena.center + Vector3(10.0, 3.0, -4.4)
	player.velocity = Vector3(6.5, 0.0, -12.0)  # pháp tuyến tường +Z => impact_speed ~ 12.0 (< 13.0)
	player._dash_left = 0.0
	await _wait_physics(8)
	_check(int(impact_log["count"]) >= 1 and player.velocity.x > 3.0,
		"Dam cheo vừa (>=10.5, <13 m/s) truot doc theo tuong (vx=%.2f, impact=%d)" % [player.velocity.x, int(impact_log["count"])])

	# 5c-2. Đâm trực diện ~17.5 m/s -> bật nảy ngược vào sân, không ragdoll/tụt HP
	impact_log["count"] = 0
	player._flight_wall_cd = 0.0
	player.global_position = arena.center + Vector3(12.0, 3.0, -2.5)
	player.velocity = Vector3(0.0, 0.0, -17.5)
	player._dash_left = 0.25
	var bounced_back := false
	for _f in 18:
		await physics_frame
		if player.velocity.z > 2.5:
			bounced_back = true
			break
	_check(int(impact_log["count"]) >= 1 and bounced_back and player._state == player.State.FLY and is_equal_approx(health.current, hp_before),
		"Dam tuong kien co truc dien bat nay tro ra (vz=%.2f, impact=%d)" % [player.velocity.z, int(impact_log["count"])])

	flight.stop(FlightController.Reason.TOGGLED)
	solid_wall.queue_free()
	weak_pillar.queue_free()
	world.queue_free()
	await process_frame
	await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


func _wait_ticks_and_frames(ticks: int) -> void:
	await _wait_physics(ticks)
	await process_frame
	await process_frame


func _prints_pass() -> bool:
	return true
