extends SceneTree
## Bảng so sánh tỉ lệ M44b (không phải ảnh tài liệu của game): 4 bộ tỉ lệ A-D + cột mốc 1,8 m, chụp trước / bên / 3-4.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 -s tools/screenshots/shoot_proportions.gd -- <proportions.glb> <outdir>

func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var glb: String = args[0]
	var out_dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.84, 0.88)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, -25.0, 0.0)
	world.add_child(sun)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(glb, st)
	var scene: Node = doc.generate_scene(st)
	world.add_child(scene)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14.0, 6.0)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.62, 0.64, 0.68)
	floor_mi.material_override = fm
	world.add_child(floor_mi)
	# cột mốc 1,8 m + vạch mỗi 0,3 m
	var pole := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 1.8, 0.03)
	pole.mesh = bm
	pole.position = Vector3(-3.4, 0.9, 0.0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.9, 0.2, 0.2)
	pole.material_override = pmat
	world.add_child(pole)
	var names: Array = ["A  người thật", "B  FPS", "C  hoạt hình 3D", "D  đồ chơi"]
	for i in 4:
		var lb := Label3D.new()
		lb.text = names[i]
		lb.font_size = 56
		lb.pixel_size = 0.004
		lb.modulate = Color(0.1, 0.1, 0.1)
		lb.position = Vector3(2.4 - i * 1.6, 2.15, 0.0)
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		world.add_child(lb)
	var cam := Camera3D.new()
	cam.fov = 28.0
	world.add_child(cam)
	cam.current = true
	var views: Dictionary = {
		"front": [Vector3(-0.4, 1.05, -8.6), Vector3(0.0, 180.0, 0.0)],
		"three_quarter": [Vector3(-4.2, 1.2, -7.2), Vector3(-2.0, 155.0, 0.0)],
	}
	for k in views:
		cam.position = views[k][0]
		cam.rotation_degrees = views[k][1]
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("%s/prop_%s.png" % [out_dir, k])
	# bên: từng nhân vật xoay 90° tại chỗ rồi chụp lại trục ngang
	for c in scene.get_children():
		if c is Node3D:
			(c as Node3D).rotation_degrees = Vector3(0.0, 90.0, 0.0)
	cam.position = Vector3(-0.4, 1.05, -8.6)
	cam.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("%s/prop_side.png" % out_dir)
	print("saved")
	quit()
