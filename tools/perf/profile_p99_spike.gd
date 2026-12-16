extends SceneTree

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scenario := args[0] if args.size() > 0 else "full"  # debris_only | no_spells | no_boss | full
	var frames := 180

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await process_frame
	await physics_frame
	await physics_frame

	var director := world.get_node("ArenaDirector") as ArenaDirector
	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	director.unlock_all_spells()
	director.set_boss_ai_enabled(false)
	if scenario != "debris_only" and scenario != "no_boss":
		boss.force_phase_2()
		(boss.get_node("Health") as Health).set_invulnerable(true)
	else:
		(boss.get_node("Health") as Health).set_invulnerable(true)
	(player.get_node("Health") as Health).set_invulnerable(true)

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

	# Shatter/cleave pillars + spawn craters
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

	if scenario == "no_spells" or scenario == "full":
		director.set_boss_ai_enabled(true)

	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var spell_caster := player.get_node_or_null("Spell") as SpellCaster
	if (scenario == "no_boss" or scenario == "full") and arsenal and book:
		var aim_to := Vector2(boss.global_position.x - player.global_position.x, boss.global_position.z - player.global_position.z)
		var yaw := atan2(-aim_to.x, -aim_to.y)
		arsenal.execute(book.skill_for(&"fire_nova"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"thunder_strike"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"crescent_slash"), 3, yaw, 0.0)
		arsenal.execute(book.skill_for(&"frost_prison"), 3, yaw, 0.0)
		if spell_caster:
			spell_caster.released.emit(3, 0.0)

	for _i in 10:
		await physics_frame

	var ms := PackedFloat64Array()
	var spikes: Array[String] = []
	var start_usec := Time.get_ticks_usec()
	var last := start_usec
	for i in frames:
		await process_frame
		if (scenario == "no_boss" or scenario == "full") and i == int(frames * 0.45) and arsenal and book:
			arsenal.execute(book.skill_for(&"fire_nova"), 3, 0.0, 0.0)
			arsenal.execute(book.skill_for(&"crescent_slash"), 3, 0.0, 0.0)
		var now := Time.get_ticks_usec()
		var dt_ms := float(now - last) / 1000.0
		ms.append(dt_ms)
		last = now
		if dt_ms >= 6.5:
			var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			var atk_var: Variant = boss.get(&"_attack")
			var atk_name: String = str(atk_var.get(&"skill_name")) if atk_var != null else "none"
			var ars_n := arsenal.active_count() if arsenal else 0
			spikes.append("f=%d dt=%.2f proc=%.2f phys=%.2f bs=%d(%s) ars=%d dc=%d" % [
				i, dt_ms, proc_ms, phys_ms, int(boss._state), atk_name, ars_n,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			])

	var total_sec := float(last - start_usec) / 1000000.0
	ms.sort()
	var avg_ms := 0.0
	for v in ms:
		avg_ms += v / float(ms.size())
	print("PROFILE scenario=%s avg_ms=%.3f p95=%.3f p99=%.3f max=%.3f fps=%.1f spikes=%s" % [
		scenario,
		avg_ms,
		ms[int(float(ms.size()) * 0.95)],
		ms[int(float(ms.size()) * 0.99)],
		ms[ms.size() - 1],
		float(frames) / maxf(total_sec, 0.0001),
		str(spikes)
	])
	quit(0)
