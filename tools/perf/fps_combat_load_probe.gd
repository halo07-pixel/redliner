extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var frames := int(args[0]) if args.size() > 0 else 180
	var shot_path := args[1] if args.size() > 1 else ""
	var headless_mode := DisplayServer.get_name() == "headless"
	if headless_mode:
		OS.low_processor_usage_mode_sleep_usec = 0

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await physics_frame
	await physics_frame

	var director := world.get_node_or_null("ArenaDirector") as ArenaDirector
	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	director.unlock_all_spells()
	director.set_boss_ai_enabled(false)
	boss.force_phase_2()
	(player.get_node("Health") as Health).set_invulnerable(true)
	(boss.get_node("Health") as Health).set_invulnerable(true)

	player.global_position = Vector3(0.0, 0.0, 9.0)
	boss.global_position = Vector3(0.0, 0.0, -3.5)
	if player.has_method(&"reset_physics_interpolation"):
		player.reset_physics_interpolation()
	var rig := player.get_node_or_null("CameraRig") as CameraRig
	if rig:
		rig._yaw = 0.0
		rig.rotation.y = 0.0
		rig._pitch = -0.22
		rig._zoom_length = 8.0

	for _i in 24:
		await process_frame

	# Pha huy nhieu cong trinh + mat dat + kich hoat Boss AI + hat phep nguyen to
	var props := get_nodes_in_group(&"destructible_prop")
	for i in props.size():
		var prop := props[i] as DestructibleProp
		if prop == null or not prop.is_intact():
			continue
		if i < 2:
			prop.cleave(prop.global_position + Vector3(0.0, 2.8, 0.0), Vector3(0.4, 0.85, 0.1), Vector3(8.5, 0.0, 3.0), Color.CYAN)
		else:
			prop.shatter(Vector3(0.0, 1.0, -4.0), 12.0)

	var gp := world.get_node_or_null("GroundPhysicsFx") as GroundPhysicsFx
	if gp:
		for k in 5:
			var ang := TAU * float(k) / 5.0
			gp.spawn_crater(Vector3(cos(ang) * 8.0, 0.2, -3.0 + sin(ang) * 8.0), 3.0, 1.0, Color(1.0, 0.55, 0.2), k + 11)
		gp.spawn_gouge_trail(Vector3(-6.0, 0.8, 1.0), Vector3(6.0, 0.8, -5.0), 2.2, Color(0.35, 0.9, 1.0), 7)

	director.set_boss_ai_enabled(true)
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var spell_caster := player.get_node_or_null("Spell") as SpellCaster
	if arsenal and book:
		var aim_to := Vector2(boss.global_position.x - player.global_position.x, boss.global_position.z - player.global_position.z)
		var yaw := atan2(-aim_to.x, -aim_to.y)
		arsenal.execute(book.skill_for(&"fire_nova"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"thunder_strike"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"crescent_slash"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"frost_prison"), 3, yaw, 0.0)
	if spell_caster:
		spell_caster.released.emit(3, 0.0)  # Sinh tia phep + hat sang SpellRig

	for _i in 10:
		await physics_frame

	if shot_path != "" and not headless_mode:
		var img := root.get_texture().get_image()
		if img:
			img.save_png(shot_path)

	var debris_cnt := get_nodes_in_group(&"physics_debris").size()
	var prop_deb_cnt := get_nodes_in_group(&"prop_debris").size()
	var ms := PackedFloat64Array()
	var start_usec := Time.get_ticks_usec()
	var last := start_usec
	for i in frames:
		await process_frame
		# Giu phep tiep dien nhe giua chu ky do
		if i == int(frames * 0.45) and arsenal and book:
			arsenal.execute(book.skill_for(&"fire_nova"), 3, 0.0, 0.0)
			arsenal.execute(book.skill_for(&"crescent_slash"), 3, 0.0, 0.0)
		var now := Time.get_ticks_usec()
		ms.append(float(now - last) / 1000.0)
		last = now
	var total_sec := float(last - start_usec) / 1000000.0

	ms.sort()
	var avg_ms := 0.0
	for v in ms:
		avg_ms += v / float(ms.size())
	var p95_ms := ms[int(float(ms.size()) * 0.95)]
	var p99_ms := ms[int(float(ms.size()) * 0.99)]
	var avg_fps := float(frames) / maxf(total_sec, 0.0001)
	var draw_calls := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)

	print("FPS_COMBAT_LOAD mode=%s debris=%d prop_debris=%d boss_state=%d frames=%d avg_ms=%.3f p95_ms=%.3f p99_ms=%.3f avg_fps=%.1f draw_calls=%d objects=%d primitives=%d" % [
		"headless" if headless_mode else "forward_plus_window",
		debris_cnt,
		prop_deb_cnt,
		int(boss._state),
		frames,
		avg_ms,
		p95_ms,
		p99_ms,
		avg_fps,
		int(draw_calls),
		int(objs),
		int(prims),
	])
	quit(0)
