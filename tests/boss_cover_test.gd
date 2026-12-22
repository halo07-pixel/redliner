extends SceneTree
## Đợt 3 mục 2: Thiết Khôi phạt người chơi nấp cột (đi tới, đập vỡ, phát sóng xung kích).
## godot --headless --path . --fixed-fps 60 -s tests/boss_cover_test.gd

var _failed: int = 0
var _boss: Boss
var _player: Node3D


func _init() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failed += 1
		printerr("FAIL: ", label)


func _profile(id: String) -> BossProfile:
	return load("res://data/boss/profiles/%s.tres" % id) as BossProfile


func _prop(at: Vector3, kind := DestructibleProp.VisualKind.RUNE_PILLAR) -> DestructibleProp:
	var prop := DestructibleProp.new()
	prop.position = at
	prop.prop_size = Vector3(2.2, 7.4, 2.2)
	prop.visual_kind = kind
	prop.max_health = 85.0
	root.add_child(prop)
	return prop


## Đặt Boss ở gốc, cột cách 9 m trước mặt, người chơi nấp sau cột thêm `behind` mét.
func _stage(id: String, behind: float, kind := DestructibleProp.VisualKind.RUNE_PILLAR) -> DestructibleProp:
	for hz in get_nodes_in_group(&"boss_hazard"):
		hz.free()
	for node in get_nodes_in_group(&"destructible_prop"):
		node.free()
	_boss.apply_profile(_profile(id))
	_boss.hitbox.deactivate()
	_boss._state = Boss.State.CHASE
	_boss.global_position = Vector3.ZERO
	_boss.velocity = Vector3.ZERO
	_boss.body.rotation.y = 0.0
	var prop := _prop(Vector3(0.0, 0.0, -9.0), kind)
	_player.global_position = Vector3(0.0, 0.0, -9.0 - behind)
	return prop


## `hold`: ghim Boss tại chỗ, để việc đuổi bình thường không tự đi vòng qua cột.
func _step(seconds: float, hold: bool = false) -> void:
	for i in int(seconds * 60.0):
		if hold:
			_boss.global_position = Vector3.ZERO
		# Khoá đòn thường và cắt ngang để chỉ còn việc phá cột quyết định hành vi.
		_boss._think_left = 100.0
		_boss.tactics.punish_cd = 100.0
		_boss.tactics.kite_time = 0.0
		await physics_frame


func _run() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 17
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	_player = load("res://scenes/player/player.tscn").instantiate() as Node3D
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(_player)
	_player.global_position = Vector3(0.0, 0.0, -30.0)
	_boss = load("res://scenes/enemy/boss.tscn").instantiate() as Boss
	root.add_child(_boss)
	await process_frame
	var health := _player.get_node("Health") as Health

	# Nấp đủ lâu: đi tới, đập vỡ cột, sóng xung kích trúng người chơi.
	var prop := _stage("iron_warden", 2.5)
	await _step(1.5, true)
	_check(prop.is_intact() and _boss.tactics.hunting == null, "chua du 2 s thi chua di pha")
	await _step(1.0, true)
	_check(_boss.tactics.hunting == prop or _boss.tactics.smashing == prop, "du 2 s thi nham cot")
	var hp_before := health.current
	await _step(4.5)
	_check(not prop.is_intact(), "cot bi dap vo")
	_check(_boss.tactics.smash_count == 1, "dem mot lan pha (%d)" % _boss.tactics.smash_count)
	_check(health.current < hp_before, "song xung kich trung nguoi choi (%s -> %s)" % [hp_before, health.current])
	_check(_boss.tactics.smash_cd > 10.0, "pha xong thi phai hoi")

	# Đang hồi thì cột khác được yên.
	var second := _prop(Vector3(0.0, 0.0, -9.0))
	_boss._state = Boss.State.CHASE
	_boss.hitbox.deactivate()
	_boss.global_position = Vector3.ZERO
	_player.global_position = Vector3(0.0, 0.0, -11.5)
	await _step(4.0, true)
	_check(second.is_intact() and _boss.tactics.hide_time == 0.0 and _boss.tactics.hunting == null, "dang hoi thi khong pha tiep")
	var cd := _boss.tactics.smash_cd
	await _step(1.0, true)
	_check(_boss.tactics.smash_cd < cd - 0.8, "thoi gian hoi phai dem nguoc")
	_boss.tactics.smash_cd = 0.0
	_boss.tactics.smash_count = BossTactics.SMASH_MAX_PER_FIGHT
	await _step(4.0, true)
	_check(_boss.tactics.hide_time == 0.0 and _boss.tactics.hunting == null, "het 3 lan thi khong pha nua")
	_boss.tactics.smash_count = BossTactics.SMASH_MAX_PER_FIGHT - 1
	await _step(2.5, true)
	await _step(4.0)
	_check(not second.is_intact(), "con luot va het hoi thi pha lai")

	# Rời chỗ nấp giữa chừng thì Boss bỏ cột.
	prop = _stage("iron_warden", 2.5)
	await _step(2.3, true)
	_check(_boss.tactics.hunting == prop, "dang di toi cot")
	# Hở đường nhìn chốc lát không xoá đồng hồ nấp.
	_boss.tactics.hunting = null
	_boss.tactics.hide_time = BossTactics.HIDE_DELAY
	_player.global_position = Vector3(12.0, 0.0, -9.0)
	_boss.tactics.watch_cover(_boss, 0.25, _player)
	_check(is_equal_approx(_boss.tactics.hide_time, BossTactics.HIDE_DELAY - 0.25), "dong ho nap lui dan")
	_player.global_position = Vector3(0.0, 0.0, -11.5)
	_boss.tactics.hide_time = BossTactics.HIDE_DELAY
	await _step(0.1, true)
	_player.global_position = Vector3(12.0, 0.0, -9.0)
	await _step(1.0)
	_check(_boss.tactics.hunting == null and prop.is_intact(), "roi cot thi Boss bo")

	# Không tính là nấp: đứng xa cột, đứng trước cột, tường thấp; Boss khác không có cơ chế này.
	for case: Array in [["iron_warden", 8.0, DestructibleProp.VisualKind.RUNE_PILLAR, "nap qua xa cot"],
			["iron_warden", -2.5, DestructibleProp.VisualKind.RUNE_PILLAR, "dung truoc cot"],
			["iron_warden", 2.5, DestructibleProp.VisualKind.RUIN_WALL, "tuong khong phai dai tru"],
			["frost_warden", 2.5, DestructibleProp.VisualKind.RUNE_PILLAR, "Bang Ve khong pha cot"]]:
		prop = _stage(case[0], case[1], case[2])
		await _step(0.1)
		await _step(3.0, true)
		_check(_boss.tactics.hide_time == 0.0 and _boss.tactics.hunting == null and prop.is_intact(), case[3])

	# Trận mới (đổi hồ sơ) thì đếm lại.
	_boss.tactics.smash_count = 3
	_boss.apply_profile(_profile("iron_warden"))
	_check(_boss.tactics.smash_count == 0 and _boss.tactics.smash_cd == 0.0, "doi ho so thi dem lai")

	print("boss_cover_test: ", "OK" if _failed == 0 else "%d FAIL" % _failed)
	quit(0 if _failed == 0 else 1)
