extends "res://tests/test_base.gd"
## Kiểm chứng Đợt 2 Chiều sâu Hành động (`feature/action-depth-w2`):
## 1) Clip & AnimationTree: 5 clip cơ bản + 5 clip gs/* + ExhaustedIdle/HeavyExhaustedIdle + 8 OneShot chuyển pha
##    + SoundSynth.make_hard_stop() & make_heavy_land() + CombatAudio preload.
## 2) Gậy (baton): run_started + RunStartShot, pivoted_180 + Pivot180Shot (và không kích khi lock-on strafe),
##    hard_stopped + HardStopShot (fade out khi bấm di chuyển), land_light vs heavy_landed (>= 8 m/s,
##    hãm ngang *0.25, lock 0.22s, hủy bởi roll, LandHeavyShot), exhausted_idle (<20% vào, >=30% thoát).
## 3) Đại kiếm (greatsword): HeavyRunStartShot, HeavyPivot180Shot (kể cả khi lock-on), HeavyHardStopShot
##    (không đụng slide_braked), HeavyLandHeavyShot (hủy lock bởi guard), HeavyExhaustedIdle (<20% / >=30%).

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


func _shot_active(shot_name: String) -> bool:
	return bool(_tree.get("parameters/%s/active" % shot_name))


func _release_all() -> void:
	for act: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"roll", &"sprint", &"attack", &"defense"]:
		if Input.is_action_pressed(act):
			Input.action_release(act)


func _run() -> void:
	# 1) Kiểm tra SoundSynth WAV hợp lệ.
	var stop_wav := SoundSynth.make_hard_stop()
	_check(stop_wav != null and stop_wav.format == AudioStreamWAV.FORMAT_16_BITS \
		and stop_wav.mix_rate == SoundSynth.MIX_RATE and stop_wav.data.size() > 0,
		"SoundSynth.make_hard_stop() sinh WAV 16-bit 44.1kHz hợp lệ")
	var land_wav := SoundSynth.make_heavy_land()
	_check(land_wav != null and land_wav.format == AudioStreamWAV.FORMAT_16_BITS \
		and land_wav.mix_rate == SoundSynth.MIX_RATE and land_wav.data.size() > 0,
		"SoundSynth.make_heavy_land() sinh WAV 16-bit 44.1kHz hợp lệ")

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(12)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	var boss := director.boss as Boss
	boss.global_position = Vector3(0.0, 0.1, -30.0)
	var stamina := _player.get_node("Stamina") as Stamina
	var inventory := _player.get_node("Inventory") as Inventory
	var lock_on := _player.get_node("LockOn") as LockOn
	var sword_guard := _player.get_node("SwordGuard") as SwordGuard
	var combat_audio := _player.get_node("CombatAudio") as CombatAudio
	var sword: ItemData = load("res://data/items/greatsword.tres")

	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]
	var anim_player: AnimationPlayer = _player.get_node("Body/Model").find_child("AnimationPlayer", true, false)

	_check(combat_audio.get("_hard_stop") != null and combat_audio.get("_heavy_land") != null,
		"CombatAudio khởi tạo sẵn _hard_stop & _heavy_land")

	for clip: StringName in [&"run_start", &"hard_stop", &"pivot_180", &"land_heavy", &"exhausted_idle"]:
		_check(anim_player.has_animation(clip), "Model AnimationPlayer có clip %s" % clip)
	for clip: StringName in [&"gs/run_start", &"gs/hard_stop", &"gs/pivot_180", &"gs/land_heavy", &"gs/exhausted_idle"]:
		_check(_tree.has_animation(clip), "AnimationTree có clip %s" % clip)
	var states_machine := _tree.tree_root.get_node(&"States") as AnimationNodeStateMachine
	_check(states_machine.has_node(&"ExhaustedIdle") and states_machine.has_node(&"HeavyExhaustedIdle"),
		"AnimationNodeStateMachine có ExhaustedIdle & HeavyExhaustedIdle")
	for shot: StringName in [
		&"RunStartShot", &"Pivot180Shot", &"HardStopShot", &"LandHeavyShot",
		&"HeavyRunStartShot", &"HeavyPivot180Shot", &"HeavyHardStopShot", &"HeavyLandHeavyShot",
	]:
		_check(_tree.tree_root.has_node(shot), "AnimationTree có OneShot %s" % shot)

	# Đếm tín hiệu chuyển pha (dùng Dictionary để lambda cập nhật theo tham chiếu).
	var counts := {
		"run_start": 0,
		"hard_stop": 0,
		"pivot": 0,
		"light_land": 0,
		"slide_brake": 0,
	}
	var heavy_lands: Array = []
	var exhausted_events: Array = []
	_player.run_started.connect(func(_d: Vector3) -> void: counts["run_start"] += 1)
	_player.hard_stopped.connect(func(_p: Vector3, _d: Vector3, _s: float) -> void: counts["hard_stop"] += 1)
	_player.pivoted_180.connect(func(_d: Vector3) -> void: counts["pivot"] += 1)
	_player.landed.connect(func(_s: float) -> void: counts["light_land"] += 1)
	_player.heavy_landed.connect(func(pos: Vector3, s: float) -> void: heavy_lands.append({"pos": pos, "speed": s}))
	_player.slide_braked.connect(func(_p: Vector3, _d: Vector3) -> void: counts["slide_brake"] += 1)
	_player.exhausted_changed.connect(func(ex: bool) -> void: exhausted_events.append(ex))

	# ----------------------------------------------------------------
	# 2) Gậy (Baton): run_started, pivoted_180, hard_stopped, heavy_landed, exhausted_idle
	# ----------------------------------------------------------------
	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(5)
	_release_all()
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(10)

	# 2a) run_started + RunStartShot
	var rs0: int = counts["run_start"]
	Input.action_press(&"move_forward")
	await _frames(2)
	_check(counts["run_start"] == rs0 + 1 and _shot_active("RunStartShot"),
		"Gậy: từ đứng yên chạy tới phát run_started & bật RunStartShot (rs=%d->%d active=%s vel=%.2f)" % [
			rs0, counts["run_start"], _shot_active("RunStartShot"), Vector2(_player.velocity.x, _player.velocity.z).length()])

	# 2b) pivoted_180 + Pivot180Shot
	Input.action_press(&"sprint")
	await _frames(26)  # đủ tốc >= 4.5 m/s
	var pv0: int = counts["pivot"]
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	await _frames(2)
	_check(counts["pivot"] == pv0 + 1 and _shot_active("Pivot180Shot"),
		"Gậy: đổi hướng >= 135° khi đang chạy phát pivoted_180 & bật Pivot180Shot (pv=%d->%d active=%s vel=%.2f)" % [
			pv0, counts["pivot"], _shot_active("Pivot180Shot"), Vector2(_player.velocity.x, _player.velocity.z).length()])
	_release_all()
	await _frames(36)

	# Lock-on strafe với gậy KHÔNG được phát pivoted_180
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	lock_on.target = boss
	_player.set_lock_target(boss)
	await _frames(6)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(26)
	pv0 = counts["pivot"]
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	await _frames(3)
	_check(counts["pivot"] == pv0, "Gậy khóa mục tiêu (strafe): không phát pivoted_180")
	_release_all()
	lock_on.target = null
	_player.set_lock_target(null)
	await _frames(36)

	# 2c) hard_stopped + HardStopShot + fade out khi di chuyển lại
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	_player._on_camera_yaw_changed(0.0)
	await _frames(6)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(26)
	var hs0: int = counts["hard_stop"]
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _frames(2)
	_check(counts["hard_stop"] == hs0 + 1 and _shot_active("HardStopShot"),
		"Gậy: buông phím khi chạy >= 4.5 m/s phát hard_stopped & bật HardStopShot (hs=%d->%d active=%s vel=%.2f)" % [
			hs0, counts["hard_stop"], _shot_active("HardStopShot"), Vector2(_player.velocity.x, _player.velocity.z).length()])
	Input.action_press(&"move_forward")
	await _frames(10)
	_check(not _shot_active("HardStopShot"), "Gậy: bấm di chuyển lại fade out HardStopShot")
	_release_all()
	await _frames(35)

	# 2d) Light landing vs Heavy landing (Baton)
	_player.global_position = Vector3(0.0, 0.25, 4.0)
	_player.velocity = Vector3(0.0, -5.2, 0.0)
	var ll0: int = counts["light_land"]
	var hl0 := heavy_lands.size()
	for _i in 25:
		await _frames(1)
		if _player.is_on_floor():
			break
	await _frames(1)
	_check(counts["light_land"] == ll0 + 1 and heavy_lands.size() == hl0 and not _shot_active("LandHeavyShot"),
		"Rơi nhẹ (< 8 m/s): chỉ phát landed, không kích heavy_landed/LandHeavyShot (ll=%d->%d hl=%d->%d active=%s)" % [
			ll0, counts["light_land"], hl0, heavy_lands.size(), _shot_active("LandHeavyShot")])
	await _frames(15)

	_player.global_position = Vector3(0.0, 3.2, 4.0)
	_player.velocity = Vector3(4.0, -9.5, 0.0)
	ll0 = counts["light_land"]
	hl0 = heavy_lands.size()
	var landed_heavy := false
	for _i in 30:
		await _frames(1)
		if _player.is_on_floor():
			landed_heavy = true
			break
	await _frames(1)
	_check(landed_heavy and heavy_lands.size() == hl0 + 1 and counts["light_land"] == ll0 + 1,
		"Rơi nặng (>= 8 m/s): phát cả heavy_landed và landed (hl=%d)" % heavy_lands.size())
	_check(_shot_active("LandHeavyShot"), "Gậy: rơi nặng bật LandHeavyShot (hl=%s)" % str(heavy_lands))
	_check(absf(_player.velocity.x) < 2.0, "Rơi nặng hãm vận tốc ngang *0.25 (vx=%.2f)" % _player.velocity.x)
	Input.action_press(&"move_forward")
	await _frames(4)
	_check(Vector2(_player.velocity.x, _player.velocity.z).length() < 1.0,
		"Rơi nặng khóa chạy/đi trong HEAVY_LAND_LOCK (0.22 s)")
	Input.action_release(&"move_forward")
	await _frames(20)

	# Hủy lock rơi nặng ngay bằng roll
	_player.global_position = Vector3(0.0, 3.2, 4.0)
	_player.velocity = Vector3(0.0, -9.5, 0.0)
	for _i in 30:
		await _frames(1)
		if _player.is_on_floor():
			break
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	_check(_player._state == _player.State.ROLL, "Rơi nặng bấm roll hủy lock ngay lập tức")
	await _frames(40)

	# 2e) ExhaustedIdle (Baton: <20% vào, 25% giữ, >=30% thoát)
	_player.global_position = Vector3(0.0, 0.1, 4.0)
	_player.velocity = Vector3.ZERO
	await _frames(20)
	stamina.current = stamina.max_stamina
	exhausted_events.clear()
	stamina.try_use(81.0)  # -> 19.0 (< 20%)
	await _frames(20)
	_check(_player.is_exhausted() and exhausted_events.size() == 1 and exhausted_events[0] == true,
		"Gậy: stamina < 20%% vào trạng thái is_exhausted()")
	_check(_state() == &"ExhaustedIdle", "Gậy: cạn thể lực đứng yên chuyển sang ExhaustedIdle (đang %s)" % _state())
	stamina.restore(6.0)  # -> 25.0 (25%, giữa 20%..30%)
	await _frames(15)
	_check(_player.is_exhausted() and _state() == &"ExhaustedIdle",
		"Hysteresis 25%% giữ nguyên ExhaustedIdle")
	stamina.restore(6.0)  # -> 31.0 (>= 30%)
	await _frames(20)
	_check(not _player.is_exhausted() and _state() == &"Idle",
		"Gậy: hồi >= 30%% thoát ExhaustedIdle về Idle (đang %s)" % _state())

	# ----------------------------------------------------------------
	# 3) Đại kiếm (Greatsword): HeavyRunStartShot, HeavyPivot180Shot, HeavyHardStopShot, HeavyLandHeavyShot, HeavyExhaustedIdle
	# ----------------------------------------------------------------
	_check(inventory.quick_transfer(&"bag", inventory.bag.find(sword)), "Trang bị đại kiếm")
	await _frames(25)
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	_player._on_camera_yaw_changed(0.0)
	stamina.current = stamina.max_stamina
	await _frames(15)

	# 3a) HeavyRunStartShot
	rs0 = counts["run_start"]
	Input.action_press(&"move_forward")
	await _frames(2)
	_check(counts["run_start"] == rs0 + 1 and _shot_active("HeavyRunStartShot"),
		"Đại kiếm: từ đứng yên chạy tới phát run_started & bật HeavyRunStartShot (rs=%d->%d active=%s vel=%.2f)" % [
			rs0, counts["run_start"], _shot_active("HeavyRunStartShot"), Vector2(_player.velocity.x, _player.velocity.z).length()])

	# 3b) HeavyPivot180Shot (kể cả khi đang lock-on)
	Input.action_press(&"sprint")
	lock_on.target = boss
	_player.set_lock_target(boss)
	await _frames(26)
	pv0 = counts["pivot"]
	Input.action_release(&"move_forward")
	Input.action_press(&"move_back")
	await _frames(2)
	_check(counts["pivot"] == pv0 + 1 and _shot_active("HeavyPivot180Shot"),
		"Đại kiếm (kể cả đang lock-on): quay đầu >= 135° phát pivoted_180 & bật HeavyPivot180Shot (pv=%d->%d active=%s)" % [
			pv0, counts["pivot"], _shot_active("HeavyPivot180Shot")])
	_release_all()
	lock_on.target = null
	_player.set_lock_target(null)
	await _frames(36)

	# 3c) HeavyHardStopShot (không đụng slide_braked)
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	_player._on_camera_yaw_changed(0.0)
	await _frames(8)
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(26)
	hs0 = counts["hard_stop"]
	var sb0: int = counts["slide_brake"]
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _frames(2)
	_check(counts["hard_stop"] == hs0 + 1 and _shot_active("HeavyHardStopShot") and counts["slide_brake"] == sb0,
		"Đại kiếm: phanh từ chạy thường phát hard_stopped & HeavyHardStopShot (hs=%d->%d active=%s sb=%d->%d)" % [
			hs0, counts["hard_stop"], _shot_active("HeavyHardStopShot"), sb0, counts["slide_brake"]])
	Input.action_press(&"move_forward")
	await _frames(10)
	_check(not _shot_active("HeavyHardStopShot"), "Đại kiếm: bấm di chuyển lại fade out HeavyHardStopShot")
	_release_all()
	await _frames(36)

	# 3d) HeavyLandHeavyShot + hủy lock bởi guard
	_player.global_position = Vector3(0.0, 3.2, 4.0)
	_player.velocity = Vector3(4.0, -9.5, 0.0)
	hl0 = heavy_lands.size()
	for _i in 30:
		await _frames(1)
		if _player.is_on_floor():
			break
	await _frames(1)
	_check(heavy_lands.size() == hl0 + 1 and _shot_active("HeavyLandHeavyShot"),
		"Đại kiếm: rơi nặng >= 8 m/s phát heavy_landed & bật HeavyLandHeavyShot (hl=%d->%d active=%s)" % [
			hl0, heavy_lands.size(), _shot_active("HeavyLandHeavyShot")])
	_check(absf(_player.velocity.x) < 2.0, "Đại kiếm: rơi nặng hãm vận tốc ngang *0.25")
	Input.action_press(&"defense")
	await _frames(2)
	_check(sword_guard.is_guarding() and _player._heavy_land_lock_left <= 0.0,
		"Đại kiếm: bấm đỡ kiếm (F) hủy lock rơi nặng ngay lập tức")
	Input.action_release(&"defense")
	await _frames(25)

	# 3e) HeavyExhaustedIdle (<20% vào, 25% giữ, >=30% thoát)
	_player.global_position = Vector3(0.0, 0.1, 4.0)
	_player.velocity = Vector3.ZERO
	await _frames(20)
	stamina.current = stamina.max_stamina
	stamina.try_use(81.0)  # -> 19.0
	await _frames(20)
	_check(_player.is_exhausted() and _state() == &"HeavyExhaustedIdle",
		"Đại kiếm: stamina < 20%% chuyển sang HeavyExhaustedIdle (đang %s)" % _state())
	stamina.restore(6.0)  # -> 25.0
	await _frames(15)
	_check(_player.is_exhausted() and _state() == &"HeavyExhaustedIdle",
		"Đại kiếm: hysteresis 25%% giữ nguyên HeavyExhaustedIdle")
	stamina.restore(6.0)  # -> 31.0
	await _frames(20)
	_check(not _player.is_exhausted() and _state() == &"HeavyIdle",
		"Đại kiếm: hồi >= 30%% thoát HeavyExhaustedIdle về HeavyIdle (đang %s)" % _state())

	_release_all()
	world.queue_free()
	await _frames(3)
	print("locomotion_transitions_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
