extends "res://tests/test_base.gd"
## Test nhịp sát thương lặp (`Hurtbox.hit_tick`, `Health.last_damage_is_tick`): cờ chỉ đúng trong lúc
## `damaged` phát, sát thương y hệt `hit`, FX (hit-stop, tia lửa, rung) bỏ qua nhịp mà không ăn cửa sổ gom,
## và ElementalArsenal dùng `hit_tick` cho NOVA / SIPHON / BLACK_HOLE nhưng không cho cú nổ.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/hit_tick_test.gd

const TICK_DAMAGE := 8.0
const SPELL_WATCH_FRAMES := 420  # đủ để Hố Đen (tối đa ~5.5 s) kết thúc và nổ


func _initialize() -> void:
	_test_flag_semantics()
	await _test_fx_ignores_ticks()
	await _test_arsenal_wiring()
	print("hit_tick_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _make_target() -> Dictionary:
	var holder := Node3D.new()
	var health := Health.new()
	health.max_health = 100.0
	holder.add_child(health)
	var hurt := Hurtbox.new()
	hurt.health = health
	holder.add_child(hurt)
	root.add_child(holder)
	health.current = health.max_health
	return {"holder": holder, "health": health, "hurt": hurt}


func _test_flag_semantics() -> void:
	var t := _make_target()
	var health: Health = t["health"]
	var hurt: Hurtbox = t["hurt"]
	var seen: Array[bool] = []
	health.damaged.connect(func(_a: float, _s: Node) -> void: seen.append(health.last_damage_is_tick))
	hurt.hit(TICK_DAMAGE)
	hurt.hit_tick(TICK_DAMAGE)
	hurt.hit(TICK_DAMAGE)
	_check(seen == [false, true, false], "co chi dung trong luc damaged cua hit_tick (got %s)" % str(seen))
	_check(not health.last_damage_is_tick, "co ve false sau hit_tick")
	_check(is_equal_approx(health.max_health - health.current, TICK_DAMAGE * 3.0), "hit_tick tru mau y het hit")
	(t["holder"] as Node).queue_free()


func _test_fx_ignores_ticks() -> void:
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
	var hurt := boss.get_node("Hurtbox") as Hurtbox
	boss.health.reset()
	await _wait_physics(30)
	cinematic.deal_gate.reset()
	motion.hit_gate.reset()

	hurt.hit_tick(TICK_DAMAGE, Vector3.ZERO, player)
	await _wait_physics(2)
	_check(cinematic.deal_gate.accepted + cinematic.deal_gate.dropped == 0, "CinematicCamera bo qua nhip (khong cham cong)")
	_check(motion.hit_gate.accepted + motion.hit_gate.dropped == 0, "MotionFx bo qua nhip (khong cham cong)")
	_check(is_equal_approx(boss.health.max_health - boss.health.current, TICK_DAMAGE * boss.health.damage_multiplier), "nhip van tru mau")

	# Mot cu danh that ngay sau nhip van duoc qua (nhip khong an cua so gom).
	hurt.hit(TICK_DAMAGE, Vector3.ZERO, player)
	await _wait_physics(2)
	_check(cinematic.deal_gate.accepted == 1, "cu danh that sau nhip van khung (CinematicCamera)")
	_check(motion.hit_gate.accepted == 1, "cu danh that sau nhip van ra tia lua/rung (MotionFx)")
	world.queue_free()
	await process_frame


func _test_arsenal_wiring() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await _wait_physics(4)
	var director := world.get_node("ArenaDirector") as ArenaDirector
	director.set_boss_ai_enabled(false)
	director.unlock_all_spells()
	director.reset_encounter()
	await _wait_physics(2)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	var book := player.get_node("SpellBook") as SpellBook
	var lock_on := player.get_node("LockOn") as LockOn
	var counts := {"tick": 0, "direct": 0}  # lambda GDScript chép biến int theo giá trị nên dùng Dictionary
	boss.health.damaged.connect(func(_a: float, _s: Node) -> void:
		var key := "tick" if boss.health.last_damage_is_tick else "direct"
		counts[key] += 1)
	player.global_position = Vector3(0.0, 0.1, 0.0)
	boss.global_position = Vector3(0.0, 0.1, -4.5)

	for id: StringName in [&"fire_nova", &"spirit_siphon", &"void_singularity"]:
		boss.health.reset()
		arsenal.clear_active()
		await _wait_physics(20)
		lock_on._set_target(boss)
		counts["tick"] = 0
		counts["direct"] = 0
		arsenal.execute(book.skill_for(id), 2, 0.0, 0.0)
		await _wait_physics(SPELL_WATCH_FRAMES)
		var ticks: int = counts["tick"]
		var direct: int = counts["direct"]
		_check(ticks >= 2, "%s: nhip lap lai danh dau tick (ticks=%d)" % [id, ticks])
		if id == &"spirit_siphon":
			_check(direct == 0, "spirit_siphon chi co nhip (direct=%d)" % direct)
		else:
			_check(direct >= 1, "%s: cu no/cham dau van la don thuong (direct=%d)" % [id, direct])
	world.queue_free()
	await process_frame


func _wait_physics(frames: int) -> void:
	for _i in frames:
		Engine.time_scale = 1.0
		await physics_frame
	Engine.time_scale = 1.0
