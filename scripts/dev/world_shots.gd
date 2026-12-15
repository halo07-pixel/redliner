class_name WorldShots
extends Node
## Tự động chụp screenshot các trạng thái khi chạy `scenes/world.tscn -- auto_shots`
## với biến môi trường `SHOT=<thu_muc_anh>`.

@export var director: ArenaDirector
@export var sandbox_panel: SandboxPanel
@export var damage_numbers: DamageNumbers
@export var themes: Array[ArenaTheme] = []


func _ready() -> void:
	if not ("auto_shots" in OS.get_cmdline_user_args()):
		return
	call_deferred(&"_run")


func _run() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)

	if director:
		director.set_boss_ai_enabled(false)

	# --- Milestone 2B: 6 ảnh phép mới & SpellBook UI ---
	await _shot_fire_nova()
	await _shot_thunder_strike()
	await _shot_crescent_slash()
	await _shot_frost_prison()
	await _shot_spirit_siphon()
	await _shot_spellbook_ui()

	get_tree().quit(0)


func _shot_fire_nova() -> void:
	if director == null:
		return
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(1.5, 0.0, 4.2)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 1.4, 8.8)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"fire_nova"), 3, _yaw_to(player, boss), 0.0)
	await _wait_physics(14)
	await _wait_frames(2)
	_save("m2b_fire_nova")
	arsenal.clear_active()


func _shot_thunder_strike() -> void:
	if director == null:
		return
	_clear_damage_numbers()
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var lock_on := player.get_node_or_null("LockOn") as LockOn
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(2.4, 0.0, 8.8)
	if lock_on:
		lock_on._set_target(boss)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 3.0, 8.2)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"thunder_strike"), 3, _yaw_to(player, boss), 0.0)
	# Đợi qua 0.15 s để thấy cả cột sét chính lẫn 4 tia phụ.
	await _wait_physics(11)
	await _wait_frames(2)
	_save("m2b_thunder_strike")
	if lock_on:
		lock_on._set_target(null)
	arsenal.clear_active()


func _shot_crescent_slash() -> void:
	if director == null:
		return
	_clear_damage_numbers()
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(1.2, 0.0, 7.2)
	var yaw := _yaw_to(player, boss)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 1.4, 6.4)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"crescent_slash"), 3, yaw, 0.0)
	await _wait_physics(9)
	await _wait_frames(2)
	_save("m2b_crescent_slash")
	arsenal.clear_active()


func _shot_frost_prison() -> void:
	if director == null:
		return
	_clear_damage_numbers()
	director.select_boss(0, true)
	if themes.size() > 1:
		director.apply_theme(themes[1])
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var lock_on := player.get_node_or_null("LockOn") as LockOn
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(1.8, 0.0, 8.2)
	if lock_on:
		lock_on._set_target(boss)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 1.6, 7.2)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"frost_prison"), 3, _yaw_to(player, boss), 0.0)
	await _wait_physics(14)
	await _wait_frames(2)
	_save("m2b_frost_prison")
	if lock_on:
		lock_on._set_target(null)
	arsenal.clear_active()


func _shot_spirit_siphon() -> void:
	if director == null:
		return
	_clear_damage_numbers()
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player
	var boss := director.boss
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var p_health := player.get_node_or_null("Health") as Health
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(0.8, 0.0, 3.6)
	if p_health:
		p_health.take_damage(30.0, boss)
	_aim_player_and_camera(player, boss.global_position + Vector3.UP * 1.2, 7.2)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"spirit_siphon"), 2, _yaw_to(player, boss), 0.0)
	await _wait_physics(34)
	await _wait_frames(2)
	_save("m2b_spirit_siphon")
	arsenal.clear_active()


func _shot_spellbook_ui() -> void:
	if director == null:
		return
	_clear_damage_numbers()
	director.reset_encounter()
	await _wait_frames(6)
	var player := director.player
	if not is_instance_valid(player):
		return
	var inv_ui := player.get_node_or_null("UI/InventoryUI") as InventoryUI
	if inv_ui:
		inv_ui._set_open(true)
		if inv_ui._tabs and inv_ui._tabs.get_tab_count() > 1:
			inv_ui._tabs.current_tab = 1
	await _wait_frames(8)
	_save("m2b_spellbook_ui")
	if inv_ui:
		inv_ui._set_open(false)


func _yaw_to(from_node: Node3D, to_node: Node3D) -> float:
	var flat := to_node.global_position - from_node.global_position
	flat.y = 0.0
	return atan2(-flat.x, -flat.z) if flat.length_squared() > 0.0001 else 0.0


func _aim_player_and_camera(player: Node3D, look_target: Vector3, zoom: float = 5.0) -> void:
	var to_tgt := look_target - (player.global_position + Vector3.UP * 1.4)
	var flat := Vector3(to_tgt.x, 0.0, to_tgt.z)
	var yaw := atan2(-flat.x, -flat.z) if flat.length_squared() > 0.0001 else 0.0
	var horiz := maxf(flat.length(), 0.1)
	var pitch := clampf(atan2(to_tgt.y, horiz) - 0.16, -0.7, 0.45)
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.rotation.y = yaw
	var cam := player.get_node_or_null("CameraRig") as CameraRig
	if cam:
		cam._yaw = yaw
		cam._pitch = pitch
		cam._zoom_length = zoom
		cam.yaw_changed.emit(yaw)
		cam.pitch_changed.emit(pitch)


func _wait_frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _wait_physics(count: int) -> void:
	for _i in count:
		Engine.time_scale = 1.0
		await get_tree().physics_frame
	Engine.time_scale = 1.0


func _clear_damage_numbers() -> void:
	if damage_numbers == null:
		return
	for child in damage_numbers.get_children():
		child.queue_free()


func _save(filename: String) -> void:
	var dir := OS.get_environment("SHOT")
	if dir == "":
		return
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [dir, filename]
	img.save_png(path)
	print("Saved ", path)
