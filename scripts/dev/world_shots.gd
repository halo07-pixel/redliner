class_name WorldShots
extends Node
## Tự động chụp screenshot các trạng thái khi chạy `scenes/world.tscn -- auto_shots`
## với biến môi trường `SHOT=<thu_muc_anh>`.

@export var director: ArenaDirector
@export var sandbox_panel: SandboxPanel
@export var damage_numbers: DamageNumbers
@export var themes: Array[ArenaTheme] = []


func _ready() -> void:
	if not ("auto_shots" in OS.get_cmdline_user_args()):
		return
	call_deferred(&"_run")


func _run() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)

	if director:
		director.set_boss_ai_enabled(false)

	# --- Milestone 2A: 5 ảnh mới ---
	await _shot_boss2_frost()
	await _shot_boss3_sky()
	await _shot_training_dummy()
	await _shot_sandbox_boss_select()
	await _shot_boss_rush_next()

	get_tree().quit(0)


func _shot_boss2_frost() -> void:
	if director == null:
		return
	director.select_boss(1, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = boss.global_position + Vector3(2.2, 0.0, 8.6)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 1.6)
	var barrier := player.get_node_or_null("Barrier") as Barrier
	if barrier:
		var flat_to_boss := boss.global_position - player.global_position
		flat_to_boss.y = 0.0
		barrier.set_facing(flat_to_boss.normalized())
		barrier.raise(3)
	boss.ai_enabled = true
	boss._phase = 2
	var fan: BossAttack = load("res://data/boss/frost_fan.tres") as BossAttack
	var flat := player.global_position - boss.global_position
	flat.y = 0.0
	boss.body.rotation.y = atan2(-flat.x, -flat.z)
	boss._start_attack(fan, player, flat)
	# Đợi qua hit_time (~0.65 s / 1.25 = 0.52 s) để thấy 5 đạn băng xòe quạt bay về kết giới F.
	for _i in 44:
		await get_tree().physics_frame
	boss.ai_enabled = false
	await _wait_frames(2)
	_save("m2_boss2_frost")


func _shot_boss3_sky() -> void:
	if director == null:
		return
	director.select_boss(2, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = boss.global_position + Vector3(2.8, 0.0, 10.0)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 3.8)
	boss.ai_enabled = true
	var barrage: BossAttack = load("res://data/boss/sky_barrage.tres") as BossAttack
	var flat := player.global_position - boss.global_position
	flat.y = 0.0
	boss.body.rotation.y = atan2(-flat.x, -flat.z)
	boss._start_attack(barrage, player, flat)
	for _i in 58:
		await get_tree().physics_frame
	boss.ai_enabled = false
	await _wait_frames(2)
	_save("m2_boss3_sky")


func _shot_training_dummy() -> void:
	if director == null:
		return
	director.select_boss(0, true)
	director.set_dummy_enabled(true)
	await _wait_frames(6)
	var player := director.player
	var dummy := director.get_dummy()
	if is_instance_valid(player) and is_instance_valid(dummy):
		player.global_position = dummy.global_position + Vector3(-2.6, 0.0, 3.2)
		_aim_player_and_camera(player, dummy.get_lock_point())
		var lock_on := player.get_node_or_null("LockOn") as LockOn
		if lock_on and lock_on.target != dummy:
			lock_on._set_target(dummy)
		await _wait_frames(6)
		dummy.hurtbox.hit(48.0, Vector3.ZERO, player)
		await _wait_frames(8)
		dummy.hurtbox.hit(76.0, Vector3.ZERO, player)
		await _wait_frames(10)
	_save("m2_training_dummy")


func _shot_sandbox_boss_select() -> void:
	if director:
		director.set_dummy_enabled(true)
	if sandbox_panel:
		sandbox_panel.set_open(true)
	await _wait_frames(8)
	_save("m2_sandbox_boss_select")
	if sandbox_panel:
		sandbox_panel.set_open(false)
	if director:
		director.set_dummy_enabled(false)


func _shot_boss_rush_next() -> void:
	if director == null:
		return
	director.set_mode(ArenaDirector.Mode.BOSS_RUSH)
	director.select_boss(0, true)
	await _wait_frames(6)
	if is_instance_valid(director.boss):
		director.boss.health.take_damage(120.0, director.player)
		await _wait_frames(3)
		director.boss.health.take_damage(9999.0, director.player)
		await _wait_frames(12)
	_save("m2_boss_rush_next")


func _aim_player_and_camera(player: Node3D, look_target: Vector3) -> void:
	var to_tgt := look_target - (player.global_position + Vector3.UP * 1.4)
	var flat := Vector3(to_tgt.x, 0.0, to_tgt.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length_squared() > 0.0001 else 0.0
	var horiz := maxf(flat.length(), 0.1)
	var pitch := clampf(atan2(to_tgt.y, horiz) - 0.12, -0.7, 0.45)
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.rotation.y = yaw
	var cam := player.get_node_or_null("CameraRig") as CameraRig
	if cam:
		cam._yaw = yaw
		cam._pitch = pitch
		cam.yaw_changed.emit(yaw)
		cam.pitch_changed.emit(pitch)


func _wait_frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _save(filename: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir == "":
		return
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [dir, filename]
	img.save_png(path)
	print("Saved ", path)
