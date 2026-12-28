extends "res://tests/test_base.gd"
## Kiểm chứng Đợt 1 Chiều sâu Hành động (`feature/action-depth-w1`):
## 1) Clip & node AnimationTree (DoubleDashShot, SlideBrakeShot, RollAttackShot, BackstepLungeShot, SettleShot)
##    + SoundSynth.make_chain_dash() & SoundSynth.make_slide_brake() hợp lệ.
## 2) Double-Dash: bấm roll trong 0.25 s cuối của dash/backstep -> trừ CHAIN_DASH_STAMINA, phát chain_dashed,
##    bật DoubleDashShot, làm mới i-frame, tối đa 1 lần mỗi cú dash.
## 3) Slide-Brake: buông phím di chuyển cuối dash tới / rush -> phát slide_braked, bật SlideBrakeShot,
##    trượt ngắn (~0.22 s) giữ tổng dash+slide < 7.5 m, sinh tia lửa ở GreatswordFx, hủy ngay khi bấm di chuyển.
## 4) Roll-Attack & Backstep-Lunge: bấm attack trong 0.28 s cuối dash/double_dash -> RollAttackShot (1.35x, hất lên,
##    step=5) và nối sang Slash2Shot; cuối backstep -> BackstepLungeShot (1.5x, lao tới, step=6); kiểm cả gậy 1.35x.
## 5) Stylish Settle: sau đòn/lướt đứng yên -> bật SettleShot; bấm move_forward, attack, hoặc defense hủy ngay.

var _player: CharacterBody3D
var _combat: PlayerCombat
var _tree: AnimationTree
var _hits: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _shot_active(shot_name: String) -> bool:
	return bool(_tree.get("parameters/%s/active" % shot_name))


func _send_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	_combat._unhandled_input(ev)


func _release_all() -> void:
	for act: StringName in [&"move_forward", &"move_back", &"move_left", &"move_right", &"roll", &"sprint", &"attack", &"defense"]:
		if Input.is_action_pressed(act):
			Input.action_release(act)


func _dummy(at: Vector3) -> Node3D:
	var holder := Node3D.new()
	var health := Health.new()
	health.name = "Health"
	health.max_health = 1000.0
	holder.add_child(health)
	var hurtbox := Hurtbox.new()
	hurtbox.name = "Hurtbox"
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.health = health
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.55
	shape.shape = sphere
	hurtbox.add_child(shape)
	holder.add_child(hurtbox)
	root.add_child(holder)
	holder.global_position = at
	hurtbox.hit_received.connect(func(dmg: float, impulse: Vector3, _src: Node) -> void:
		_hits.append({"dmg": dmg, "impulse": impulse}))
	return holder


func _wait_for_settle(max_frames: int = 110) -> bool:
	for _i in max_frames:
		await _frames(1)
		if _shot_active("SettleShot"):
			return true
	return false


func _run() -> void:
	# 1) Kiểm tra SoundSynth WAV hợp lệ.
	var chain_wav := SoundSynth.make_chain_dash()
	_check(chain_wav != null and chain_wav.format == AudioStreamWAV.FORMAT_16_BITS \
		and chain_wav.mix_rate == SoundSynth.MIX_RATE and chain_wav.data.size() > 0,
		"SoundSynth.make_chain_dash() sinh WAV 16-bit 44.1kHz hợp lệ")
	var brake_wav := SoundSynth.make_slide_brake()
	_check(brake_wav != null and brake_wav.format == AudioStreamWAV.FORMAT_16_BITS \
		and brake_wav.mix_rate == SoundSynth.MIX_RATE and brake_wav.data.size() > 0,
		"SoundSynth.make_slide_brake() sinh WAV 16-bit 44.1kHz hợp lệ")

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(12)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_combat = _player.get_node("Combat") as PlayerCombat
	var boss := director.boss as Boss
	boss.global_position = Vector3(0.0, 0.1, -30.0)
	var stamina := _player.get_node("Stamina") as Stamina
	var health := _player.get_node("Health") as Health
	var inventory := _player.get_node("Inventory") as Inventory
	var gs_fx := _player.get_node("GreatswordFx") as GreatswordFX
	var combat_audio := _player.get_node("CombatAudio") as CombatAudio
	var sword: ItemData = load("res://data/items/greatsword.tres")
	var baton: ItemData = load("res://data/items/baton.tres")

	_tree = _player.get_node("Animator").find_children("*", "AnimationTree", true, false)[0]

	_check(combat_audio.get("_chain_dash") != null and combat_audio.get("_slide_brake") != null,
		"CombatAudio khởi tạo sẵn stream _chain_dash & _slide_brake")

	# Trang bị đại kiếm.
	_check(inventory.quick_transfer(&"bag", inventory.bag.find(sword)), "Trang bị được đại kiếm")
	await _frames(20)

	for clip: StringName in [&"gs/double_dash", &"gs/slide_brake", &"gs/roll_attack", &"gs/backstep_lunge", &"gs/settle"]:
		_check(_tree.has_animation(clip), "AnimationTree có clip %s" % clip)
	for shot: StringName in [&"DoubleDashShot", &"SlideBrakeShot", &"RollAttackShot", &"BackstepLungeShot", &"SettleShot"]:
		_check(_tree.tree_root.has_node(shot), "AnimationTree có OneShot %s" % shot)

	# ----------------------------------------------------------------
	# 2) Double-Dash (dash tới -> nối + tối đa 1 lần + i-frame + stamina + nối từ backstep)
	# ----------------------------------------------------------------
	var chain_events: Array = []
	_player.chain_dashed.connect(func(dir: Vector3, step_idx: int) -> void:
		chain_events.append({"dir": dir, "step": step_idx}))

	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(4)

	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	await _frames(7)  # ~0.15 s vào dash (còn ~0.20 s <= 0.25 s)

	var stam_before := stamina.current
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")

	_check(chain_events.size() == 1 and int(chain_events[0]["step"]) == 1,
		"Double-Dash phát signal chain_dashed (count=%d)" % chain_events.size())
	_check(_player.is_chain_dashing(), "Player ở trạng thái is_chain_dashing()")
	_check(_shot_active("DoubleDashShot"), "DoubleDashShot kích hoạt khi nối lướt")
	_check(absf((stam_before - stamina.current) - _player.CHAIN_DASH_STAMINA) < 0.5,
		"Double-Dash tốn CHAIN_DASH_STAMINA (%.1f)" % (stam_before - stamina.current))
	await _frames(2)  # đủ tuổi i-frame của cú nối mới (>= 0.05 * 0.55 = 0.0275 s)
	_check(health.invulnerable, "Double-Dash làm mới i-frames")

	# Thử bấm roll lần 2 trong 0.25 s cuối của Double-Dash -> không được nối thêm.
	await _frames(7)
	var stam_mid := stamina.current
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	_check(chain_events.size() == 1, "Giới hạn tối đa 1 lần chain mỗi cú dash (count=%d)" % chain_events.size())
	_check(is_equal_approx(stamina.current, stam_mid), "Bấm roll lần 2 không trừ thêm stamina")
	await _frames(35)

	# Double-Dash từ Backstep (lăn không hướng -> trong 0.25 s cuối bấm roll).
	_release_all()
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	await _frames(4)
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	await _frames(7)
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	_check(chain_events.size() == 2 and _player.is_chain_dashing() and _shot_active("DoubleDashShot"),
		"Backstep nối sang Double-Dash thành công (events=%d)" % chain_events.size())
	await _frames(40)

	# ----------------------------------------------------------------
	# 3) Slide-Brake (cuối dash tới, cuối rush, tổng < 7.5m, tia lửa GreatswordFx, hủy khi di chuyển)
	# ----------------------------------------------------------------
	var brake_events: Array = []
	_player.slide_braked.connect(func(pos: Vector3, dir: Vector3) -> void:
		brake_events.append({"pos": pos, "dir": dir}))

	_release_all()
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(6)

	var dash_start := _player.global_position
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")

	var saw_brake := false
	var saw_shot := false
	var saw_sparks := false
	var brake_frames := 0
	for _i in 45:
		await _frames(1)
		if _player.is_slide_braking():
			saw_brake = true
			brake_frames += 1
			if _shot_active("SlideBrakeShot"):
				saw_shot = true
			var fx_particles := gs_fx.find_children("*", "GPUParticles3D", false, false)
			if fx_particles.size() >= 2:
				saw_sparks = true

	var dash_slide_dist := _player.global_position.distance_to(dash_start)
	_check(brake_events.size() == 1 and saw_brake, "Buông phím cuối dash tới phát slide_braked & vào is_slide_braking()")
	_check(saw_shot, "SlideBrakeShot kích hoạt khi phanh trượt")
	_check(saw_sparks, "GreatswordFx sinh GPUParticles3D tia lửa & bụi khi slide_braked")
	_check(brake_frames >= 10 and brake_frames <= 17, "Slide-Brake kéo dài ~0.22 s (%d khung)" % brake_frames)
	_check(dash_slide_dist > 5.0 and dash_slide_dist < 7.5,
		"Tổng quãng dash + slide < 7.5 m (%.2f m)" % dash_slide_dist)
	_check(not _player.is_slide_braking(), "Hết slide-brake tự về trạng thái bình thường")

	# Slide-Brake từ Rush (giữ sprint sau dash tới rồi buông hết phím).
	await _frames(25)
	_player.global_position = Vector3(0.0, 0.1, 10.0)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	await _frames(26)
	_check(_player.is_rushing(), "Đang chạy bứt (is_rushing) trước khi buông phím")
	var brake_count_before := brake_events.size()
	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	await _frames(3)
	_check(brake_events.size() > brake_count_before and _player.is_slide_braking() and _shot_active("SlideBrakeShot"),
		"Buông phím khi đang rush kích hoạt Slide-Brake & SlideBrakeShot")
	await _frames(25)

	# Hủy Slide-Brake ngay lập tức khi bấm phím di chuyển.
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	await _frames(4)
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	var entered_brake := false
	for _i in 30:
		await _frames(1)
		if _player.is_slide_braking():
			entered_brake = true
			break
	_check(entered_brake, "Vào Slide-Brake để test hủy tức thì")
	Input.action_press(&"move_forward")
	await _frames(2)
	_check(not _player.is_slide_braking(), "Bấm phím di chuyển hủy Slide-Brake ngay lập tức")
	Input.action_release(&"move_forward")
	await _frames(25)

	# ----------------------------------------------------------------
	# 4) Roll-Attack (step=5, 1.35x, hất lên, nối Slash2Shot) & Backstep-Lunge (step=6, 1.5x, lao tới)
	# ----------------------------------------------------------------
	var dummy := _dummy(Vector3(0.0, 1.0, -30.0))
	var swung_steps: Array[int] = []
	_combat.greatsword_swung.connect(func(step: int) -> void: swung_steps.append(step))

	# 4a) Forward dash -> Roll-Attack -> Slash2Shot
	_release_all()
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(4)

	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(10)  # ~0.20 s trong dash 0.35 s -> còn ~0.15 s <= 0.28 s
	_check(_player.in_roll_attack_window() and _player.roll_attack_kind() == 1,
		"Trong 0.28 s cuối forward dash: in_roll_attack_window() == true & kind == 1")

	swung_steps.clear()
	_hits.clear()
	stam_before = stamina.current
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	_check(swung_steps.size() == 1 and swung_steps[0] == 5, "Roll-Attack phát greatsword_swung(5): %s" % str(swung_steps))
	_check(_shot_active("RollAttackShot"), "Roll-Attack kích hoạt RollAttackShot")
	_check(absf((stam_before - stamina.current) - _combat.GS_ROLL_ATK_STAMINA) < 0.5,
		"Roll-Attack tốn GS_ROLL_ATK_STAMINA (%.1f)" % (stam_before - stamina.current))

	# Đặt bia ngay trước mặt trước thời điểm chạm 0.20 s (~12 khung).
	await _frames(9)
	dummy.global_position = _player.global_position + Vector3(0.0, 1.0, -1.7)
	await _frames(8)
	_check(_hits.size() == 1 and absf(float(_hits[0]["dmg"]) - 18.0 * _combat.GS_ROLL_ATK_MULT) < 0.2,
		"Roll-Attack gây 1.35x sát thương (hits=%s)" % str(_hits))
	_check(_hits.size() == 1 and (_hits[0]["impulse"] as Vector3).y >= 3.4,
		"Roll-Attack có lực hất lên >= 3.5 (impulse=%s)" % str(_hits[0]["impulse"] if not _hits.is_empty() else Vector3.ZERO))

	# Bấm nối sang Slash2Shot (sau GS_ROLL_ATK_CHAIN = 0.42 s).
	await _frames(10)
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	await _frames(3)
	_check(_shot_active("Slash2Shot"), "Roll-Attack nối tiếp được sang Slash2Shot")
	await _frames(55)

	# 4b) Double-Dash -> Roll-Attack
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	await _frames(4)
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	await _frames(7)
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(7)  # trong 0.28 s cuối của Double-Dash
	swung_steps.clear()
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	_check(swung_steps.size() == 1 and swung_steps[0] == 5 and _shot_active("RollAttackShot"),
		"Double-Dash nối sang RollAttackShot (step=5)")
	await _frames(55)

	# 4c) Backstep -> Backstep-Lunge (step=6, 1.5x dmg, lao tới nhanh)
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(4)

	Input.action_press(&"roll")  # không bấm di chuyển -> backstep
	await _frames(2)
	Input.action_release(&"roll")
	await _frames(10)  # vào 0.28 s cuối của backstep
	_check(_player.in_roll_attack_window() and _player.roll_attack_kind() == 2,
		"Cuối backstep: roll_attack_kind() == 2")

	swung_steps.clear()
	_hits.clear()
	stam_before = stamina.current
	var lunge_start := _player.global_position
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	_check(swung_steps.size() == 1 and swung_steps[0] == 6, "Backstep-Lunge phát greatsword_swung(6): %s" % str(swung_steps))
	_check(_shot_active("BackstepLungeShot"), "Backstep-Lunge kích hoạt BackstepLungeShot")
	_check(absf((stam_before - stamina.current) - _combat.GS_BACKSTEP_LUNGE_STAMINA) < 0.5,
		"Backstep-Lunge tốn GS_BACKSTEP_LUNGE_STAMINA (%.1f)" % (stam_before - stamina.current))

	await _frames(9)  # ngay trước chạm (0.18 s = 11 khung)
	dummy.global_position = _player.global_position + Vector3(0.0, 1.0, -1.7)
	await _frames(8)
	var lunge_dist := lunge_start.z - _player.global_position.z
	_check(lunge_dist > 2.0, "Backstep-Lunge lao tới nhanh (%.2f m)" % lunge_dist)
	_check(_hits.size() == 1 and absf(float(_hits[0]["dmg"]) - 18.0 * _combat.GS_BACKSTEP_LUNGE_MULT) < 0.2,
		"Backstep-Lunge gây 1.5x sát thương (hits=%s)" % str(_hits))
	await _frames(55)

	# 4d) Baton Roll-Attack (1.35x + hất lên 1.8)
	_check(inventory.move(&"bag", inventory.bag.find(baton), &"equip", &"hand_right"), "Đổi về gậy kiểm Roll-Attack")
	await _frames(15)
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	stamina.current = stamina.max_stamina
	await _frames(4)
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(22)  # ~0.40 s trong roll 0.55 s -> còn ~0.15 s <= 0.28 s
	_hits.clear()
	dummy.global_position = _player.global_position + Vector3(0.0, 1.0, -1.2)
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	await _frames(6)
	_check(_hits.size() == 1 and absf(float(_hits[0]["dmg"]) - baton.damage * _combat.BATON_ROLL_ATK_MULT) < 0.2,
		"Baton Roll-Attack gây 1.35x sát thương (hits=%s)" % str(_hits))
	_check(_hits.size() == 1 and (_hits[0]["impulse"] as Vector3).y >= 1.7,
		"Baton Roll-Attack có knockback_up ~ 1.8 (impulse=%s)" % str(_hits[0]["impulse"] if not _hits.is_empty() else Vector3.ZERO))
	dummy.queue_free()
	await _frames(25)

	# ----------------------------------------------------------------
	# 5) Stylish Settle: kích hoạt sau đòn/lướt đứng yên & hủy ngay khi move_forward / attack / defense
	# ----------------------------------------------------------------
	_check(inventory.move(&"bag", inventory.bag.find(sword), &"equip", &"hand_right"), "Đổi lại đại kiếm kiểm Settle")
	await _frames(20)
	_player.global_position = Vector3(0.0, 0.1, 6.0)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina

	# 5a) Kích hoạt sau đòn chém -> hủy bằng move_forward
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	var settled := await _wait_for_settle(100)
	_check(settled, "Sau đòn đại kiếm đứng yên bật SettleShot")
	Input.action_press(&"move_forward")
	await _frames(2)
	_check(not _shot_active("SettleShot"), "Bấm move_forward hủy SettleShot ngay lập tức")
	Input.action_release(&"move_forward")

	# 5b) Chờ hết cooldown settle (1.2 s) -> backstep đứng yên -> bật SettleShot -> hủy bằng attack
	await _frames(85)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	settled = await _wait_for_settle(90)
	_check(settled, "Sau lướt đứng yên bật lại SettleShot")
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	await _frames(1)
	_check(not _shot_active("SettleShot"), "Bấm attack hủy SettleShot ngay lập tức")

	# 5c) Chờ hết swing + cooldown settle (1.2 s) -> backstep đứng yên -> bật SettleShot -> hủy bằng defense
	await _frames(95)
	_player.velocity = Vector3.ZERO
	stamina.current = stamina.max_stamina
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	settled = await _wait_for_settle(90)
	_check(settled, "Lần 3 bật lại SettleShot sau khi hết cooldown")
	Input.action_press(&"defense")
	await _frames(2)
	_check(not _shot_active("SettleShot"), "Bấm defense hủy SettleShot ngay lập tức")
	Input.action_release(&"defense")

	_release_all()
	world.queue_free()
	await _frames(3)
	print("roll_chain_settle_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
