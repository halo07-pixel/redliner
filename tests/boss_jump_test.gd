extends SceneTree
## Test chiêu nhảy giậm của boss: đáp đất đúng 1 lần, chiêu kết thúc, boss quay lại trạng thái đuổi.
## Chạy: godot --headless --fixed-fps 60 -s tests/boss_jump_test.gd

var _world: Node
var _boss
var _player
var _frame: int = 0
var _impacts: int = 0
var _failures: int = 0
var _was_attacking: bool = false
var _quit_at: int = -1


func _initialize() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)
	_boss = _world.get_node("Boss")
	_player = _world.get_node("Player")
	_boss.ground_impact.connect(func(_at: Vector3, _s: float) -> void: _impacts += 1)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame == 20:
		_boss._phase = 2
		_player.global_position = Vector3(0, 0.1, -3)
		var atk: BossAttack = null
		for a: BossAttack in _boss.attacks:
			if a.id == &"jump_slam":
				atk = a
		var flat: Vector3 = _player.global_position - _boss.global_position
		flat.y = 0.0
		_boss._start_attack(atk, _player, flat)
		_was_attacking = true
	if _quit_at > 0:
		if _frame >= _quit_at:
			print("failures=", _failures)
			quit(1 if _failures > 0 else 0)
		return false
	if _was_attacking and _frame > 20 and _boss._state != _boss.State.ATTACK:
		_check(_impacts == 2, "ground_impact dung 2 lan (dap dat + giam), thuc te %d" % _impacts)
		_check(_frame < 300, "chieu nhay ket thuc trong 5 giay (khung %d)" % _frame)
		_check(_boss._state == _boss.State.CHASE, "boss quay lai CHASE")
		_world.queue_free()
		_quit_at = _frame + 2
	if _frame == 400:
		_check(false, "chieu nhay khong bao gio ket thuc")
		_world.queue_free()
		_quit_at = _frame + 2
	return false


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
