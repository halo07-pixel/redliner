extends "res://tests/test_base.gd"
## Test luồng điều khiển phép mới: 1-5 chọn/bỏ chọn ô, chuột trái giữ gồng 3 cấp & nhả bắn,
## công tắc tắt/bật RUNE, ready_hold cho Vạn Pháp Trận / Lôi Đình, bị đánh chịu hồi chiêu đầy đủ,
## và Phong Thăng rời thanh phép (ô 1-5 chỉ còn 2 Pháp Trận + 3 Nguyên tố).
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/spell_hold_test.gd


func _initialize() -> void:
	await process_frame
	await _test_select_slot_and_combat_lock()
	await _test_hold_charge_and_ready_hold()
	await _test_hit_full_cooldown_and_rune_toggle()
	await _test_player_scene_layout_and_double_space()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("spell_hold_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_select_slot_and_combat_lock() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(4)

	var caster := player.get_node("Spell") as SpellCaster
	var combat := player.get_node("Combat") as PlayerCombat
	var hud := player.get_node("UI/SkillBarHud") as SkillBarHud
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	_check(caster.selected_slot == -1, "mac dinh chua chon o phep nao")
	_check(combat.try_attack(), "khong chon phep -> chuot trai danh gay duoc")
	combat._cooldown_left = 0.0

	_check(caster.select_slot(0) and caster.selected_slot == 0, "bam 1 -> chon o 1")
	_check(hud.slot_state(0)["selected"] == true, "HUD to sang o 1 dang chon")
	_check(not combat.try_attack(), "dang chon phep -> khong danh gay")

	_check(not caster.select_slot(0) and caster.selected_slot == -1, "bam lai 1 -> bo chon")
	_check(hud.slot_state(0)["selected"] == false, "HUD tat to sang khi bo chon")
	_check(combat.try_attack(), "bo chon -> chuot trai danh gay lai duoc")

	player.queue_free()
	await _frames(3)


func _test_hold_charge_and_ready_hold() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(4)

	var caster := player.get_node("Spell") as SpellCaster
	var barrage := player.get_node("Body/BarrageRig") as BarrageRig
	var shots: Array = []
	caster.released.connect(func(lvl: int, _yaw: float) -> void: shots.append(lvl))
	caster.set_physics_process(false)

	_check(not caster.rune_enabled, "RUNE mac dinh tat")
	# Ô 0: Pháp Trận Xung Kích (BEAM) -> giữ nạp 3 cấp, nhả bắn ngay.
	_check(caster.try_cast_slot(0), "bat dau o 1 khong can RUNE")
	_check(caster.phase == SpellCaster.Phase.CAST, "vao CAST (khong vao CHALLENGE)")
	caster.tick(0.7)
	_check(caster.phase == SpellCaster.Phase.CHARGE, "het cast_time sang CHARGE")
	caster.tick(1.2)
	_check(caster.level == 2, "giu 1.2s -> cap 2")
	caster.tick(1.2)
	_check(caster.level == 3, "giu 2.4s -> cap 3")
	caster.set_held(false)
	caster.tick(0.01)
	_check(caster.phase == SpellCaster.Phase.RELEASE, "nha chuot -> RELEASE")
	caster.tick(0.2)
	_check(shots == [3], "ban tia cap 3")
	caster.tick(2.0)
	caster.tick(0.5)

	# Ô 1: Vạn Pháp Trận (BARRAGE, ready_hold = true) -> giữ gồng 3 cấp, nhả vào READY, bấm lại mới xả.
	_check(caster.try_cast_slot(1) and barrage.is_busy(), "Van Phap Tran dung vong ngay khi CAST")
	_check(barrage.circle_total() == BarragePlan.COUNTS[0], "cap 1 co 8 vong")
	caster.tick(0.7)
	caster.tick(1.2)
	_check(caster.level == 2 and barrage.circle_total() == BarragePlan.COUNTS[1], "len cap 2 dung 16 vong")
	caster.tick(1.2)
	_check(caster.level == 3 and barrage.circle_total() == BarragePlan.COUNTS[2], "len cap 3 dung 28 vong")
	caster.set_held(false)
	caster.tick(0.01)
	_check(caster.phase == SpellCaster.Phase.READY, "nha chuot -> READY cho ngam")
	_check(caster.try_cast_slot(1) and caster.phase == SpellCaster.Phase.RELEASE, "bam lai chuot trai -> xa")

	# Ô 3: Lôi Đình Giáng Thế (STRIKE, ready_hold = true) -> nhả vào READY rồi bấm lại để giáng.
	caster.tick(1.0)
	caster.tick(0.5)
	_check(caster.try_cast_slot(3), "bat dau Loi Dinh")
	caster.tick(0.7)
	caster.tick(1.2)
	caster.set_held(false)
	caster.tick(0.01)
	_check(caster.phase == SpellCaster.Phase.READY, "Loi Dinh nha chuot -> READY")
	_check(caster.try_cast_slot(3) and caster.phase == SpellCaster.Phase.RELEASE, "bam lai -> giang set")

	player.queue_free()
	await _frames(3)


func _test_hit_full_cooldown_and_rune_toggle() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(4)

	var caster := player.get_node("Spell") as SpellCaster
	var menu := player.get_node("UI/PauseMenu") as PauseMenu
	var health := player.get_node("Health") as Health
	caster.set_physics_process(false)

	# Bị đánh khi đang niệm Lôi Đình (cooldown 10s) -> hủy và chịu hồi chiêu đầy đủ 10s.
	_check(caster.try_cast_slot(3), "niem Loi Dinh")
	caster.tick(0.7)
	health.take_damage(5.0)
	_check(caster.phase == SpellCaster.Phase.IDLE, "bi danh -> huy phep")
	_check(is_equal_approx(caster.cooldown_left(&"thunder_strike"), 10.0), "bi danh chiu hoi chieu day du 10s (got %s)" % caster.cooldown_left(&"thunder_strike"))

	# Bật công tắc RUNE trong PauseMenu -> SpellCaster bật CHALLENGE.
	menu.rune_enabled_changed.emit(true)
	_check(caster.rune_enabled, "PauseMenu bat duoc RUNE")
	_check(caster.try_cast_slot(0) and caster.phase == SpellCaster.Phase.CHALLENGE, "khi bat RUNE thi vao CHALLENGE")
	caster.cancel()

	player.queue_free()
	await _frames(3)


func _test_player_scene_layout_and_double_space() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	root.add_child(floor_body)

	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(15)

	var bar := player.get_node("SkillBar") as SkillBar
	var flight := player.get_node("Flight") as FlightController
	var rig := player.get_node("CameraRig") as CameraRig
	var crosshair := player.get_node("UI/FlightCrosshair") as FlightCrosshair

	var expected: Array[StringName] = [
		&"arcane_barrage", &"arcane_barrage_grand", &"fire_nova", &"thunder_strike", &"crescent_slash"
	]
	for i in SkillBar.SLOT_COUNT:
		_check(bar.id_at(i) == expected[i], "o %d la %s (got %s)" % [i + 1, expected[i], bar.id_at(i)])

	# Giữ chuột phải: CameraRig bật aiming và FlightCrosshair hiện dù đang ở mặt đất.
	Input.action_press("aim")
	await _frames(4)
	_check(rig.is_aiming() and crosshair.visible, "giu chuot phai duoi dat -> zoom va hien tam ngam")
	Input.action_release("aim")
	await _frames(4)
	_check(not rig.is_aiming() and not crosshair.visible, "nha chuot phai -> tat tam ngam")

	# Bấm đôi Space -> bay Phong Thăng (tốn 10 mana, không đếm giờ).
	var mana := player.get_node("Mana") as Mana
	var mana_before := mana.current
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	await _frames(2)
	Input.action_press("jump")
	await _frames(2)
	Input.action_release("jump")
	_check(flight.is_flying() and player.is_flying(), "bam doi Space -> cat canh Phong Thang")
	_check(mana_before - mana.current >= FlightController.TAKEOFF_MANA_COST, "ton phi cat canh 10 mana")
	await _frames(12)
	_check(player.global_position.y > 1.5, "lo xo cat canh day len cao: %s" % player.global_position.y)

	# Bấm đôi Ctrl giữa trời -> hủy bay rơi tự do.
	Input.action_press("crouch")
	await _frames(2)
	Input.action_release("crouch")
	await _frames(2)
	Input.action_press("crouch")
	await _frames(2)
	Input.action_release("crouch")
	_check(not flight.is_flying() and not player.is_flying(), "bam doi Ctrl giua troi -> tat bay")

	Input.action_release("aim")
	Input.action_release("jump")
	Input.action_release("crouch")
	player.queue_free()
	floor_body.queue_free()
	await _frames(3)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame
