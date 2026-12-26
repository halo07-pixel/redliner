extends "res://tests/test_base.gd"
## Né vật cản khi cả ba tia bị chặn: không được bẻ vào tường (lỗi Boss đứng chết ở rìa sân).
## godot --headless --path . --fixed-fps 60 -s tests/boss_steer_test.gd

const ORIGIN := Vector3(0.0, 200.0, 0.0)  ## trên cao, không chạm gì khác
const AHEAD := Vector3(0.0, 0.0, -1.0)


func _initialize() -> void:
	_run.call_deferred()


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = ORIGIN + Vector3.UP * 0.68 + at
	root.add_child(body)
	return body


func _steer(walls: Array) -> Vector3:
	for i in 3:
		await physics_frame
	var out := BossAI.steer_around_obstacles(ORIGIN, AHEAD, root.world_3d.direct_space_state, [])
	for wall: StaticBody3D in walls:
		wall.free()
	return out


func _front() -> StaticBody3D:
	return _wall(Vector3(0.0, 0.0, -2.0), Vector3(6.0, 1.0, 0.4))


func _side(x: float) -> StaticBody3D:
	return _wall(Vector3(x, 0.0, 0.0), Vector3(0.4, 1.0, 6.0))


func _run() -> void:
	var out: Vector3 = await _steer([])
	_check(out.is_equal_approx(AHEAD), "trong thi di thang (%s)" % out)
	out = await _steer([_front(), _side(-2.0)])
	_check(out.x > 0.9, "tuong ben trai thi re phai (%s)" % out)
	out = await _steer([_front(), _side(2.0)])
	_check(out.x < -0.9, "tuong ben phai thi re trai (%s)" % out)
	out = await _steer([_front(), _side(-2.0), _side(2.0)])
	_check(out.is_equal_approx(AHEAD), "bit het thi di thang (%s)" % out)
	print("boss_steer_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)
