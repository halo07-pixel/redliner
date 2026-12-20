extends SceneTree
## Probe đo kênh phản hồi lên Boss khi phép trúng (không phải test đạt/hỏng, chỉ in số).
## Đo: số lần Boss mất máu >= ngưỡng, tỉ lệ khung Boss đang khựng (LocalHitStop.left > 0),
## trauma camera lớn nhất và trung bình. Mục đích: xác nhận giả thuyết 3.2/3.3 trong docs/feel_audit.md.
## Chạy: godot --headless --fixed-fps 60 --path . -s tools/perf/feel_feedback_probe.gd
## Ghi chú: "barrage_sim" chỉ mô phỏng 8 lần trúng 8 sát thương cách nhau 0.05 s, không dựng BarrageRig.

const HURT_THRESHOLD := 5.0  # trùng MotionFx.HIT_SPARK_MIN_DAMAGE và CinematicCamera.DEAL_STOP_MIN_DAMAGE
const FPS := 60.0
const ZONE_SECONDS := 6.0
const SINGLE_HIT_SECONDS := 1.0
const BARRAGE_BOLTS := 8
const BARRAGE_BOLT_DAMAGE := 8.0
const BARRAGE_BOLT_GAP_FRAMES := 3

var _director: ArenaDirector
var _boss: Boss
var _player: Node3D
var _rig: CameraRig
var _arsenal: ElementalArsenal
var _book: SpellBook
var _lock_on: LockOn
var _hurt_events := 0
var _hurt_sum := 0.0


func _initialize() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _frames(4)
	_director = world.get_node("ArenaDirector") as ArenaDirector
	_director.set_boss_ai_enabled(false)
	_director.unlock_all_spells()
	_director.reset_encounter()
	await _frames(2)
	_player = _director.player
	_boss = _director.boss
	_rig = _player.get_node("CameraRig") as CameraRig
	_arsenal = _player.get_node("ElementalArsenal") as ElementalArsenal
	_book = _player.get_node("SpellBook") as SpellBook
	_lock_on = _player.get_node("LockOn") as LockOn
	_boss.health.damaged.connect(_on_boss_damaged)

	print("scenario | hurt>=5 events | frozen%% of frames | trauma max | trauma mean | dmg total")
	for level in [1, 2, 3]:
		await _spell(&"void_singularity", level, ZONE_SECONDS, "black_hole L%d" % level)
	for level in [1, 2, 3]:
		await _spell(&"spirit_siphon", level, ZONE_SECONDS, "siphon L%d" % level)
	await _spell(&"fire_nova", 1, SINGLE_HIT_SECONDS, "nova L1 (impact)")
	await _spell(&"thunder_strike", 3, SINGLE_HIT_SECONDS, "strike L3 (impact)")
	await _barrage_sim()
	quit(0)


func _reset_scene() -> void:
	_arsenal.clear_active()
	_player.global_position = Vector3(0.0, 0.1, 0.0)
	_boss.global_position = Vector3(0.0, 0.1, -4.5)
	_boss.health.reset()
	_lock_on._set_target(_boss)
	_hurt_events = 0
	_hurt_sum = 0.0


func _on_boss_damaged(amount: float, _source: Node) -> void:
	if amount >= HURT_THRESHOLD:
		_hurt_events += 1
	_hurt_sum += amount


func _spell(id: StringName, level: int, seconds: float, label: String) -> void:
	_reset_scene()
	await _frames(30)  # chờ trauma/hit-stop dư của kịch bản trước tắt
	_hurt_events = 0
	_hurt_sum = 0.0
	var skill := _book.skill_for(id)
	_arsenal.execute(skill, level, 0.0, 0.0)
	await _measure(seconds, label)


func _barrage_sim() -> void:
	_reset_scene()
	await _frames(30)
	_hurt_events = 0
	_hurt_sum = 0.0
	var stats := {"frozen": 0, "frames": 0, "trauma_max": 0.0, "trauma_sum": 0.0}
	var total_frames := int(SINGLE_HIT_SECONDS * FPS)
	for f in total_frames:
		if f % BARRAGE_BOLT_GAP_FRAMES == 0 and f / BARRAGE_BOLT_GAP_FRAMES < BARRAGE_BOLTS:
			_boss.health.take_damage(BARRAGE_BOLT_DAMAGE, _player)
		await _frames(1)
		_sample(stats)
	_report("barrage_sim (8 tia)", stats)


func _measure(seconds: float, label: String) -> void:
	var stats := {"frozen": 0, "frames": 0, "trauma_max": 0.0, "trauma_sum": 0.0}
	for _f in int(seconds * FPS):
		await _frames(1)
		_sample(stats)
	_report(label, stats)


func _sample(stats: Dictionary) -> void:
	stats["frames"] += 1
	if _boss._hit_stop.left > 0.0:
		stats["frozen"] += 1
	var t := _rig.get_trauma()
	stats["trauma_max"] = maxf(stats["trauma_max"], t)
	stats["trauma_sum"] += t


func _report(label: String, stats: Dictionary) -> void:
	var frames: int = stats["frames"]
	print("%-22s | %3d | %5.1f%% | %.2f | %.2f | %.0f" % [
		label, _hurt_events, 100.0 * float(stats["frozen"]) / maxf(float(frames), 1.0),
		stats["trauma_max"], float(stats["trauma_sum"]) / maxf(float(frames), 1.0), _hurt_sum])


func _frames(count: int) -> void:
	for _i in count:
		Engine.time_scale = 1.0
		await physics_frame
	Engine.time_scale = 1.0
