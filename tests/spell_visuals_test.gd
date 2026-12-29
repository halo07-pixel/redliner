extends "res://tests/test_base.gd"
## Test Đợt B (hình ảnh phép): SpellRig 5 tầng + mở cấp 1-3 + hiện rõ khi bay,
## BarrageRig bỏ vòng sau lưng + không reset vòng cũ khi lên cấp, ElementalCastRig 3 pha,
## và ElementalArsenal chiếu xuống đất khi bay.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/spell_visuals_test.gd


func _initialize() -> void:
	await process_frame
	await _test_spell_rig_layers_and_air()
	await _test_barrage_no_grand_smooth_levelup()
	await _test_elemental_cast_rig_and_air_grounding()
	for child in root.get_children():
		child.queue_free()
	await process_frame
	print("spell_visuals_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_spell_rig_layers_and_air() -> void:
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	var inv := player.get_node("Inventory") as Inventory
	var baton_idx: int = inv.bag.find(load("res://data/items/baton.tres"))
	if baton_idx >= 0:
		inv.quick_transfer(&"bag", baton_idx)
	await _frames(4)

	var rig := player.get_node("SpellRig") as SpellRig
	var caster := player.get_node("Spell") as SpellCaster
	var flight := player.get_node("Flight") as FlightController
	_check(rig._layers.size() == 14, "SpellRig co 5 chinh + 1 dat + 8 ve tinh = 14 lop (got %d)" % rig._layers.size())

	caster.set_physics_process(false)
	_check(caster.try_cast_slot(0), "niem Phap Tran Xung Kich")
	caster.tick(0.7)  # CAST -> CHARGE (level 1)
	rig._process(0.4)
	var vis_lv1 := _visible_counts(rig)
	_check(vis_lv1["main"] == 3 and vis_lv1["ground"] == 1 and vis_lv1["sat"] == 4,
		"cap 1: 3 chinh, 1 dat, 4 ve tinh: %s" % vis_lv1)

	caster.tick(1.2)  # level 2
	rig._process(0.5)
	var vis_lv2 := _visible_counts(rig)
	_check(vis_lv2["main"] == 4 and vis_lv2["sat"] == 6,
		"cap 2: mo them vong 4 va 6 ve tinh: %s" % vis_lv2)

	caster.tick(1.2)  # level 3
	rig._process(0.5)
	var vis_lv3 := _visible_counts(rig)
	_check(vis_lv3["main"] == 5 and vis_lv3["sat"] == 8,
		"cap 3: du 5 chinh va 8 ve tinh: %s" % vis_lv3)
	caster.cancel()
	caster.tick(1.0)

	# Khi bay: SpellRig vẫn giữ các vòng chính & vệ tinh (không ẩn trắng), chỉ ẩn vòng mặt đất.
	flight.start(3)
	_check(caster.try_cast_slot(0) and caster.air_cast, "niem khi bay dat air_cast")
	caster.tick(0.7)
	rig._process(0.4)
	var vis_air := _visible_counts(rig)
	_check(vis_air["main"] >= 3 and vis_air["sat"] >= 4 and vis_air["ground"] == 0,
		"khi bay van thay ro vong chinh + ve tinh, an vong dat: %s" % vis_air)
	flight.stop(FlightController.Reason.TOGGLED)

	player.queue_free()
	await _frames(3)


func _test_barrage_no_grand_smooth_levelup() -> void:
	var rig := BarrageRig.new()
	root.add_child(rig)
	await process_frame

	rig.summon(1, 42)
	_check(rig._core_nodes.size() == 2, "BarrageRig dung 2 vong chinh truoc nguc (bo vong sau lung)")
	_check(rig._core_nodes[0].position.z < 0.0, "vong chinh nam phia truoc (-Z)")
	_check(rig.circle_total() == 8 and rig.is_busy(), "cap 1 co 8 ve tinh")
	var first_flyer := rig._flyers[0]
	var prev_age := rig._age
	rig._process(0.35)
	_check(rig._age > prev_age, "age tang binh thuong")
	var age_before_lv2 := rig._age

	# Lên cấp 2 và 3: giữ nguyên object vòng cũ & không reset _age (hết khựng).
	rig.summon(2, 42)
	_check(rig.circle_total() == 16, "len cap 2 co 16 ve tinh")
	_check(rig._flyers[0] == first_flyer, "len cap 2 giu nguyen vong cu (khong xoa dung lai)")
	_check(is_equal_approx(rig._age, age_before_lv2), "len cap 2 khong reset thoi gian _age")

	rig.summon(3, 42)
	_check(rig.circle_total() == 28 and rig._flyers[0] == first_flyer, "len cap 3 bo sung du 28 vong muot ma")
	_check(rig._bolt_material is ShaderMaterial, "tia dan Barrage dung ShaderMaterial")

	var has_front := false
	var has_back := false
	var has_left := false
	var has_right := false
	for fl in rig._flyers:
		var p: Vector3 = fl.node.position
		if p.z < -0.5:
			has_front = true
		if p.z > 0.5:
			has_back = true
		if p.x < -0.5:
			has_left = true
		if p.x > 0.5:
			has_right = true
	_check(has_front and has_back and has_left and has_right,
		"Fibonacci 360 phu du 4 phia (F:%s B:%s L:%s R:%s)" % [has_front, has_back, has_left, has_right])

	var fwd_default: Vector3 = -first_flyer.node.basis.z
	rig.set_target_getter(func() -> Vector3: return Vector3(16.0, 2.0, -4.0))
	rig._process(0.05)
	var fwd_boss: Vector3 = -first_flyer.node.basis.z
	_check(fwd_boss.x > fwd_default.x + 0.1 and fwd_boss.x < 0.9,
		"mat phang huong nhe ve Boss (%.2f -> %.2f)" % [fwd_default.x, fwd_boss.x])

	rig.dismiss()
	_check(not rig.is_busy(), "dang tan khong khoa luot sau")
	rig.queue_free()
	await _frames(2)


func _test_elemental_cast_rig_and_air_grounding() -> void:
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
	await _frames(4)

	var cast_rig := player.get_node_or_null("ElementalCastRig") as ElementalCastRig
	var caster := player.get_node("Spell") as SpellCaster
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	var book := player.get_node("SpellBook") as SpellBook
	_check(cast_rig != null and cast_rig.caster == caster, "player.tscn co ElementalCastRig noi SpellCaster")

	caster.set_physics_process(false)
	# Thử Hỏa Ngục (ô 2) qua 3 cấp
	_check(caster.try_cast_slot(2), "niem Hoa Nguc")
	caster.tick(0.7)
	cast_rig._process(0.3)
	_check(cast_rig._active and cast_rig._rings[0].visible and not cast_rig._rings[1].visible, "cap 1 mo 1 vong")
	caster.tick(1.2)
	cast_rig._process(0.35)
	_check(cast_rig._rings[1].visible, "cap 2 mo them vong 2")
	caster.tick(1.2)
	cast_rig._process(0.35)
	_check(cast_rig._rings[2].visible and cast_rig._orb.visible, "cap 3 mo du 3 vong + cau lua")
	caster.cancel()
	caster.tick(1.0)

	# Khi đang bay ở độ cao y = 9 m, NOVA và STRIKE phải chiếu xuống mặt đất (y ~ 0).
	player.global_position = Vector3(0.0, 9.0, 0.0)
	await _frames(3)
	var nova_pos := []
	arsenal.elemental_triggered.connect(func(kind: int, _lvl: int, orig: Vector3, tgt: Vector3, _sk: SpellSkill) -> void:
		nova_pos.append([kind, orig, tgt]))
	arsenal.execute(book.skill_for(&"fire_nova"), 2, 0.0, -0.3)
	_check(not nova_pos.is_empty() and nova_pos[0][1].y < 0.2, "Hoa Nguc khi bay dat vung chay xuong san: %s" % [nova_pos])
	var strike_tgt := arsenal.resolve_target_pos(player.global_position, 0.0, -0.5, 12.0)
	_check(strike_tgt.y < 0.2, "Loi Dinh khi bay chieu xuong san: %s" % strike_tgt)

	player.queue_free()
	floor_body.queue_free()
	await _frames(3)


func _visible_counts(rig: SpellRig) -> Dictionary:
	var counts := {"main": 0, "ground": 0, "sat": 0}
	for layer in rig._layers:
		if not layer.node.visible:
			continue
		match layer.kind:
			SpellRigLayers.Kind.MAIN:
				counts["main"] += 1
			SpellRigLayers.Kind.GROUND:
				counts["ground"] += 1
			SpellRigLayers.Kind.SATELLITE:
				counts["sat"] += 1
	return counts


func _frames(count: int) -> void:
	for _i in count:
		await physics_frame
