extends SceneTree
## Dải tư thế hành động: mỗi bot x hành động chụp ở 45% thời lượng, nhìn 3/4 trước. Dưới Xvfb:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -s tools/screenshots/shoot_actions.gd -- <thư mục> [pose]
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
	var acts: Dictionary = {"swordsman": ["swing", "parry", "parry_miss", "parry_hit", "hurt", "clash", "stagger", "die"], "gunner": ["shoot", "hurt", "stagger", "die"], "bomber": ["throw", "shoot", "hurt", "die"], "titan": ["swing", "slam", "hurt", "stagger", "die"]}
	var dur: Dictionary = {"swing": 0.9, "shoot": 0.3, "parry": 0.4, "parry_miss": 0.3, "parry_hit": 0.3, "hurt": 0.3, "clash": 0.5, "stagger": 0.9, "die": 1.5, "throw": 0.5, "slam": 1.0}
	var data: Dictionary = {"swing": {"windup": 0.28, "active": 0.12, "recovery": 0.5}, "hurt": {"direction": Vector3(0, 0, 1)}, "clash": {"direction": Vector3(0, 0, 1)}, "die": {"direction": Vector3(0, 0, 1)}, "slam": {"windup": 0.5, "active": 0.2, "recovery": 0.3}}
	var only: String = OS.get_environment("KIND")
	for k in acts:
		if only != "" and k != only:
			continue
		for a in acts[k]:
			var m: Node3D = L.new()
			m.kind = k
			m.color = Global.BOTS[k]["color"] if Global.BOTS.has(k) else Color(0.8, 0.3, 0.2)
			m.ik_feet = false
			world.add_child(m)
			var sc: float = 1.5 if k == "titan" else 1.0
			m.scale = Vector3.ONE * sc
			for i in 30:
				m.animate(1.0 / 60.0, 0.0, true, 0.0, "", 1.0)
			m.play(a, dur[a], data.get(a, {}))
			for i in int(float(dur[a]) * 60.0 * (0.30 if a == "swing" or a == "slam" else 0.45)):
				m.animate(1.0 / 60.0, 0.0, true, 0.0, "", 1.0)
			var yaw: float = deg_to_rad(35.0)
			var dist: float = 5.0 * sc * 0.55
			cam.position = Vector3(sin(yaw) * -dist, 0.95 * sc + 0.1 * sc, -cos(yaw) * dist)
			cam.look_at(Vector3(0, 0.95 * sc, 0))
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out_dir, k, a])
			m.queue_free()
			await process_frame
	print("done")
	quit()
