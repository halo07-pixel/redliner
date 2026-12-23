extends "res://tests/test_base.gd"
## Kiểm thử M1.1a:
## - Giữ Ground collision_layer = 17; ranh giới vực làm riêng theo theme.
## - Vá khe thềm đá TWILIGHT_RUINS (raycast quanh vành thềm không hở).
## - Test nhảy & bay Phong Thăng lao vào lan can không rơi ra ngoài.
## - Thử cả 3 Boss (Thiết Khôi, Băng Vệ, Thiên Khôi) ở bán kính 50 m (mốc cũ), 58 m và 60 m (chốt):
##   báo thời gian tới người chơi, tỉ lệ kẹt, số lần chạm lan can.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_1a_test.gd
## Đo riêng vài bán kính: ... -s tests/map1_m1_1a_test.gd -- 58,60   (các bước khác chạy bình thường, chỉ benchmark Boss đổi bán kính)

const CROSS_EDGE_MARGIN := 8.0  ## Boss xuất phát cách lan can 8 m
const CROSS_START_DIST := 70.0  ## Dưới Boss.lose_radius (130 m), nếu không Boss bỏ truy đuổi ngay
const CROSS_MAX_TICKS := 3600  ## 60 s


func _initialize() -> void:
	create_timer(900.0).timeout.connect(func() -> void:
		printerr("TIMEOUT map1_m1_1a_test")
		quit(1)
	)
	await process_frame
	await _run_all()
	print("map1_m1_1a_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_all() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	var arena := world.get_node("Arena") as ArenaBuilder
	var ground := world.get_node("Ground") as StaticBody3D
	var ground_mesh := ground.get_node("Mesh") as MeshInstance3D
	var ground_col := ground.get_node("Collision") as CollisionShape3D

	# 1. Ground collision_layer = 17 & ranh giới vực riêng theo theme
	_check(ground.collision_layer == 17, "Ground giu nguyen collision_layer = 17")
	_check(not ground_mesh.visible, "TWILIGHT_RUINS an Ground/Mesh luoi phang")
	_check(ground_col.shape is CylinderShape3D, "TWILIGHT_RUINS gioi han Ground/Collision thanh CylinderShape3D")
	var built := arena.get_node("BuiltArena")
	_check(built.get_node_or_null("ChasmCliffSkirt") != null, "TWILIGHT_RUINS co vach vuc ChasmCliffSkirt")
	_check(built.get_node_or_null("ChasmAbyssFloor") != null, "TWILIGHT_RUINS co day vuc ChasmAbyssFloor")

	# Chuyển sang Frost Sanctum và Ember Citadel rồi quay lại Twilight Ruins
	var frost := load("res://data/world/frost_sanctum.tres") as ArenaTheme
	var ember := load("res://data/world/ember_citadel.tres") as ArenaTheme
	var twilight := load("res://data/world/twilight_ruins.tres") as ArenaTheme
	director.apply_theme(frost)
	await _wait_physics(2)
	_check(ground.collision_layer == 17 and ground_mesh.visible and ground_col.shape is WorldBoundaryShape3D,
		"FROST_SANCTUM giu Ground/Mesh va WorldBoundaryShape3D")
	director.apply_theme(ember)
	await _wait_physics(2)
	_check(ground.collision_layer == 17 and ground_mesh.visible and ground_col.shape is WorldBoundaryShape3D,
		"EMBER_CITADEL giu Ground/Mesh va WorldBoundaryShape3D")
	director.apply_theme(twilight)
	await _wait_physics(2)
	_check(ground.collision_layer == 17 and not ground_mesh.visible and ground_col.shape is CylinderShape3D,
		"Quay lai TWILIGHT_RUINS bat lai ranh gioi vuc")

	# 2. Kiểm tra vá khe thềm đá quanh 32 góc ở rìa ngoài & vành giữa thềm
	var space := (world as Node3D).get_world_3d().direct_space_state
	var r := arena.active_radius()
	var gap_hits := 0
	for k in 32:
		var ang := TAU * float(k) / 32.0
		for probe_r: float in [26.5, r - 1.6]:
			var pt := arena.center + Vector3(cos(ang) * probe_r, 0.0, sin(ang) * probe_r)
			var q := PhysicsRayQueryParameters3D.create(pt + Vector3.UP * 2.0, pt + Vector3.DOWN * 1.0, 1)
			var res := space.intersect_ray(q)
			if res.is_empty() or (res["position"] as Vector3).y < 0.45:
				gap_hits += 1
	_check(gap_hits == 0, "Vanh dai them da TWILIGHT_RUINS khong con khe ho (gaps=%d)" % gap_hits)

	# 3. Kiểm tra nhảy và bay Phong Thăng lao vào lan can không rơi ra ngoài
	await _test_jump_and_flight_boundary(director, arena)

	# 4. Benchmark cả 3 Boss ở các bán kính BENCH_RADII (mặc định 50 m cũ, 58 m, 60 m)
	var orig_radius := twilight.arena_radius
	for test_r: float in _bench_radii():
		twilight.arena_radius = test_r
		for boss_idx in 3:
			await _benchmark_boss(director, arena, twilight, boss_idx, test_r)
			await _cross_arena_chase(director, arena, boss_idx, test_r, Vector3.BACK, "Z")
			await _cross_arena_chase(director, arena, boss_idx, test_r, Vector3.RIGHT, "X")
	twilight.arena_radius = orig_radius
	director.select_boss(0, true)

	world.queue_free()
	await process_frame
	await process_frame


func _bench_radii() -> Array[float]:
	var out: Array[float] = []
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		for part in args[0].split(",", false):
			out.append(float(part))
	if out.is_empty():
		out.assign([50.0, 58.0, 60.0])
	return out


func _test_jump_and_flight_boundary(director: ArenaDirector, arena: ArenaBuilder) -> void:
	director.set_boss_ai_enabled(false)
	director.reset_encounter()
	await _wait_physics(4)

	var player := director.player as CharacterBody3D
	var flight := player.get_node("Flight") as FlightController
	var mana := player.get_node("Mana") as Mana
	var stamina := player.get_node("Stamina") as Stamina
	var r := arena.active_radius()

	# A. Nhảy từ trên thềm hướng góc 15° (giữa 2 cột rìa) lao thẳng vào lan can OuterParapet
	var rig := player.get_node_or_null("CameraRig") as CameraRig
	var test_ang := deg_to_rad(15.0)
	var test_dir := Vector3(cos(test_ang), 0.0, sin(test_ang))
	var test_yaw := atan2(-test_dir.x, -test_dir.z)
	player.global_position = arena.center + test_dir * (r - 4.0) + Vector3(0.0, 0.55, 0.0)
	player.velocity = Vector3.ZERO
	if rig:
		rig._yaw = test_yaw
		rig.rotation.y = rig._yaw
		rig.yaw_changed.emit(rig._yaw)
	else:
		player._on_camera_yaw_changed(test_yaw)
	await _wait_physics(3)
	stamina.current = stamina.max_stamina
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var max_r_jump := 0.0
	var min_y_jump := 999.0
	for i in 105:
		if i == 12 or i == 55:
			Input.action_press(&"jump")
		elif i == 28 or i == 72:
			Input.action_release(&"jump")
		await physics_frame
		var d := Vector2(player.global_position.x - arena.center.x, player.global_position.z - arena.center.z).length()
		max_r_jump = maxf(max_r_jump, d)
		min_y_jump = minf(min_y_jump, player.global_position.y)
	Input.action_release(&"jump")
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	print("BOUNDARY_CHECK mode=jump radius=%.1f max_r=%.2f min_y=%.2f" % [r, max_r_jump, min_y_jump])
	_check(max_r_jump > r - 2.0 and max_r_jump <= r + 0.1 and min_y_jump >= 0.40,
		"Nhay tu them vao lan can bi chan tai ria, khong roi ra ngoai (max_r=%.2f, r=%.1f, min_y=%.2f)" % [max_r_jump, r, min_y_jump])

	# B. Bay Phong Thăng + lướt Q hướng 15° lao thẳng qua đỉnh lan can trên không
	director.reset_encounter()
	await _wait_physics(4)
	player = director.player as CharacterBody3D
	rig = player.get_node_or_null("CameraRig") as CameraRig
	flight = player.get_node("Flight") as FlightController
	mana = player.get_node("Mana") as Mana
	mana.current = mana.max_mana
	flight.start(3)
	player.global_position = arena.center + test_dir * (r - 5.0) + Vector3(0.0, 8.0, 0.0)
	player.velocity = Vector3.ZERO
	if rig:
		rig._yaw = test_yaw
		rig.rotation.y = rig._yaw
		rig.yaw_changed.emit(rig._yaw)
	else:
		player._on_camera_yaw_changed(test_yaw)
	await _wait_physics(3)
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	var max_r_fly := 0.0
	var min_y_fly := 999.0
	for _i in 100:
		await physics_frame
		var d := Vector2(player.global_position.x - arena.center.x, player.global_position.z - arena.center.z).length()
		max_r_fly = maxf(max_r_fly, d)
		min_y_fly = minf(min_y_fly, player.global_position.y)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	flight.stop(FlightController.Reason.TOGGLED)
	print("BOUNDARY_CHECK mode=flight radius=%.1f max_r=%.2f min_y=%.2f" % [r, max_r_fly, min_y_fly])
	_check(max_r_fly > r - 2.0 and max_r_fly <= r + 0.1 and min_y_fly > 0.0,
		"Bay Phong Thang lao ra lan can bi chan tai ria, khong roi ra ngoai (max_r=%.2f, r=%.1f, min_y=%.2f)" % [max_r_fly, r, min_y_fly])


func _benchmark_boss(director: ArenaDirector, arena: ArenaBuilder, theme: ArenaTheme,
		boss_idx: int, radius: float) -> void:
	director.set_boss_ai_enabled(false)
	director.select_boss(boss_idx, false)
	director.apply_theme(theme)
	await _wait_physics(4)

	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	var p_health := player.get_node("Health") as Health
	p_health.set_invulnerable(true)

	# Đo 1: Đặt Boss ở phía Bắc (-18m) và Player ở phía Nam (+8m, cách 26m, trong detect_radius 28m)
	# trước khi bật AI để đo trung thực thời gian tiếp cận tới tầm cận chiến (<= 6.0 m).
	boss.global_position = arena.center + Vector3(0.0, 0.05, -18.0)
	boss.velocity = Vector3.ZERO
	player.global_position = arena.center + Vector3(0.0, 0.05, 8.0)
	player.velocity = Vector3.ZERO
	await _wait_physics(2)
	director.set_boss_ai_enabled(true)

	var is_ranged := boss.profile != null and boss.profile.trait_kind == BossProfile.TraitKind.FROST_DOMAIN
	var is_sky := boss.profile != null and boss.profile.trait_kind == BossProfile.TraitKind.SKY_SERAPH
	var target_range := 14.0 if is_ranged else (12.0 if is_sky else 6.0)
	var approach_sec := -1.0
	var first_action_sec := -1.0
	for f in 900:
		await physics_frame
		var dist := Vector2(boss.global_position.x - player.global_position.x,
			boss.global_position.z - player.global_position.z).length()
		if first_action_sec < 0.0 and boss._state == Boss.State.ATTACK:
			first_action_sec = float(f + 1) / 60.0
		if dist <= target_range:
			approach_sec = float(f + 1) / 60.0
			break

	# Đo 2: Giao chiến sát vành đai lan can ngoài (r = radius - 2.0m, 12 s = 720 ticks, tốc độ chạy ~5.2 m/s)
	var orbit_r := radius - 2.0
	var ang_step := 5.2 / (orbit_r * 60.0)
	var chase_ticks := 0
	var stuck_ticks := 0
	var parapet_hits := 0
	var stuck_samples: Array[String] = []
	boss.global_position = arena.center + Vector3(cos(-0.22) * (orbit_r - 2.2), 0.55, sin(-0.22) * (orbit_r - 2.2))
	boss.velocity = Vector3.ZERO
	for f in 720:
		var ang := float(f) * ang_step
		player.global_position = arena.center + Vector3(cos(ang) * orbit_r, 0.55, sin(ang) * orbit_r)
		var prev_pos := boss.global_position
		await physics_frame
		var d_player := Vector2(boss.global_position.x - player.global_position.x,
			boss.global_position.z - player.global_position.z).length()
		# Khuỵu lấy đà trước cú xung phong là đứng yên có chủ ý, không tính là kẹt.
		if (boss._state == Boss.State.CHASE or boss._state == Boss.State.AERIAL) and d_player > 4.5 \
				and not boss.tactics.dash.winding():
			chase_ticks += 1
			var moved := Vector2(boss.global_position.x - prev_pos.x, boss.global_position.z - prev_pos.z).length()
			if moved < 0.01:
				stuck_ticks += 1
				if stuck_samples.size() < 3:
					var cols := []
					for ci in boss.get_slide_collision_count():
						var c := boss.get_slide_collision(ci).get_collider()
						if c is Node:
							cols.append((c as Node).name)
					stuck_samples.append("f=%d pos=(%.1f,%.2f,%.1f) vel=(%.2f,%.2f) cols=%s" % [
						f, boss.global_position.x, boss.global_position.y, boss.global_position.z,
						boss.velocity.x, boss.velocity.z, str(cols)
					])
		for i in boss.get_slide_collision_count():
			var col := boss.get_slide_collision(i).get_collider()
			if col is Node and (String((col as Node).name).begins_with("OuterParapet_") or String((col as Node).name).begins_with("ArenaBoundary_")):
				parapet_hits += 1
				break

	var stuck_pct := (100.0 * float(stuck_ticks) / float(maxi(chase_ticks, 1))) if chase_ticks > 0 else 0.0
	var b_r := Vector2(boss.global_position.x - arena.center.x, boss.global_position.z - arena.center.z).length()
	print("BOSS_METRIC r=%.1f boss=%s range<=%.0fm_s=%.2f first_atk_s=%.2f stuck_pct=%.1f (%d/%d) parapet_hits=%d final_r=%.2f samples=%s" % [
		radius, boss.display_name, target_range, approach_sec, first_action_sec, stuck_pct, stuck_ticks, chase_ticks, parapet_hits, b_r, str(stuck_samples)
	])
	_check(approach_sec > 0.0 and approach_sec < 15.0,
		"Boss %s (r=%.0f) tiep can tam danh <=%.0fm trong <15s (%.2fs)" % [boss.display_name, radius, target_range, approach_sec])
	_check(b_r <= radius + 0.1,
		"Boss %s (r=%.0f) khong lot ra ngoai lan can (final_r=%.2f)" % [boss.display_name, radius, b_r])
	_check(stuck_pct < 20.0,
		"Boss %s (r=%.0f) ti le ket thap (<20%%, got %.1f%%)" % [boss.display_name, radius, stuck_pct])
	p_health.set_invulnerable(false)


## Đo đường chạy dài: Boss xuất phát sát rìa (r - CROSS_EDGE_MARGIN), đã truy đuổi, người chơi đứng yên cách
## CROSS_START_DIST về phía tâm sân. Trục Z là hành lang bậc thềm trống; trục X đi xuyên 2 đại trụ ở 0° và 180°.
func _cross_arena_chase(director: ArenaDirector, arena: ArenaBuilder, boss_idx: int, radius: float,
		axis: Vector3, axis_name: String) -> void:
	director.set_boss_ai_enabled(false)
	director.select_boss(boss_idx, false)
	await _wait_physics(4)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	var p_health := player.get_node("Health") as Health
	p_health.set_invulnerable(true)
	var is_ranged := boss.profile != null and boss.profile.trait_kind == BossProfile.TraitKind.FROST_DOMAIN
	var is_sky := boss.profile != null and boss.profile.trait_kind == BossProfile.TraitKind.SKY_SERAPH
	var target_range := 14.0 if is_ranged else (12.0 if is_sky else 6.0)
	var edge := radius - CROSS_EDGE_MARGIN
	var player_at := arena.center + axis * (CROSS_START_DIST - edge) + Vector3(0.0, 0.55, 0.0)
	boss.global_position = arena.center + axis * -edge + Vector3(0.0, 0.55, 0.0)
	boss.velocity = Vector3.ZERO
	player.global_position = player_at
	player.velocity = Vector3.ZERO
	await _wait_physics(2)
	director.set_boss_ai_enabled(true)
	boss._state = Boss.State.CHASE
	var reach_sec := -1.0
	for f in CROSS_MAX_TICKS:
		await physics_frame
		player.global_position = player_at
		var dist := Vector2(boss.global_position.x - player.global_position.x,
			boss.global_position.z - player.global_position.z).length()
		if dist <= target_range:
			reach_sec = float(f + 1) / 60.0
			break
	print("CROSS_METRIC r=%.1f axis=%s boss=%s start_dist=%.0fm reach<=%.0fm_s=%.2f" % [
		radius, axis_name, boss.display_name, CROSS_START_DIST, target_range, reach_sec])
	_check(reach_sec > 0.0,
		"Boss %s (r=%.0f, truc %s) bang qua san toi tam danh <=%.0fm trong %.0fs (%.2fs)" % [
			boss.display_name, radius, axis_name, target_range, float(CROSS_MAX_TICKS) / 60.0, reach_sec])
	p_health.set_invulnerable(false)


func _wait_physics(frames: int) -> void:
	for _i in frames:
		await physics_frame
