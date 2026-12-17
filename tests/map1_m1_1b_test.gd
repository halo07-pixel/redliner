extends SceneTree
## Kiểm thử M1.1b:
## - Bán kính Map 1 = 60.0 m; trung cảnh cầu đá vỡ, tháp đổ, sương đáy vực (ChasmMist).
## - Núi xa đa lớp dạng ArrayMesh nhận ánh sáng (không còn nón unshaded cho Map 1).
## - ReflectionProbe (UPDATE_ONCE), AgX tonemap, Sun shadow >= 160 m, và compile toàn bộ .gdshader.
## Chạy: D:\Godot_v4.7.2-stable_win64_console.exe --headless --path . --fixed-fps 60 -s tests/map1_m1_1b_test.gd

var _failures: int = 0


func _initialize() -> void:
	await process_frame
	await _run_checks()
	print("map1_m1_1b_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
	quit(1 if _failures > 0 else 0)


func _run_checks() -> void:
	# 1. Kiểm tra compile mọi .gdshader (bao gồm chasm_mist.gdshader)
	var shader_paths := _find_files("res://shaders", "gdshader")
	_check(shader_paths.has("res://shaders/chasm_mist.gdshader"), "co chasm_mist.gdshader")
	for sp in shader_paths:
		var sh := load(sp) as Shader
		_check(sh != null, "load duoc shader %s" % sp)
		if sh:
			var _u := sh.get_shader_uniform_list()

	var world: Node = (load("res://scenes/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	await physics_frame
	await physics_frame

	var arena := world.get_node("Arena") as ArenaBuilder
	var built := arena.get_node("BuiltArena") as Node3D
	var world_env := world.get_node("WorldEnvironment") as WorldEnvironment
	var sun := world.get_node("Sun") as DirectionalLight3D
	var probe := world.get_node_or_null("ReflectionProbe") as ReflectionProbe

	_check(is_equal_approx(arena.active_radius(), 60.0), "Map 1 chot ban kinh 60.0 m (got %.1f)" % arena.active_radius())
	_check(built.get_node_or_null("ChasmMist") is MeshInstance3D, "co lop suong day vuc ChasmMist")
	_check(sun.directional_shadow_max_distance >= 160.0,
		"Sun shadow >= 160 m (got %.1f)" % sun.directional_shadow_max_distance)
	_check(world_env.environment.tonemap_mode == Environment.TONE_MAPPER_AGX,
		"Environment dung tonemap AgX")
	_check(probe != null and probe.update_mode == ReflectionProbe.UPDATE_ONCE,
		"co ReflectionProbe dung UPDATE_ONCE")

	var ridge_count := 0
	for child in built.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is ArrayMesh:
			ridge_count += 1
	_check(ridge_count == 24, "co du 24 dai nui ArrayMesh 2 tang (got %d)" % ridge_count)

	world.queue_free()
	await process_frame
	await process_frame


func _find_files(dir: String, ext: String) -> PackedStringArray:
	var found := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() == ext:
			found.append(dir.path_join(file))
	return found


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
