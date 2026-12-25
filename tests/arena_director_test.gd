extends "res://tests/test_base.gd"
## Test ArenaDirector, SandboxPanel, MatchOverlay, Boss AI freeze va reset_encounter.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/arena_director_test.gd

var _world: Node
var _director: ArenaDirector
var _sandbox: SandboxPanel
var _overlay: MatchOverlay
var _dmg_nums: DamageNumbers
var _frame: int = 0


func _initialize() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame == 3:
		_setup_refs()
		_test_initial_state()
		_test_combat_and_victory()
	elif _frame == 110:
		_test_victory_overlay()
		_test_reset_and_sandbox()
	elif _frame == 190:
		_test_defeat_overlay_and_sandbox()
	elif _frame == 194:
		_verify_after_reset()
		_world.queue_free()
	elif _frame == 196:
		print("arena_director_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
		quit(1 if _failures > 0 else 0)
	return false


func _setup_refs() -> void:
	_director = _world.get_node_or_null("ArenaDirector") as ArenaDirector
	_sandbox = _world.get_node_or_null("GameUi/SandboxPanel") as SandboxPanel
	_overlay = _world.get_node_or_null("GameUi/MatchOverlay") as MatchOverlay
	_dmg_nums = _world.get_node_or_null("BossHud/DamageNumbers") as DamageNumbers
	_check(_director != null, "co ArenaDirector trong world.tscn")
	_check(_sandbox != null, "co SandboxPanel trong world.tscn")
	_check(_overlay != null, "co MatchOverlay trong world.tscn")
	_check(_dmg_nums != null, "co DamageNumbers trong world.tscn")


func _test_initial_state() -> void:
	if _director == null:
		return
	_check(_director.mode == ArenaDirector.Mode.BOSS_RUSH, "khoi dau o BOSS_RUSH")
	_check(_director.boss != null and _director.player != null, "gan du player va boss")
	# Boss spawn cach player 12 m (< detect_radius 14 m) nen co the da tu engage o frame 1;
	# dong bang AI va reset de kiem tra trang thai READY sach.
	_director.set_boss_ai_enabled(false)
	_director.reset_encounter()
	_check(_director.state == ArenaDirector.MatchState.READY, "trang thai sau reset READY")


func _test_combat_and_victory() -> void:
	if _director == null or _director.boss == null:
		return
	_director.boss.engaged.emit()
	_check(_director.state == ArenaDirector.MatchState.FIGHTING, "vao FIGHTING khi boss engaged")
	_director.boss.health.take_damage(40.0, _director.player)
	_check(_director.damage_dealt >= 40.0, "cong don sat thuong gay ra")
	_check(_dmg_nums.get_child_count() > 0, "DamageNumbers tao nhan sat thuong")
	_director.boss.health.take_damage(9999.0, _director.player)
	_check(_director.state == ArenaDirector.MatchState.VICTORY, "ha guc boss -> VICTORY")


func _test_victory_overlay() -> void:
	_check(_overlay.is_open(), "MatchOverlay hien khi VICTORY")
	_sandbox.set_open(true)
	_check(not _sandbox.is_open(), "MatchOverlay dang mo thi chan mo SandboxPanel")


func _test_reset_and_sandbox() -> void:
	if _director == null:
		return
	_director.set_boss_ai_enabled(false)
	_director.reset_encounter()
	_check(_director.state == ArenaDirector.MatchState.READY, "reset dua ve READY")
	_check(_director.damage_dealt == 0.0, "reset xoa sat thuong")
	_check(not _overlay.is_open(), "reset an MatchOverlay")
	_check(is_instance_valid(_director.boss) and not _director.boss.health.is_dead, "spawn boss moi song day")
	_check(not _director.boss.ai_enabled, "giu trang thai AI Boss tat sau reset")

	# Test chet o BOSS_RUSH: huy Respawner, hien GUC NGA
	var player_health := _director.player.get_node("Health") as Health
	var respawner := _director.player.get_node("Respawner") as Respawner
	player_health.take_damage(9999.0, _director.boss)
	_check(_director.state == ArenaDirector.MatchState.DEFEAT, "chet o BOSS_RUSH -> DEFEAT")
	_check(not respawner._waiting, "BOSS_RUSH huy cho hoi sinh cua Respawner")


func _test_defeat_overlay_and_sandbox() -> void:
	var player_health := _director.player.get_node("Health") as Health
	var respawner := _director.player.get_node("Respawner") as Respawner
	_check(_overlay.is_open(), "MatchOverlay hien GUC NGA khi DEFEAT")

	# Reset, doi che do qua nut trong SandboxPanel, test chet o SANDBOX
	_director.reset_encounter()
	_sandbox.set_open(true)
	_check(_sandbox.is_open(), "mo duoc SandboxPanel")
	_sandbox._on_toggle_mode()
	_check(_director.mode == ArenaDirector.Mode.SANDBOX, "nut doi che do chuyen sang SANDBOX")
	_sandbox.set_open(false)
	_check(not _sandbox.is_open(), "dong duoc SandboxPanel")
	player_health.take_damage(9999.0, _director.boss)
	_check(_director.state == ArenaDirector.MatchState.READY, "chet o SANDBOX khong khoa man hinh GUC NGA")
	_check(respawner._waiting, "SANDBOX van giu tu hoi sinh cua Respawner")
	_director.reset_encounter()


func _verify_after_reset() -> void:
	if _director == null or _director.boss == null:
		return
	_director.boss.force_phase_2()
	_check(_director.boss._phase == 2, "ep Phase 2 hoat dong")
	var player_health := _director.player.get_node("Health") as Health
	player_health.take_damage(50.0, _director.boss)
	_director.heal_player_and_reset_cooldowns()
	_check(is_equal_approx(player_health.current, player_health.max_health), "hoi day mau player")
