extends "res://tests/test_base.gd"
## Test FeedbackGate (gom hit-stop/rung/tia lửa trong cửa sổ ngắn) và việc nối vào CinematicCamera, MotionFx.
## Chạy: godot --headless --fixed-fps 60 --path . -s tests/feedback_gate_test.gd

const BOLT_COUNT := 8
const BOLT_GAP_FRAMES := 3
const BOLT_DAMAGE := 8.0
const SLOW_GAP_SECONDS := 0.5


func _initialize() -> void:
	_test_gate_logic()
	await _test_world_wiring()
	print("feedback_gate_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_gate_logic() -> void:
	var g := FeedbackGate.new(0.12)
	_check(g.allow(1.0, 8.0), "cu dau mo cua so")
	_check(not g.allow(1.05, 8.0), "cu cung suc trong cua so bi bo")
	_check(not g.allow(1.11, 7.0), "cu yeu hon trong cua so bi bo")
	_check(g.allow(1.06, 20.0), "cu manh hon trong cua so duoc qua")
	_check(not g.allow(1.07, 15.0), "cu yeu hon cu manh nhat da qua bi bo")
	_check(g.allow(1.125, 8.0), "sau khi het cua so (tinh tu cu dau) cu moi duoc qua")
	_check(not g.allow(1.14, 8.0), "cua so moi mo lai tu cu vua qua")
	_check(g.accepted == 3 and g.dropped == 4, "dem accepted=3 dropped=4 (got %d/%d)" % [g.accepted, g.dropped])

	var off := FeedbackGate.new(0.0)
	for i in 5:
		off.allow(2.0, 8.0)
	_check(off.accepted == 5 and off.dropped == 0, "window = 0 tat gom: moi cu deu qua")

	g.reset()
	_check(g.accepted == 0 and g.dropped == 0 and g.allow(0.0, 1.0), "reset xoa trang thai")


func _test_world_wiring() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	director.reset_encounter()
	await _wait_physics(2)
	var player := director.player
	var boss := director.boss
	var cinematic := world.get_node("CinematicCamera") as CinematicCamera
	var motion := player.get_node("MotionFx") as MotionFx
	boss.global_position = Vector3(0.0, 0.1, -4.5)
	player.global_position = Vector3(0.0, 0.1, 0.0)

	# Dan 8 tia gan nhau: chi vai cu duoc qua, tong van du 8.
	boss.health.reset()
	await _wait_physics(30)
	cinematic.deal_gate.reset()
	motion.hit_gate.reset()
	for i in BOLT_COUNT:
		boss.health.take_damage(BOLT_DAMAGE, player)
		await _wait_physics(BOLT_GAP_FRAMES)
	for gate: FeedbackGate in [cinematic.deal_gate, motion.hit_gate]:
		_check(gate.accepted + gate.dropped == BOLT_COUNT, "cong tuong ung tung cu trung (got %d)" % (gate.accepted + gate.dropped))
		_check(gate.accepted >= 1 and gate.accepted < BOLT_COUNT, "dan gan nhau bi gom (accepted=%d)" % gate.accepted)
		_check(gate.dropped >= 1, "co cu bi bo")

	# Cac cu cach xa nhau (nhu gay) khong bi gom.
	cinematic.deal_gate.reset()
	motion.hit_gate.reset()
	boss.health.reset()
	for i in 3:
		boss.health.take_damage(BOLT_DAMAGE, player)
		await _wait_physics(int(SLOW_GAP_SECONDS * float(Engine.physics_ticks_per_second)))
	_check(cinematic.deal_gate.accepted == 3 and cinematic.deal_gate.dropped == 0, "cu cach 0.5 s deu qua (CinematicCamera)")
	_check(motion.hit_gate.accepted == 3 and motion.hit_gate.dropped == 0, "cu cach 0.5 s deu qua (MotionFx)")

	# Sat thuong duoi nguong khong tinh vao cong.
	cinematic.deal_gate.reset()
	boss.health.take_damage(DEAL_MIN_BELOW, player)
	await _wait_physics(2)
	_check(cinematic.deal_gate.accepted + cinematic.deal_gate.dropped == 0, "sat thuong < 5 khong qua cong")

	world.queue_free()
	await process_frame


const DEAL_MIN_BELOW := 4.0


func _wait_physics(frames: int) -> void:
	for _i in frames:
		Engine.time_scale = 1.0
		await physics_frame
	Engine.time_scale = 1.0
