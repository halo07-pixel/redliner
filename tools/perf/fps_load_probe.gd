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
	if director:
		director.set_boss_ai_enabled(false)
		var player := director.player as Node3D
		if player:
			player.global_position = Vector3(0.0, 0.0, 12.0)
			if player.has_method(&"reset_physics_interpolation"):
				player.reset_physics_interpolation()
			var rig := player.get_node_or_null("CameraRig") as CameraRig
			if rig:
				rig._yaw = 0.0
				rig.rotation.y = 0.0
				rig._pitch = -0.18
				rig._zoom_length = 7.5
		if director.boss:
			director.boss.global_position = Vector3(0.0, 0.0, -10.0)

	# Warmup 60 frames
	for _i in 60:
		await process_frame

	# Trigger heavy simultaneous destruction load: cleave 2 pillars, shatter 4 pillars, 6 craters, 2 gouges
	var props := get_nodes_in_group(&"destructible_prop")
	for i in props.size():
		var prop := props[i] as DestructibleProp
		if prop == null or not prop.is_intact():
			continue
		if i < 2:
			prop.cleave(prop.global_position + Vector3(0.0, 2.8, 0.0), Vector3(0.4, 0.85, 0.1), Vector3(8.5, 0.0, 3.0), Color.CYAN)
		else:
			prop.shatter(Vector3(0.0, 1.0, -6.0), 13.0)

	var gp := world.get_node_or_null("GroundPhysicsFx") as GroundPhysicsFx
	if gp:
		for k in 6:
			var ang := TAU * float(k) / 6.0
			gp.spawn_crater(Vector3(cos(ang) * 9.0, 0.2, -6.0 + sin(ang) * 9.0), 3.4, 1.1, Color(1.0, 0.55, 0.2), k + 11)
		gp.spawn_gouge_trail(Vector3(-8.0, 0.8, -6.0), Vector3(8.0, 0.8, -6.0), 2.4, Color(0.35, 0.9, 1.0), 7)
		gp.spawn_gouge_trail(Vector3(0.0, 0.8, 3.0), Vector3(0.0, 0.8, -14.0), 2.4, Color(0.35, 0.9, 1.0), 9)

	for _i in 8:
		await physics_frame

	if shot_path != "" and not headless_mode:
		var img := root.get_texture().get_image()
		if img:
			img.save_png(shot_path)

	var debris_cnt := get_nodes_in_group(&"physics_debris").size()
	var ms := PackedFloat64Array()
	var start_usec := Time.get_ticks_usec()
	var last := start_usec
	for _i in frames:
		await process_frame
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
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

	print("FPS_LOAD_PROBE mode=%s renderer=%s debris=%d frames=%d avg_ms=%.3f p95_ms=%.3f p99_ms=%.3f avg_fps=%.1f phys_ms=%.3f draw_calls=%d objects=%d primitives=%d" % [
		"headless" if headless_mode else "forward_plus_window",
		RenderingServer.get_current_rendering_method(),
		debris_cnt,
		frames,
		avg_ms,
		p95_ms,
		p99_ms,
		avg_fps,
		phys_ms,
		int(draw_calls),
		int(objs),
		int(prims)
	])
	world.queue_free()
	await process_frame
	quit(0)
