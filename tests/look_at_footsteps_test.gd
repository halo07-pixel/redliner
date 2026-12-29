extends "res://tests/test_base.gd"
## Kiểm chứng Đợt 3 (`feature/action-depth-w3`):
## 1) SoundSynth.make_footstep(false/true) & CombatAudio preload.
## 2) LookAtRig gắn LookAtModifier vào Skeleton3D; khóa Boss bên phải -> Head/Neck/Chest liếc theo (<= 28°),
##    giảm trọng số về 0 khi đánh/lăn/bỏ khóa.
## 3) Banking khi chạy vòng cung (<= 8°) & độ trễ cổ tay khi dừng đột ngột (<= 10°).
## 4) Call Method tracks phát `foot_planted` (walk/run/gs/walk) và `weapon_scraped` (gs/slide_brake).

var _player: CharacterBody3D
var _combat: PlayerCombat
var _anim: Node


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _send_action(action: StringName, pressed: bool) -> void:
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	_combat._unhandled_input(ev)


func _run() -> void:
	var step_l := SoundSynth.make_footstep(false)
	var step_h := SoundSynth.make_footstep(true)
	_check(step_l != null and step_l.format == AudioStreamWAV.FORMAT_16_BITS and step_l.data.size() > 0,
		"SoundSynth.make_footstep(false) sinh WAV hợp lệ")
	_check(step_h != null and step_h.format == AudioStreamWAV.FORMAT_16_BITS and step_h.data.size() > step_l.data.size(),
		"SoundSynth.make_footstep(true) sinh WAV nặng/dài hơn")

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(12)

	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	_player = director.player as CharacterBody3D
	_combat = _player.get_node("Combat") as PlayerCombat
	_anim = _player.get_node("Animator")
	var boss := director.boss as Boss
	var lock_on := _player.get_node("LockOn") as LockOn
	var inventory := _player.get_node("Inventory") as Inventory
	var combat_audio := _player.get_node("CombatAudio") as CombatAudio
	var sword: ItemData = load("res://data/items/greatsword.tres")
	inventory.quick_transfer(&"bag", inventory.bag.find(load("res://data/items/baton.tres")))
	await _frames(10)
	var look_mod := _player.find_child("LookAtModifier", true, false) as LookAtModifier

	_check(combat_audio.get("_footsteps_light") is Array and combat_audio.get("_footsteps_light").size() == 4 \
		and combat_audio.get("_footsteps_heavy") is Array and combat_audio.get("_footsteps_heavy").size() == 4,
		"CombatAudio khởi tạo sẵn 4 biến thể _footsteps_light & _footsteps_heavy")
	_check(look_mod != null, "LookAtRig đã gắn LookAtModifier vào Skeleton3D")

	# 1) Look-At khi khóa mục tiêu ở bên phải (+X, hơi trước -Z).
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(6.0, 0.1, 2.0)
	lock_on.target = boss
	_player.set_lock_target(boss)
	await _frames(25)

	_check(look_mod.get_look_weight() > 0.7, "Khóa Boss: look_weight tăng > 0.7 (%.2f)" % look_mod.get_look_weight())
	_check(absf(look_mod.get_head_yaw_deg()) > 5.0 and absf(look_mod.get_head_yaw_deg()) <= 28.5,
		"Head liếc theo Boss trong giới hạn ±28° (%.1f°)" % look_mod.get_head_yaw_deg())

	# Khi lăn thì look_weight giảm về 0.
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(10)
	_check(look_mod.get_look_weight() < 0.35, "Khi đang lăn look_weight hạ xuống (%.2f)" % look_mod.get_look_weight())
	await _frames(35)

	# Khi bỏ khóa thì look_weight về 0.
	lock_on.target = null
	_player.set_lock_target(null)
	await _frames(25)
	_check(look_mod.get_look_weight() < 0.05, "Bỏ khóa: look_weight về 0 (%.2f)" % look_mod.get_look_weight())

	# 2) Banking khi chạy vòng cung + Wrist lag khi dừng đột ngột + Call Method foot_planted.
	var steps: Array = []
	_anim.foot_planted.connect(func(side: StringName, intensity: float) -> void:
		steps.append({"side": side, "intensity": intensity}))
	var scrapes: Array = []
	_anim.weapon_scraped.connect(func(pos: Vector3) -> void:
		scrapes.append(pos))

	var rig := _player.get_node("CameraRig") as CameraRig
	_player.global_position = Vector3(0.0, 0.1, 10.0)
	_player.velocity = Vector3.ZERO
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	var max_bank := 0.0
	for _i in 45:
		rig.look(Vector2(0.05, 0.0))
		await _frames(1)
		max_bank = maxf(max_bank, absf(look_mod.get_bank_deg()))
	_check(max_bank > 0.5 and max_bank <= 8.5, "Chạy vòng cung có banking <= 8° (%.2f°)" % max_bank)
	_check(steps.size() >= 2, "Call Method track phát foot_planted khi chạy (%d bước)" % steps.size())

	Input.action_release(&"move_forward")
	Input.action_release(&"sprint")
	var max_wrist := 0.0
	for _i in 10:
		await _frames(1)
		max_wrist = maxf(max_wrist, absf(look_mod.get_wrist_lag_deg()))
	_check(max_wrist > 0.5 and max_wrist <= 10.5, "Dừng đột ngột có wrist lag <= 10° (%.2f°)" % max_wrist)
	await _frames(20)

	# 3) Đại kiếm: Look-At hạ weight khi đang vung đòn + Call Method weapon_scraped khi Slide-Brake.
	_check(inventory.quick_transfer(&"bag", inventory.bag.find(sword)), "Trang bị được đại kiếm")
	await _frames(15)
	_player.global_position = Vector3(0.0, 0.1, 8.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	boss.global_position = Vector3(5.0, 0.1, 3.0)
	lock_on.target = boss
	_player.set_lock_target(boss)
	await _frames(20)
	_check(look_mod.get_look_weight() > 0.7, "Đại kiếm khóa mục tiêu: look_weight > 0.7")
	_send_action(&"attack", true)
	await _frames(1)
	_send_action(&"attack", false)
	await _frames(12)
	_check(look_mod.get_look_weight() < 0.35, "Đang vung đại kiếm: look_weight hạ xuống để không lệch chém (%.2f)" % look_mod.get_look_weight())
	await _frames(50)
	lock_on.target = null
	_player.set_lock_target(null)

	# Slide-Brake phát weapon_scraped qua Call Method track.
	scrapes.clear()
	_player.global_position = Vector3(0.0, 0.1, 10.0)
	_player.velocity = Vector3.ZERO
	_player.get_node("Body").rotation.y = 0.0
	Input.action_press(&"move_forward")
	Input.action_press(&"roll")
	await _frames(2)
	Input.action_release(&"roll")
	Input.action_release(&"move_forward")
	await _frames(45)
	_check(scrapes.size() >= 1, "Call Method track trên gs/slide_brake phát weapon_scraped (%d)" % scrapes.size())

	world.queue_free()
	await _frames(2)
	print("look_at_footsteps_test: %s (%d loi)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)
