extends SceneTree
## Test 3 ArenaTheme, ArenaBuilder.apply_theme (khong ro ri node) va LightingRig.apply_theme.
## Chạy: godot --headless --path . --fixed-fps 60 -s tests/arena_theme_test.gd

const THEME_PATHS := [
	"res://data/world/twilight_ruins.tres",
	"res://data/world/ember_citadel.tres",
	"res://data/world/frost_sanctum.tres",
]

var _world: Node
var _frame: int = 0
var _failures: int = 0


func _initialize() -> void:
	_world = load("res://scenes/world.tscn").instantiate()
	root.add_child(_world)


func _physics_process(_delta: float) -> bool:
	_frame += 1
	if _frame == 2:
		_run_checks()
	elif _frame == 4:
		_check_no_node_leak()
		_world.queue_free()
	elif _frame == 6:
		print("arena_theme_test: %s (%d loi)" % ["DAT" if _failures == 0 else "LOI", _failures])
		quit(1 if _failures > 0 else 0)
	return false


func _run_checks() -> void:
	var arena := _world.get_node_or_null("Arena") as ArenaBuilder
	var lighting := _world.get_node_or_null("LightingRig") as LightingRig
	var world_env := _world.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := _world.get_node_or_null("Sun") as DirectionalLight3D
	_check(arena != null and lighting != null, "co ArenaBuilder va LightingRig")
	if arena == null or lighting == null:
		return

	var themes: Array[ArenaTheme] = []
	for path in THEME_PATHS:
		var t := load(path) as ArenaTheme
		_check(t != null, "tai duoc %s" % path)
		if t:
			themes.append(t)
	_check(themes.size() == 3, "du 3 ArenaTheme")
	if themes.size() < 3:
		return

	_check(themes[0].display_name != themes[1].display_name and themes[1].display_name != themes[2].display_name,
		"3 theme co ten khac nhau")

	for t in themes:
		arena.apply_theme(t)
		lighting.apply_theme(t)
		_check(arena._built_root != null, "co _built_root sau apply_theme %s" % t.display_name)
		_check(arena.active_radius() >= 44.0, "san %s rong >= 44 m (%.1f)" % [t.display_name, arena.active_radius()])
		_check(arena._built_root.get_node_or_null("AmbientParticles") is GPUParticles3D,
			"co hat khi quyen cho %s" % t.display_name)
		var prop_count := 0
		for child in arena._built_root.get_children():
			if child is DestructibleProp:
				prop_count += 1
		_check(prop_count >= 4, "san %s co >= 4 cong trinh pha huy duoc (%d)" % [t.display_name, prop_count])
		_check(is_equal_approx(world_env.environment.fog_density, t.fog_density),
			"LightingRig dong bo fog_density cho %s" % t.display_name)
		_check(sun.light_color.is_equal_approx(t.sun_color),
			"LightingRig dong bo sun_color cho %s" % t.display_name)


func _check_no_node_leak() -> void:
	var arena := _world.get_node_or_null("Arena") as ArenaBuilder
	if arena == null:
		return
	var count := 0
	for c in arena.get_children():
		if not c.is_queued_for_deletion():
			count += 1
	_check(count == 1, "chi con 1 _built_root, khong ro ri node (%d)" % count)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)
