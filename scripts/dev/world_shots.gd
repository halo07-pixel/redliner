class_name WorldShots
extends Node
## Tự động chụp screenshot các trạng thái khi chạy `scenes/world.tscn -- auto_shots`
## với biến môi trường `SHOT=<thu_muc_anh>`.

const NOVA_BURN_SHOT_FRAMES := 50
const SLASH_CLOSE_ZOOM := 3.4
const BLACK_HOLE_SHOT_ZOOM := 4.2
const BLACK_HOLE_SHOT_DISTANCE := 7.0
const BLACK_HOLE_SHOT_YAW_OFFSET := 0.75
const BLACK_HOLE_SHOT_AIM_DISTANCE := 8.0
const BLACK_HOLE_SHOT_FRAMES := 40
const SLASH_CLOSE_FRAMES := 5

@export var director: ArenaDirector
@export var sandbox_panel: SandboxPanel
@export var damage_numbers: DamageNumbers
@export var themes: Array[ArenaTheme] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "rune_pillar_shots" in args:
		call_deferred(&"_run_rune_pillar")
		return
	if "stage_impact_physics_2" in args:
		call_deferred(&"_run_impact_physics_2")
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
	await _shot_void_singularity()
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
	await _wait_physics(NOVA_BURN_SHOT_FRAMES)
	_save("m2b_fire_nova_burn")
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
	await _wait_frames(2)
	_aim_player_and_camera(player, player.global_position + Vector3(0.0, 1.2, -3.0), SLASH_CLOSE_ZOOM)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"crescent_slash"), 3, yaw, 0.0)
	await _wait_physics(SLASH_CLOSE_FRAMES)
	await _wait_frames(2)
	_save("m2b_crescent_slash_close")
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


func _shot_void_singularity() -> void:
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
	if not is_instance_valid(player) or not is_instance_valid(boss) or arsenal == null or book == null:
		return
	player.global_position = boss.global_position + Vector3(1.8, 0.0, BLACK_HOLE_SHOT_DISTANCE)
	# Ngắm lệch khỏi Boss để hố đen nằm trong khoảng trống, không bị thân Boss che.
	var yaw := _yaw_to(player, boss) + BLACK_HOLE_SHOT_YAW_OFFSET
	var ahead := player.global_position + Vector3(-sin(yaw), 0.0, -cos(yaw)) * BLACK_HOLE_SHOT_AIM_DISTANCE
	_aim_player_and_camera(player, ahead + Vector3.UP * 0.6, BLACK_HOLE_SHOT_ZOOM)
	await _wait_frames(4)
	arsenal.execute(book.skill_for(&"void_singularity"), 3, yaw, 0.0)
	await _wait_physics(BLACK_HOLE_SHOT_FRAMES)
	await _wait_frames(2)
	_save("m2b_void_singularity")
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


func _run_impact_physics_2() -> void:
	var shot_dir := OS.get_environment("SHOT")
	print("WorldShots ImpactPhysics2 renderer=", RenderingServer.get_current_rendering_method(), " dir=", shot_dir)
	await _wait_frames(8)
	if director:
		director.set_boss_ai_enabled(false)
	await _shot_d2_kinetic_grasp_throw()
	await _shot_d2_air_plunge_and_riposte()
	await _shot_d2_slash_angle_cleave()
	get_tree().quit(0)


func _shot_d2_kinetic_grasp_throw() -> void:
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player as Node3D
	var boss := director.boss as Boss
	var kinetic := player.get_node("KineticGrasp") as KineticGrasp
	player.global_position = Vector3(0.0, 0.0, -1.5)
	boss.global_position = Vector3(0.0, 0.0, -11.0)
	_aim_player_and_camera(player, boss.get_lock_point(), 6.8)
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.32, 0.34, 0.40)
	stone_mat.roughness = 0.86
	stone_mat.metallic = 0.05
	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.38, 0.44, 0.54)
	rim_mat.emission_enabled = true
	rim_mat.emission = Color(0.25, 0.72, 1.0)
	rim_mat.emission_energy_multiplier = 0.65
	rim_mat.roughness = 0.78
	var world_root := director.get_parent()
	for i in 3:
		var rock := PhysicsDebris.new()
		rock.configure_shape(Vector3(0.72, 0.62, 0.72), stone_mat, 14.0, false)
		world_root.add_child(rock)
		rock.global_position = player.global_position + Vector3(float(i - 1) * 1.6, 0.4, -2.0)
	await _wait_frames(3)
	kinetic.try_grasp_or_launch()
	await _wait_physics(16)
	var extra_thrown := PhysicsDebris.new()
	extra_thrown.configure_shape(Vector3(0.85, 0.72, 0.85), rim_mat, 16.0, false)
	world_root.add_child(extra_thrown)
	extra_thrown.global_position = player.global_position + Vector3(0.45, 1.75, -3.6)
	extra_thrown.arm_projectile(32.0, 28.0, player, 2.5)
	extra_thrown.linear_velocity = Vector3(-0.4, 0.8, -28.0)
	if director.impact_burst:
		director.impact_burst.spawn_shock_disc(player.global_position + Vector3(0.0, 1.8, -1.2), Vector3.UP, 2.2, Color(0.45, 0.9, 1.0))
	await _wait_frames(3)
	_save("d2_kinetic_grasp_throw")
	kinetic.clear_held()


func _shot_d2_air_plunge_and_riposte() -> void:
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player as CharacterBody3D
	var boss := director.boss as Boss
	var combat := player.get_node("Combat") as PlayerCombat
	var barrier := player.get_node("Barrier") as Barrier
	player.global_position = Vector3(0.0, 5.2, -6.5)
	boss.global_position = Vector3(0.0, 0.0, -10.5)
	_aim_player_and_camera(player, boss.get_lock_point(), 6.8)
	await _wait_frames(3)
	combat.try_air_plunge()
	await _wait_physics(22)
	if barrier:
		barrier.raise(3, true)
		barrier.notify_parried_projectile(boss, 35.0)
		combat.try_attack()
	if director.impact_frame:
		director.impact_frame.clear_active()
	await _wait_frames(3)
	_save("d2_air_plunge_and_riposte")


func _shot_d2_slash_angle_cleave() -> void:
	director.select_boss(0, true)
	await _wait_frames(8)
	var player := director.player as Node3D
	var caster := player.get_node("Spell") as SpellCaster
	var arsenal := player.get_node("ElementalArsenal") as ElementalArsenal
	var book := player.get_node("SpellBook") as SpellBook
	var props := get_tree().get_nodes_in_group(&"destructible_prop")
	if not props.is_empty() and props[0] is DestructibleProp:
		var prop := props[0] as DestructibleProp
		player.global_position = prop.global_position + Vector3(0.0, 0.0, 5.8)
		_aim_player_and_camera(player, prop.global_position + Vector3(0.0, 2.4, 0.0), 6.2)
		caster.select_slot(4)
		caster.rotate_spell_mode(1)
		await _wait_frames(4)
		arsenal.execute(book.skill_for(&"crescent_slash"), 2, _yaw_to(player, prop), 0.0, caster.slash_angle_deg, false)
		await _wait_physics(9)
		if director.impact_frame:
			director.impact_frame.clear_active()
		await _wait_frames(2)
	_save("d2_slash_angle_cleave")
	caster.select_slot(-1)


# --- Tạo hình đại trụ RUNE_PILLAR (feature/map1-rune-pillar): `-- rune_pillar_shots` + SHOT=<thu_muc_anh> ---
func _run_rune_pillar() -> void:
	print("WorldShots RunePillar renderer=", RenderingServer.get_current_rendering_method(), " dir=", OS.get_environment("SHOT"))
	await _wait_frames(8)
	if director == null:
		get_tree().quit(1)
		return
	director.set_boss_ai_enabled(false)
	director.select_boss(0, true)
	await _wait_frames(8)

	var ring := TwilightRuinsLayout.TWILIGHT_PILLAR_RING_RADIUS
	var east := _rune_pillar_near(Vector3(ring, 0.0, 0.0))
	var west := _rune_pillar_near(Vector3(-ring, 0.0, 0.0))
	if east == null or west == null:
		get_tree().quit(1)
		return
	var pos := east.global_position
	var inward := -Vector3(pos.x, 0.0, pos.z).normalized()
	var side := Vector3.UP.cross(inward)
	var up := Vector3.UP

	await _rune_pillar_cam_shot("rp_ring_overview", Vector3(0.0, 22.0, 42.0), Vector3(0.0, 2.0, -8.0))
	await _rune_pillar_cam_shot("rp_close_front", pos + inward * 6.5 + up * 2.4 + side * 1.5, pos + up * 3.4)
	await _rune_pillar_cam_shot("rp_low_angle", pos + inward * 3.8 + up * 0.5 + side * 1.2, pos + up * 6.2)

	east.apply_impact(14.0, pos + inward * 3.0 + up * 2.2, 9.0, Color(1.0, 0.55, 0.2))
	east.apply_impact(14.0, pos + inward * 3.0 + up * 4.4, 9.0, Color(1.0, 0.55, 0.2))
	await _wait_physics(8)
	await _rune_pillar_cam_shot("rp_chipped", pos + inward * 6.5 + up * 2.4 + side * 1.5, pos + up * 3.4)

	east.cleave(pos + up * 3.2, inward)
	await _wait_physics(14)
	await _rune_pillar_cam_shot("rp_cleave", pos + inward * 9.0 + up * 4.5 + side * 2.0, pos + up * 2.5)

	west.shatter(west.global_position + Vector3(0.0, 1.0, 1.5), 11.0)
	await _wait_physics(10)
	var wpos := west.global_position
	var w_in := -Vector3(wpos.x, 0.0, wpos.z).normalized()
	await _rune_pillar_cam_shot("rp_shatter", wpos + w_in * 9.0 + up * 4.5, wpos + up * 2.0)

	director.select_boss(2, true)
	await _wait_frames(8)
	var m3 := _rune_pillar_near(Vector3(cos(deg_to_rad(32.0)) * 14.8, 0.0, sin(deg_to_rad(32.0)) * 14.8))
	if m3 != null:
		var mp := m3.global_position
		var m_in := -Vector3(mp.x, 0.0, mp.z).normalized()
		await _rune_pillar_cam_shot("rp_map3_pillar", mp + m_in * 6.0 + up * 2.2 + Vector3.UP.cross(m_in) * 1.4, mp + up * 3.2)
	get_tree().quit(0)


func _rune_pillar_near(at: Vector3) -> DestructibleProp:
	var best: DestructibleProp = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(&"destructible_prop"):
		var dp := n as DestructibleProp
		if dp == null or dp.visual_kind != DestructibleProp.VisualKind.RUNE_PILLAR:
			continue
		var d := dp.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = dp
	return best


func _rune_pillar_cam_shot(shot_name: String, cam_pos: Vector3, look_at_pt: Vector3) -> void:
	var player := director.player
	var rig := player.get_node_or_null("CameraRig") as CameraRig
	var old_cam := rig.camera_node() if rig else null
	var free_cam := Camera3D.new()
	get_tree().current_scene.add_child(free_cam)
	free_cam.global_position = cam_pos
	free_cam.look_at(look_at_pt, Vector3.UP)
	free_cam.make_current()
	await _wait_frames(4)
	_save(shot_name)
	if old_cam:
		old_cam.make_current()
	free_cam.queue_free()
