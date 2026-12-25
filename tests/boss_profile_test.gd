extends "res://tests/test_base.gd"
## Test BossProfile, model 3 Boss mới (boss.glb, boss_frost.glb, boss_sky.glb),
## xương vũ khí/cánh 2 khớp, CoreHurtbox, Boss.apply_profile và ArenaDirector Boss Rush.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/boss_profile_test.gd


func _initialize() -> void:
	await process_frame
	await _test_profiles_and_glbs()
	await _test_boss_apply_profile()
	await _test_arena_director_boss_rush()
	print("boss_profile_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _test_profiles_and_glbs() -> void:
	var iron := load("res://data/boss/profiles/iron_warden.tres") as BossProfile
	var frost := load("res://data/boss/profiles/frost_warden.tres") as BossProfile
	var sky := load("res://data/boss/profiles/sky_sovereign.tres") as BossProfile
	_check(iron != null and frost != null and sky != null, "nap du 3 BossProfile .tres")
	if iron == null or frost == null or sky == null:
		return
	_check(iron.id == &"iron_warden" and iron.max_health == 1050.0 and iron.attacks.size() == 8, "iron_warden dung chi so va 8 chieu")
	_check(is_equal_approx(iron.chase_speed, 3.7) and is_equal_approx(frost.chase_speed, 3.8) and is_equal_approx(sky.chase_speed, 4.3), "toc do duoi moi boss")
	_check(frost.id == &"frost_warden" and frost.max_health == 1150.0 and frost.attacks.size() == 8, "frost_warden dung chi so va 8 chieu")
	_check(sky.id == &"sky_sovereign" and sky.max_health == 1300.0 and sky.attacks.size() == 8, "sky_sovereign dung chi so va 8 chieu")
	_check(iron.preferred_theme != null and frost.preferred_theme != null and sky.preferred_theme != null, "ca 3 profile co preferred_theme")

	var iron_scene := load("res://assets/characters/boss.glb") as PackedScene
	var frost_scene := load("res://assets/characters/boss_frost.glb") as PackedScene
	var sky_scene := load("res://assets/characters/boss_sky.glb") as PackedScene
	_check(iron_scene != null and frost_scene != null and sky_scene != null, "nap du 3 file boss GLB")

	if iron_scene:
		var inst := iron_scene.instantiate()
		root.add_child(inst)
		var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		_check(anim != null and anim.has_animation(&"guard") and anim.has_animation(&"stagger") and anim.has_animation(&"throw_boulder"),
			"boss.glb co clip guard, stagger, throw_boulder")
		_check(skel != null and skel.get_bone_count() == 55 and skel.find_bone(&"Weapon_R") >= 0,
			"boss.glb co 55 xuong (54 goc + Weapon_R)")
		inst.queue_free()
		await process_frame

	if frost_scene:
		var inst := frost_scene.instantiate()
		root.add_child(inst)
		var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		_check(anim != null and anim.has_animation(&"cast_frost") and anim.has_animation(&"frost_rain") and anim.has_animation(&"frost_dash"),
			"boss_frost.glb co clip cast_frost, frost_rain, frost_dash")
		_check(skel != null and skel.get_bone_count() == 56 and skel.find_bone(&"Weapon_R") >= 0 and skel.find_bone(&"Halo_Back") >= 0,
			"boss_frost.glb co 56 xuong (54 goc + Weapon_R + Halo_Back)")
		inst.queue_free()
		await process_frame

	if sky_scene:
		var inst := sky_scene.instantiate()
		root.add_child(inst)
		var anim := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var skel := inst.find_child("Skeleton3D", true, false) as Skeleton3D
		_check(anim != null and anim.has_animation(&"sky_hover") and anim.has_animation(&"sky_dive") and anim.has_animation(&"sky_idle") and anim.has_animation(&"sky_slash"),
			"boss_sky.glb co du clip sky_hover, sky_dive, sky_idle, sky_slash")
		if skel:
			var wl := skel.find_bone(&"Wing_L")
			var wtl := skel.find_bone(&"WingTip_L")
			var wr := skel.find_bone(&"Wing_R")
			var wtr := skel.find_bone(&"WingTip_R")
			var chest := skel.find_bone(&"Chest")
			_check(skel.get_bone_count() == 60 and wl >= 0 and wtl >= 0 and wr >= 0 and wtr >= 0,
				"boss_sky.glb co 60 xuong (54 goc + 2 vu khi + canh 2 khop)")
			_check(wl >= 0 and wr >= 0 and skel.get_bone_parent(wl) == chest and skel.get_bone_parent(wtl) == wl,
				"Wing_L la con cua Chest va WingTip_L la con cua Wing_L")
			_check(skel.find_bone(&"UpperArm_L") >= 0 and skel.find_bone(&"UpperArm_R") >= 0,
				"boss_sky.glb van giu UpperArm_L/R cho boss_pad.tscn")
		inst.queue_free()
		await process_frame


func _test_boss_apply_profile() -> void:
	var boss_scene := load("res://scenes/enemy/boss.tscn") as PackedScene
	var boss := boss_scene.instantiate() as Boss
	root.add_child(boss)
	boss.set_ai_enabled(false)
	await process_frame

	var frost := load("res://data/boss/profiles/frost_warden.tres") as BossProfile
	var sky := load("res://data/boss/profiles/sky_sovereign.tres") as BossProfile
	var iron := load("res://data/boss/profiles/iron_warden.tres") as BossProfile

	boss.apply_profile(iron)
	await process_frame
	_check(boss.display_name == "Thiết Khôi" and is_equal_approx(boss.health.max_health, 1050.0), "apply_profile Thiet Khoi")
	_check(is_equal_approx(boss.think_time_min, 0.35) and is_equal_approx(boss.think_time_max, 0.75), "nhip nghi giua don")
	_check(boss._core_hurtbox != null, "Thiet Khoi co CoreHurtbox diem yeu tren cao")

	boss.apply_profile(frost)
	await process_frame
	_check(boss.display_name == "Băng Vệ", "apply_profile cap nhat display_name Bang Ve")
	_check(is_equal_approx(boss.health.max_health, 1150.0), "apply_profile cap nhat max_health = 1150")
	_check(boss.attacks.size() == 8, "apply_profile cap nhat mang 8 chieu")
	_check(boss.glow_color.is_equal_approx(frost.glow_color), "apply_profile cap nhat glow_color")
	_check(boss._anim != null and boss._anim.has_animation(&"cast_frost"), "apply_profile doi model sang boss_frost.glb")
	_check(boss._pads.size() == 2, "boss_frost giu du 2 giap vai boss_pad")
	_check(boss._core_hurtbox == null, "Bang Ve khong co CoreHurtbox")

	boss.apply_profile(sky)
	await process_frame
	_check(boss.display_name == "Thiên Khôi" and is_equal_approx(boss.health.max_health, 1300.0), "apply_profile sang Thien Khoi")
	_check(boss._anim != null and boss._anim.has_animation(&"sky_hover") and boss._anim.has_animation(&"sky_slash"),
		"apply_profile doi model sang boss_sky.glb")
	_check(boss._pads.size() == 2, "boss_sky giu du 2 giap vai boss_pad")

	boss.queue_free()
	await process_frame
	await process_frame


func _test_arena_director_boss_rush() -> void:
	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await process_frame
	var director := world.get_node("ArenaDirector") as ArenaDirector
	var overlay := world.get_node("GameUi/MatchOverlay") as MatchOverlay
	director.set_boss_ai_enabled(false)

	_check(director.boss_profiles.size() == 3, "world.tscn gan du 3 boss_profiles")
	_check(director.current_boss_index == 0 and director.has_next_boss(), "bat dau o Boss 0 va con boss tiep theo")
	director.boss.health.take_damage(9999.0, director.player)
	await create_timer(MatchOverlay.VICTORY_DELAY + 0.1).timeout
	_check(overlay.is_open() and overlay._next_boss_btn.visible, "ha Boss 1 hien nut Boss tiep theo")
	_check(director.advance_next_boss(), "advance_next_boss chuyen sang Boss 2")
	await process_frame
	_check(director.current_boss_index == 1 and director.boss.display_name == "Băng Vệ", "Boss 2 la Bang Ve")

	director.select_boss(2, true)
	await process_frame
	_check(not director.has_next_boss() and director.boss.display_name == "Thiên Khôi", "Boss 3 la Thien Khoi (cuoi)")
	director.boss.health.take_damage(9999.0, director.player)
	await create_timer(MatchOverlay.VICTORY_DELAY + 0.1).timeout
	_check(overlay.is_open() and not overlay._next_boss_btn.visible, "ha Boss cuoi an nut Boss tiep theo")
	_check(overlay._title_label.text == "HOÀN THÀNH BOSS RUSH", "ha Boss cuoi hien HOAN THANH BOSS RUSH")

	world.queue_free()
	await process_frame
	await process_frame
