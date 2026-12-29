extends SceneTree
## Test animation: clip hit_react, OneShot chỉ lọc xương thân trên, không phát khi đang lăn,
## squash/stretch bật lại có overshoot và trả về scale cũ.
## Chạy: godot --headless --fixed-fps 60 -s tests/animation_polish_test.gd

var _world: Node
var _anim
var _frame: int = 0
var _failures: int = 0
var _base_scale: Vector3
var _min_squash: float = 0.0
var _min_height: float = 1.0
var _squash_start: int = 0


func _initialize() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)
	_anim = _world.get_node("Player/Animator")


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame >= 142:
		print("failures=", _failures)
		quit(1 if _failures > 0 else 0)
		return false
	if not is_instance_valid(_anim):
		return false
	var model: Node3D = _anim.model
	if _frame == 1:
		var inv := _world.get_node("Player/Inventory") as Inventory
		var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
		if baton_idx >= 0:
			inv.quick_transfer(&"bag", baton_idx)
	if _frame == 3:
		_check(_anim._has_hit, "co clip hit_react trong model")
		var shot: AnimationNodeOneShot = _anim._tree.tree_root.get_node(&"HitShot")
		_check(shot != null and shot.filter_enabled, "HitShot bat bo loc xuong")
		var clip: Animation = _anim._anim_player.get_animation(&"hit_react")
		var upper_ok := true
		var lower_ok := true
		for i in clip.get_track_count():
			var path := clip.track_get_path(i)
			var bone := String(path).get_slice(":", 1)
			var base := bone.get_slice("_", 0)
			if base in _anim.SPELL_BONES and not shot.is_path_filtered(path):
				upper_ok = false
			if base in ["UpperLeg", "LowerLeg", "Foot", "Toe"] and shot.is_path_filtered(path):
				lower_ok = false
		_check(upper_ok, "moi xuong than tren cua hit_react deu duoc loc vao")
		_check(lower_ok, "xuong chan KHONG bi hit_react de len")
		# Bị đánh khi đang lăn thì không giật.
		_anim._roll_left = 0.3
		_anim.on_damaged(10.0, null)
	if _frame == 4:
		_check(not _anim._tree.get("parameters/HitShot/active"), "dang lan thi hit_react khong phat")
		_anim._roll_left = 0.0
		_anim.on_damaged(10.0, null)
	if _frame == 6:
		_check(_anim._tree.get("parameters/HitShot/active"), "bi danh thi hit_react phat")
		_base_scale = model.scale
		_anim.on_landed(14.0)
		_squash_start = _frame
	if _frame > 6 and _frame < 120:
		_min_squash = minf(_min_squash, _anim._squash)
		_min_height = minf(_min_height, model.scale.y / _base_scale.y)
	if _frame == 8:
		_check(model.scale.y < _base_scale.y, "dap dat thi model bi ep thap (y=%.3f)" % model.scale.y)
		_check(model.scale.x > _base_scale.x, "dap dat thi model be ra")
	if _frame == 140:
		_check(_min_squash < 0.0, "co overshoot (gian ra truoc khi ve, min=%.3f)" % _min_squash)
		_check(model.scale.is_equal_approx(_base_scale), "scale tro ve gia tri cu %s" % str(model.scale))
		# Đổi dáng người giữa lúc squash: scale mới là gốc, không bị nhân sai.
		_anim.on_landed(14.0)
		model.scale = Vector3(1.1, 1.2, 1.1)
		_anim._squash = 0.0
		_anim._squash_velocity = 0.0
		_squash_start = 0
		_anim._down = true
		_anim.on_landed(14.0)
		_check(_anim._squash == 0.0, "dang nga/ragdoll thi khong squash")
		_world.queue_free()
	return false


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		_failures += 1
		print("FAIL: ", msg)
