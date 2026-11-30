extends SceneTree
## Ảnh kiểm tra từng bot ở nhiều góc (trước, 3/4, bên, sau) + cận mặt. Dưới Xvfb:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -s tools/screenshots/shoot_views.gd -- <thư mục> [pose]
## pose: idle (mặc định) | run

func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "docs/screenshots"
	var pose: String = args[1] if args.size() > 1 else "idle"
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.45, 0.5, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, -30.0, 0.0)
	world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10.0, 10.0)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.25, 0.26, 0.3)
	floor_mi.material_override = fm
	world.add_child(floor_mi)
	var L = load("res://scripts/mannequin_lowpoly.gd")
	var cam := Camera3D.new()
	cam.fov = 40.0
	world.add_child(cam)
	cam.current = true
	var kinds: Array = ["swordsman", "gunner", "elite", "rusher", "bomber", "titan"]
	var only: String = OS.get_environment("KIND")
	for k in kinds:
		if only != "" and k != only:
			continue
		var m: Node3D = L.new()
		m.kind = k
		m.color = Global.BOTS[k]["color"] if Global.BOTS.has(k) else Color(0.8, 0.3, 0.2)
		m.ik_feet = false
		world.add_child(m)
		var sc: float = 1.5 if k == "titan" else 1.0
		m.scale = Vector3.ONE * sc
		if pose == "run":
			for i in 14:
				m.animate(0.04, 6.0, true, 0.0, "", 1.0)
		else:
			m.animate(0.02, 0.0, true, 0.0, "", 1.0)
		var views: Array = [["front", 0.0, 1.0, 5.0], ["q34", 35.0, 1.0, 5.0], ["side", 90.0, 1.0, 5.0], ["back", 180.0, 1.0, 5.0], ["face", 20.0, 1.0 + 0.0, 1.2]]
		for v in views:
			var yaw: float = deg_to_rad(float(v[1]))
			var dist: float = float(v[3]) * sc * (0.55 if v[0] != "face" else 0.32)
			var center_y: float = (0.95 if v[0] != "face" else 1.73) * sc
			cam.position = Vector3(sin(yaw) * -dist, center_y + 0.1 * sc, -cos(yaw) * dist)
			cam.look_at(Vector3(0, center_y, 0))
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out_dir, k, pose, v[0]])
		m.queue_free()
		await process_frame
	print("done")
	quit()
