class_name WorldShots
extends Node
## Tự động chụp screenshot các trạng thái khi chạy `scenes/world.tscn -- auto_shots`
## với biến môi trường `SHOT=<thu_muc_anh>`.

@export var director: ArenaDirector
@export var sandbox_panel: SandboxPanel
@export var damage_numbers: DamageNumbers
@export var themes: Array[ArenaTheme] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "p1c_shots" in args:
		call_deferred(&"_run_p1c")
		return
	if "p1b_shots" in args:
		call_deferred(&"_run_p1b")
		return
	if not ("auto_shots" in args):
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


func _run_p1b() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots P1B renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)
	if director:
		director.set_boss_ai_enabled(false)
	await _shot_p1b_roll()
	await _shot_p1b_ragdoll()
	await _shot_p1b_steps()
	await _shot_p1b_hitstop()
	get_tree().quit(0)


func _shot_p1b_roll() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Node3D
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = Vector3(0.0, 0.0, 2.0)
	_aim_player_and_camera(player, Vector3(0.0, 0.7, -4.0), 4.6)
	var cam := player.get_node_or_null("CameraRig") as CameraRig
	if cam:
		cam._yaw = -0.95
		cam.rotation.y = -0.95
		cam._pitch = -0.22
		cam.get_node("SpringArm3D").rotation.x = -0.22
	await _wait_frames(4)
	player._on_camera_yaw_changed(0.0)
	Input.action_press(&"move_forward")
	player.call(&"_try_roll")
	await _wait_physics(15)
	Input.action_release(&"move_forward")
	await _wait_frames(2)
	_save("p1b_roll")
	await _wait_physics(25)


func _shot_p1b_ragdoll() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Node3D
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = boss.global_position + Vector3(0.0, 0.0, 2.5)
	_aim_player_and_camera(player, boss.global_position + Vector3(0.0, 0.8, 0.0), 4.2)
	var cam := player.get_node_or_null("CameraRig") as CameraRig
	if cam:
		cam._yaw = -0.75
		cam._pitch = -0.35
	await _wait_frames(4)
	player.call(&"apply_hit", 30.0, Vector3(0.8, 3.2, 7.5), boss)
	await _wait_physics(44)
	await _wait_frames(2)
	_save("p1b_ragdoll")
	await _wait_physics(22)
	await _wait_frames(2)
	_save("p1b_getup")


func _shot_p1b_steps() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	if not is_instance_valid(player):
		return
	# Bậc thềm phía +Z ở center (0, 0, -6) + (0, 0, 23.5) = z ~ 17.5
	player.global_position = Vector3(0.0, 0.0, 16.5)
	_aim_player_and_camera(player, Vector3(0.0, 0.5, 22.0), 4.6)
	await _wait_frames(4)
	Input.action_press(&"move_forward")
	await _wait_physics(32)
	Input.action_release(&"move_forward")
	await _wait_frames(2)
	_save("p1b_steps")


func _shot_p1b_hitstop() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = boss.global_position + Vector3(0.0, 0.0, 2.0)
	_aim_player_and_camera(player, boss.global_position + Vector3(0.0, 1.3, 0.0), 5.0)
	await _wait_frames(4)
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	var hitbox := player.get_node_or_null("Body/Hitbox") as Hitbox
	var hurtbox := boss.get_node_or_null("Hurtbox") as Hurtbox
	if combat and hitbox and hurtbox:
		hitbox.damage = 32.0
		combat.attacked.emit()
		hurtbox.hit(32.0, Vector3.ZERO, player)
		hitbox.hit_landed.emit(hurtbox)
	await _wait_physics(2)
	await _wait_frames(1)
	_save("p1b_hitstop")


func _run_p1c() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots P1C renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)
	if director:
		director.set_boss_ai_enabled(false)
	await _shot_p1c_spell()
	await _shot_p1c_flight()
	await _shot_p1c_attack()
	await _shot_p1c_ragdoll()
	get_tree().quit(0)


func _frame_player_front(player: Node3D, yaw_offset: float = 2.55, pitch: float = -0.12, zoom: float = 2.5) -> void:
	var body := player.get_node_or_null("Body") as Node3D
	var body_yaw := body.rotation.y if body else 0.0
	var cam := player.get_node_or_null("CameraRig") as CameraRig
	if cam:
		cam._yaw = body_yaw + yaw_offset
		cam._pitch = pitch
		cam._zoom_length = zoom
		cam.rotation.y = cam._yaw
		cam.get_node("SpringArm3D").rotation.x = cam._pitch


func _shot_p1c_spell() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	if not is_instance_valid(player):
		return
	player.global_position = Vector3(0.0, 0.0, 4.0)
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.rotation.y = 0.0
	_frame_player_front(player, 2.55, -0.12, 2.5)
	var anim := player.get_node_or_null("Animator")
	if anim:
		anim.on_spell_phase(SpellCaster.Phase.CAST, 1)
		await _wait_physics(16)
		anim.on_spell_phase(SpellCaster.Phase.CHARGE, 2)
		await _wait_physics(10)
	await _wait_frames(3)
	_save("p1c_spell_cast")
	if anim:
		anim.on_spell_phase(SpellCaster.Phase.IDLE, 0)
	await _wait_physics(12)


func _shot_p1c_flight() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	if not is_instance_valid(player):
		return
	var flight := player.get_node_or_null("Flight") as FlightController
	if flight:
		flight.start(3)
	player.global_position = Vector3(0.0, 4.5, 4.0)
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.rotation.y = 0.0
	for _i in 18:
		player.velocity = Vector3(0.0, 7.5, -2.0)
		await get_tree().physics_frame
	_frame_player_front(player, 2.35, -0.18, 2.6)
	await _wait_frames(2)
	_save("p1c_flight_up")
	if flight:
		flight.stop(FlightController.Reason.TOGGLED)
	await _wait_physics(6)


func _shot_p1c_attack() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	if not is_instance_valid(player):
		return
	player.global_position = Vector3(0.0, 0.0, 4.0)
	var body := player.get_node_or_null("Body") as Node3D
	if body:
		body.rotation.y = 0.0
	_frame_player_front(player, 2.45, -0.10, 2.4)
	var anim := player.get_node_or_null("Animator")
	if anim:
		anim.on_attacked()
	await _wait_physics(9)
	await _wait_frames(2)
	_save("p1c_attack")
	await _wait_physics(14)


func _shot_p1c_ragdoll() -> void:
	if director == null:
		return
	director.reset_encounter()
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Node3D
	if not is_instance_valid(player) or not is_instance_valid(boss):
		return
	player.global_position = boss.global_position + Vector3(0.0, 0.0, 2.5)
	_frame_player_front(player, 2.35, -0.35, 3.2)
	await _wait_frames(4)
	player.call(&"apply_hit", 30.0, Vector3(1.2, 3.0, 6.5), boss)
	await _wait_physics(40)
	await _wait_frames(2)
	_save("p1c_ragdoll")
