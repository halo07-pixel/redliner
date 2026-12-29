class_name ArenaDirector
extends Node
## Điều phối trận đấu (Boss Rush / Sandbox): trạng thái READY/FIGHTING/VICTORY/DEFEAT,
## đếm thời gian + sát thương, reset trận sạch, đóng băng AI Boss, đổi ArenaTheme và mở phép.

enum Mode { SANDBOX, BOSS_RUSH, RAID }
enum MatchState { READY, FIGHTING, VICTORY, DEFEAT }

signal mode_changed(mode: int)
signal state_changed(state: int)
signal stats_updated(elapsed_time: float, damage_dealt: float)
signal boss_replaced(new_boss: Boss)
signal boss_changed(index: int, profile: BossProfile)
signal dummy_toggled(enabled: bool)

## Hỗn Chiến: cả 3 Boss cùng lúc, mỗi con còn RAID_HEALTH_SCALE máu.
const RAID_HEALTH_SCALE := 0.6
## Sân Hỗn Chiến r = 75 m: hai đầu sân cách nhau tới 150 m, Boss không được bỏ cuộc giữa chừng.
const RAID_THEME: ArenaTheme = preload("res://data/world/raid_field.tres")
const RAID_LOSE_RADIUS := 170.0
## Chỗ đứng đầu trận so với tâm sân; người chơi ở tâm.
const RAID_SPAWNS: Array[Vector3] = [Vector3(0.0, 0.1, -15.0), Vector3(-14.0, 0.1, -6.0), Vector3(14.0, 0.1, -6.0)]
const RAID_BAR_SPACING := 46.0
const VOID_PROFILE: BossProfile = preload("res://data/boss/profiles/void.tres")
const VOID_SPAWN_MIN_DIST := 12.0  ## Boss hợp thể không hiện sát người chơi

@export var player: Node3D
@export var boss: Boss
@export var boss_scene: PackedScene = preload("res://scenes/enemy/boss.tscn")
@export var boss_profiles: Array[BossProfile] = []
@export var training_dummy_scene: PackedScene = preload("res://scenes/enemy/training_dummy.tscn")
@export var arena_builder: ArenaBuilder
@export var lighting_rig: LightingRig
@export var ambient_music: AmbientMusic
@export var boss_audio: BossAudio
@export var boss_fx: BossFX
@export var boss_bar: BossBar
@export var boss_surface: SurfacePolish
@export var cinematic_camera: CinematicCamera
@export var damage_numbers: DamageNumbers
@export var impact_frame: ImpactFrameOverlay
@export var impact_burst: ImpactBurstFx
@export var ground_physics: GroundPhysicsFx

var mode: Mode = Mode.BOSS_RUSH
var state: MatchState = MatchState.READY
var elapsed_time: float = 0.0
var damage_dealt: float = 0.0
var boss_ai_enabled: bool = true
var current_boss_index: int = 0
var dummy_enabled: bool = false
var _theme_before_raid: ArenaTheme
var squad: BossSquad  ## khác null khi đang Hỗn Chiến; `boss` là thành viên đầu
var fusion := FusionSequence.new()  ## chuỗi hợp thể khi cả 3 Boss Hỗn Chiến đã gục

var void_phase := false  ## đã hợp thể, đang đấu Hư Không Khôi
var _raid_extras: Array[Node] = []  ## Boss phụ, FX, âm thanh, thanh máu của chúng
var _player_spawn: Transform3D
var _boss_spawn: Transform3D
var _boss_parent: Node
var _player_health: Health
var _bound_boss: Boss
var _dummy: TrainingDummy


func _ready() -> void:
	fusion.name = "FusionSequence"
	add_child(fusion)
	fusion.finished.connect(_on_fusion_finished)
	_resolve_fx_refs()
	if player:
		_player_spawn = player.global_transform
		_player_health = player.get_node_or_null("Health") as Health
		if _player_health:
			_player_health.died.connect(_on_player_died)
		_bind_player_fx_signals()
	if arena_builder:
		if not arena_builder.prop_spawned.is_connected(_bind_prop):
			arena_builder.prop_spawned.connect(_bind_prop)
		for node in get_tree().get_nodes_in_group(&"destructible_prop"):
			if node is DestructibleProp:
				_bind_prop(node as DestructibleProp)
	if boss:
		_boss_spawn = boss.global_transform
		_boss_parent = boss.get_parent()
		if not boss_profiles.is_empty():
			current_boss_index = clampi(current_boss_index, 0, boss_profiles.size() - 1)
			var prof := current_profile()
			if prof:
				boss.apply_profile(prof)
				_rebind_world_listeners(boss)
		_bind_boss(boss)


func _process(delta: float) -> void:
	if state == MatchState.FIGHTING and not fusion.running:
		elapsed_time += delta


func set_mode(new_mode: Mode) -> void:
	if mode == new_mode:
		return
	var raid_changed := mode == Mode.RAID or new_mode == Mode.RAID
	mode = new_mode
	mode_changed.emit(mode)
	if raid_changed:
		if mode == Mode.RAID:
			if arena_builder:
				_theme_before_raid = arena_builder.theme
			select_boss(0)
		else:
			_leave_raid_theme()
			reset_encounter()


func set_boss_ai_enabled(enabled: bool) -> void:
	boss_ai_enabled = enabled
	for b in active_bosses():
		b.set_ai_enabled(enabled)


## Mọi Boss của trận hiện tại (1 con, hoặc cả đội khi Hỗn Chiến).
func active_bosses() -> Array[Boss]:
	if squad:
		return squad.present()
	var solo: Array[Boss] = []
	if is_instance_valid(boss):
		solo.append(boss)
	return solo


func heal_player_and_reset_cooldowns() -> void:
	if player == null:
		return
	var health := player.get_node_or_null("Health") as Health
	if health:
		health.reset()
	var mana := player.get_node_or_null("Mana") as Mana
	if mana:
		mana.refund(mana.max_mana)
	var stamina := player.get_node_or_null("Stamina") as Stamina
	if stamina:
		stamina.current = stamina.max_stamina
		stamina.changed.emit(stamina.current, stamina.max_stamina)
	var caster := player.get_node_or_null("Spell") as SpellCaster
	if caster:
		caster.cancel()
		caster.reset_cooldowns()
	var ward := player.get_node_or_null("Ward") as WardCaster
	if ward:
		ward.reset_cooldown()
	var barrier := player.get_node_or_null("Barrier") as Barrier
	if barrier and barrier.is_up():
		barrier.model = null
		barrier.expired.emit()
		if ward:
			ward.reset_cooldown()


func unlock_all_spells() -> void:
	if player == null:
		return
	var book := player.get_node_or_null("SpellBook") as SpellBook
	var bar := player.get_node_or_null("SkillBar") as SkillBar
	if book == null:
		return
	for skill in book.catalog:
		if skill == null:
			continue
		book.learn(skill.id)
		if bar:
			var already_assigned := false
			for s in SkillBar.SLOT_COUNT:
				if bar.id_at(s) == skill.id:
					already_assigned = true
					break
			if not already_assigned:
				for s in SkillBar.SLOT_COUNT:
					if bar.id_at(s) == &"":
						bar.assign(s, skill.id)
						break


func apply_theme(theme: ArenaTheme) -> void:
	if theme == null:
		return
	# Trả màu gốc trước, không thì màu đã lưu sẽ đè lên theme mới.
	fusion.skip()
	fusion.cancel()
	if arena_builder:
		arena_builder.apply_theme(theme)
	if lighting_rig:
		lighting_rig.apply_theme(theme)


func reset_encounter() -> void:
	fusion.cancel()
	void_phase = false
	_set_player_invulnerable(false)
	if player:
		var respawner := player.get_node_or_null("Respawner") as Respawner
		if respawner:
			respawner.cancel_pending()
		heal_player_and_reset_cooldowns()
		var elemental := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
		if elemental:
			elemental.clear_active()
		var barrier := player.get_node_or_null("Barrier") as Barrier
		if barrier:
			barrier.clear()
		var kinetic := player.get_node_or_null("KineticGrasp") as KineticGrasp
		if kinetic:
			kinetic.clear_held()
		var rage := player.get_node_or_null("Rage") as Rage
		if rage:
			rage.reset()
		if player.has_method(&"reset_to_spawn"):
			player.call(&"reset_to_spawn", _player_spawn)
		var lock_on := player.get_node_or_null("LockOn") as LockOn
		if lock_on and lock_on.target != null:
			lock_on.toggle()
	if impact_frame:
		impact_frame.clear_active()
	if impact_burst:
		impact_burst.clear_active()
	if ground_physics:
		ground_physics.clear_active()
	for debris in get_tree().get_nodes_in_group(&"physics_debris"):
		if is_instance_valid(debris):
			debris.queue_free()
	_clear_attacks()
	if is_instance_valid(_dummy):
		_dummy.reset_stats()
	_restore_destructibles_if_needed()
	_clear_raid()
	_respawn_boss()
	if mode == Mode.RAID:
		_spawn_raid()
	if ambient_music:
		ambient_music.set_mode(&"idle", 0.5)
	elapsed_time = 0.0
	damage_dealt = 0.0
	state = MatchState.READY
	stats_updated.emit(elapsed_time, damage_dealt)
	state_changed.emit(state)


func _restore_destructibles_if_needed() -> void:
	if arena_builder == null or not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"destructible_prop"):
		if node is DestructibleProp:
			var prop := node as DestructibleProp
			var hurt := prop.health != null and prop.health.current < prop.health.max_health
			if not prop.is_intact() or hurt:
				arena_builder.apply_theme(arena_builder.theme)
				return


func current_profile() -> BossProfile:
	if current_boss_index >= 0 and current_boss_index < boss_profiles.size():
		return boss_profiles[current_boss_index]
	return null


func select_boss(index: int, apply_preferred_theme: bool = true) -> void:
	if boss_profiles.is_empty():
		return
	if mode == Mode.RAID and index != 0:
		mode = Mode.BOSS_RUSH  # chọn riêng một Boss thì thoát Hỗn Chiến
		mode_changed.emit(mode)
		_leave_raid_theme()
	current_boss_index = clampi(index, 0, boss_profiles.size() - 1)
	var prof := current_profile()
	if mode == Mode.RAID:
		apply_theme(RAID_THEME)
	elif apply_preferred_theme and prof and prof.preferred_theme:
		apply_theme(prof.preferred_theme)
	reset_encounter()
	boss_changed.emit(current_boss_index, prof)


func _leave_raid_theme() -> void:
	if _theme_before_raid:
		apply_theme(_theme_before_raid)
		_theme_before_raid = null


func has_next_boss() -> bool:
	return current_boss_index + 1 < boss_profiles.size()


func advance_next_boss() -> bool:
	if not has_next_boss():
		return false
	select_boss(current_boss_index + 1, true)
	return true


func set_dummy_enabled(enabled: bool) -> void:
	dummy_enabled = enabled
	if enabled:
		if not is_instance_valid(_dummy) and training_dummy_scene:
			var parent := _boss_parent if _boss_parent else get_parent()
			if parent:
				_dummy = training_dummy_scene.instantiate() as TrainingDummy
				_dummy.name = "TrainingDummy"
				parent.add_child(_dummy)
				var spawn_pos := _player_spawn.origin + Vector3(6.5, 0.0, -4.5)
				_dummy.global_position = spawn_pos
				if is_instance_valid(player):
					_dummy.look_at(Vector3(player.global_position.x, spawn_pos.y, player.global_position.z), Vector3.UP)
					_dummy.rotate_y(PI)
				if damage_numbers:
					damage_numbers.bind_dummy(_dummy)
	else:
		if damage_numbers:
			damage_numbers.bind_dummy(null)
		if is_instance_valid(_dummy):
			if player:
				var lock_on := player.get_node_or_null("LockOn") as LockOn
				if lock_on and lock_on.target == _dummy:
					lock_on.toggle()
			var old_parent := _dummy.get_parent()
			if old_parent:
				old_parent.remove_child(_dummy)
			_dummy.queue_free()
			_dummy = null
	dummy_toggled.emit(dummy_enabled)


func get_dummy() -> TrainingDummy:
	return _dummy if is_instance_valid(_dummy) else null


## Đấu lại: đã hợp thể mà gục thì làm lại từ Hư Không Khôi, còn lại như reset thường.
func retry() -> void:
	var from_void := void_phase and state == MatchState.DEFEAT
	reset_encounter()
	if from_void:
		fusion.tint_now(_capture_void_shift())
		_start_void_boss()


func _start_void_boss() -> void:
	_clear_raid()  # xác, Boss phụ và thanh máu của đội
	void_phase = true
	_respawn_boss(VOID_PROFILE)
	boss.global_position = _void_spawn()
	boss.lose_radius = RAID_LOSE_RADIUS
	boss.add_child(VoidTraits.new())


## Tâm sân; người chơi đứng gần tâm thì lùi Boss ra phía bên kia.
func _void_spawn() -> Vector3:
	var at := arena_builder.center if arena_builder else Vector3.ZERO
	at.y = RAID_SPAWNS[0].y
	if not player:
		return at
	var away := at - player.global_position
	away.y = 0.0
	if away.length() >= VOID_SPAWN_MIN_DIST:
		return at
	var dir := away.normalized() if away.length() > 0.5 else Vector3.FORWARD
	return Vector3(player.global_position.x, at.y, player.global_position.z) + dir * VOID_SPAWN_MIN_DIST


func _capture_void_shift() -> VoidShift:
	var shift := VoidShift.new()
	shift.capture(lighting_rig, arena_builder)
	return shift


func _respawn_boss(profile_override: BossProfile = null) -> void:
	if _boss_parent == null and get_parent():
		_boss_parent = get_parent()
	if is_instance_valid(boss):
		_disconnect_boss(boss)
		var old_parent := boss.get_parent()
		if old_parent:
			old_parent.remove_child(boss)
		boss.queue_free()
		boss = null
	if boss_scene == null or _boss_parent == null:
		return
	var fresh := boss_scene.instantiate() as Boss
	fresh.name = "Boss"
	_boss_parent.add_child(fresh)
	fresh.global_transform = _boss_spawn
	var prof := profile_override if profile_override else current_profile()
	if prof:
		fresh.apply_profile(prof)
	fresh.set_ai_enabled(boss_ai_enabled)
	boss = fresh
	_bind_boss(fresh)
	_rebind_world_listeners(fresh)
	boss_replaced.emit(fresh)


## `boss` (vừa respawn) làm con đầu; các hồ sơ còn lại thành Boss phụ có FX, âm thanh, thanh máu riêng.
func _spawn_raid() -> void:
	if not is_instance_valid(boss) or boss_profiles.size() < 2:
		return
	squad = BossSquad.new()
	_join_raid(boss, 0)
	for i in range(1, mini(boss_profiles.size(), RAID_SPAWNS.size())):
		var extra := boss_scene.instantiate() as Boss
		extra.name = "RaidBoss%d" % i
		_boss_parent.add_child(extra)
		extra.apply_profile(boss_profiles[i])
		extra.set_ai_enabled(boss_ai_enabled)
		_raid_extras.append(extra)
		_join_raid(extra, i)
		_bind_raid_listeners(extra, i)


func _join_raid(member: Boss, index: int) -> void:
	squad.join(member)
	member.keep_corpse = true
	member.global_position = RAID_SPAWNS[index]
	member.lose_radius = RAID_LOSE_RADIUS
	member.health.max_health *= RAID_HEALTH_SCALE
	member.health.reset()
	if not member.engaged.is_connected(_on_boss_engaged):
		member.engaged.connect(_on_boss_engaged)
		member.health.damaged.connect(_on_boss_damaged)
	if not member.defeated.is_connected(_on_boss_defeated):
		member.defeated.connect(_on_boss_defeated)


func _bind_raid_listeners(extra: Boss, index: int) -> void:
	var fx := BossFX.new()
	add_child(fx)
	fx.bind_boss(extra)
	var audio := BossAudio.new()
	add_child(audio)
	audio.bind_boss(extra)
	_raid_extras.append_array([fx, audio])
	extra.defeated.connect(_on_boss_defeated_fx.bind(extra))
	if cinematic_camera:
		cinematic_camera.watch_defeat(extra)
	if boss_surface:
		boss_surface.polish_model(extra.model)
	if boss_bar:
		var bar := BossBar.new()
		boss_bar.get_parent().add_child(bar)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			bar.set_anchor(side, boss_bar.get_anchor(side))
			var shift := RAID_BAR_SPACING * index if side == SIDE_TOP or side == SIDE_BOTTOM else 0.0
			bar.set_offset(side, boss_bar.get_offset(side) + shift)
		bar.bind_boss(extra)
		_raid_extras.append(bar)
	if player:
		var motion_fx := player.get_node_or_null("MotionFx") as MotionFx
		if motion_fx:
			extra.ground_impact.connect(motion_fx.on_ground_impact)
			extra.health.damaged.connect(motion_fx.on_boss_damaged)


func _clear_raid() -> void:
	for node in _raid_extras:
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.queue_free()
	_raid_extras.clear()
	squad = null


## Nhạc đang theo một Boss; nó chết mà đội còn thì chuyển sang con còn sống.
func _retarget_music() -> void:
	if squad == null or ambient_music == null:
		return
	var alive := squad.living()
	if not alive.is_empty():
		ambient_music.bind_boss(alive[0])
		ambient_music.set_mode(&"combat")


func _rebind_world_listeners(fresh: Boss) -> void:
	if boss_surface:
		boss_surface.polish_model(fresh.model)
	if lighting_rig:
		lighting_rig.bind_boss(fresh)
	if cinematic_camera:
		cinematic_camera.bind_boss(fresh)
	if boss_fx:
		boss_fx.bind_boss(fresh)
	if boss_bar:
		boss_bar.bind_boss(fresh)
	if boss_audio:
		boss_audio.bind_boss(fresh)
	if ambient_music:
		ambient_music.bind_boss(fresh)
	if damage_numbers:
		damage_numbers.bind_boss(fresh)
	if player:
		var motion_fx := player.get_node_or_null("MotionFx") as MotionFx
		if motion_fx:
			if not fresh.ground_impact.is_connected(motion_fx.on_ground_impact):
				fresh.ground_impact.connect(motion_fx.on_ground_impact)
			if fresh.health and not fresh.health.damaged.is_connected(motion_fx.on_boss_damaged):
				fresh.health.damaged.connect(motion_fx.on_boss_damaged)
	_bind_boss_fx_signals(fresh)


func _bind_boss(target_boss: Boss) -> void:
	if is_instance_valid(_bound_boss):
		_disconnect_boss(_bound_boss)
	_bound_boss = target_boss
	if not is_instance_valid(_bound_boss):
		return
	if not _bound_boss.engaged.is_connected(_on_boss_engaged):
		_bound_boss.engaged.connect(_on_boss_engaged)
	if not _bound_boss.defeated.is_connected(_on_boss_defeated):
		_bound_boss.defeated.connect(_on_boss_defeated)
	if _bound_boss.health and not _bound_boss.health.damaged.is_connected(_on_boss_damaged):
		_bound_boss.health.damaged.connect(_on_boss_damaged)
	_bind_boss_fx_signals(_bound_boss)


func _resolve_fx_refs() -> void:
	var parent := get_parent()
	if parent == null:
		return
	if impact_frame == null:
		impact_frame = parent.get_node_or_null("ImpactFrameOverlay") as ImpactFrameOverlay
	if impact_burst == null:
		impact_burst = parent.get_node_or_null("ImpactBurstFx") as ImpactBurstFx
	if ground_physics == null:
		ground_physics = parent.get_node_or_null("GroundPhysicsFx") as GroundPhysicsFx


func _bind_player_fx_signals() -> void:
	if player == null:
		return
	var barrier := player.get_node_or_null("Barrier") as Barrier
	if barrier and not barrier.parried.is_connected(_on_player_parried):
		barrier.parried.connect(_on_player_parried)
	var caster := player.get_node_or_null("Spell") as SpellCaster
	if caster:
		if not caster.released.is_connected(_on_spell_released):
			caster.released.connect(_on_spell_released)
		if caster.has_signal(&"clash_triggered") and not caster.is_connected(&"clash_triggered", _on_spell_clash):
			caster.connect(&"clash_triggered", _on_spell_clash)
		if caster.has_signal(&"riposte_cast") and not caster.is_connected(&"riposte_cast", _on_spell_riposte_cast):
			caster.connect(&"riposte_cast", _on_spell_riposte_cast)
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	if combat:
		if not combat.heavy_smashed.is_connected(_on_combat_heavy_smashed):
			combat.heavy_smashed.connect(_on_combat_heavy_smashed)
		if not combat.riposte_landed.is_connected(_on_combat_riposte_landed):
			combat.riposte_landed.connect(_on_combat_riposte_landed)
		if combat.has_signal(&"greatsword_charge_progress") and not combat.is_connected(&"greatsword_charge_progress", _on_greatsword_charge_progress):
			combat.connect(&"greatsword_charge_progress", _on_greatsword_charge_progress)
		if not combat.combo_attacked.is_connected(_on_combat_combo_attacked):
			combat.combo_attacked.connect(_on_combat_combo_attacked)
		if combat.has_signal(&"greatsword_wave_launched") and not combat.is_connected(&"greatsword_wave_launched", _on_greatsword_wave_launched):
			combat.connect(&"greatsword_wave_launched", _on_greatsword_wave_launched)
	var sword_guard := player.get_node_or_null("SwordGuard") as SwordGuard
	if sword_guard:
		if not sword_guard.parried.is_connected(_on_sword_parried):
			sword_guard.parried.connect(_on_sword_parried)
	var gs_skills := player.get_node_or_null("GreatswordSkills") as GreatswordSkills
	if gs_skills:
		if gs_skills.has_signal(&"black_asta_activated") and not gs_skills.is_connected(&"black_asta_activated", _on_black_asta_activated):
			gs_skills.connect(&"black_asta_activated", _on_black_asta_activated)
		if gs_skills.has_signal(&"black_asta_changed") and not gs_skills.is_connected(&"black_asta_changed", _on_black_asta_changed):
			gs_skills.connect(&"black_asta_changed", _on_black_asta_changed)
		if not gs_skills.skill_used.is_connected(_on_greatsword_skill_used):
			gs_skills.skill_used.connect(_on_greatsword_skill_used)
	var kinetic := player.get_node_or_null("KineticGrasp") as KineticGrasp
	if kinetic:
		if not kinetic.launched.is_connected(_on_kinetic_launched):
			kinetic.launched.connect(_on_kinetic_launched)
		if not kinetic.force_pulsed.is_connected(_on_kinetic_force_pulsed):
			kinetic.force_pulsed.connect(_on_kinetic_force_pulsed)
	var arsenal := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
	if arsenal:
		if not arsenal.elemental_triggered.is_connected(_on_elemental_triggered):
			arsenal.elemental_triggered.connect(_on_elemental_triggered)
		if not arsenal.secondary_strike.is_connected(_on_secondary_strike):
			arsenal.secondary_strike.connect(_on_secondary_strike)


func _bind_boss_fx_signals(target_boss: Boss) -> void:
	if not is_instance_valid(target_boss):
		return
	if not target_boss.ground_impact.is_connected(_on_boss_ground_impact):
		target_boss.ground_impact.connect(_on_boss_ground_impact)
	if not target_boss.staggered.is_connected(_on_boss_staggered):
		target_boss.staggered.connect(_on_boss_staggered)
	if not target_boss.defeated.is_connected(_on_boss_defeated_fx):
		target_boss.defeated.connect(_on_boss_defeated_fx)


func _bind_prop(prop: DestructibleProp) -> void:
	if not is_instance_valid(prop):
		return
	if not prop.chipped.is_connected(_on_prop_chipped):
		prop.chipped.connect(_on_prop_chipped)
	if not prop.cleaved.is_connected(_on_prop_cleaved):
		prop.cleaved.connect(_on_prop_cleaved)
	if not prop.shattered.is_connected(_on_prop_shattered):
		prop.shattered.connect(_on_prop_shattered)
	if not prop.debris_slammed.is_connected(_on_prop_debris_slammed):
		prop.debris_slammed.connect(_on_prop_debris_slammed)


func _on_player_parried(src: Node, _dmg: float) -> void:
	var pos := (src as Node3D).global_position if src is Node3D else (player.global_position + Vector3.UP * 1.25)
	if impact_burst:
		impact_burst.spawn_starburst(pos, Color(1.0, 0.85, 0.35), Color(1.0, 0.98, 0.85), 2.3, int(pos.length_squared()))
		impact_burst.spawn_shock_disc(pos, Vector3.FORWARD, 2.2, Color(1.0, 0.88, 0.4))
	_trigger_impact_frame(pos, 0.048, true)


func _on_spell_released(lvl: int, yaw: float) -> void:
	if player == null:
		return
	var caster := player.get_node_or_null("Spell") as SpellCaster
	var skill := caster.active_skill if caster else null
	var length := skill.length_for(lvl) if skill else 14.0
	var width := skill.width_for(lvl) if skill else 1.8
	var tint := skill.color_main if skill else Color(0.3, 1.0, 0.7)
	var pitch := caster.aim_pitch if caster else 0.0
	var dir := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
	var start := player.global_position + Vector3.UP * 1.2 + dir * 1.2
	var end := start + dir * length
	if ground_physics:
		ground_physics.spawn_gouge_trail(start, end, width, tint, int(absf(yaw * 100.0)) + lvl)
	if lvl >= 3:
		_trigger_impact_frame(start + dir * (length * 0.35), 0.048, true)


func _on_elemental_triggered(kind: int, lvl: int, origin: Vector3, target_pos: Vector3, skill: SpellSkill) -> void:
	var tint := skill.color_main if skill else Color(1.0, 0.5, 0.2)
	var accent := skill.color_accent if skill else Color.WHITE
	match kind:
		SpellSkill.EffectKind.NOVA:
			var r := skill.length_for(lvl) if skill else 5.5
			if ground_physics:
				ground_physics.spawn_crater(origin, r * 0.72, 0.55 + 0.25 * lvl, tint, lvl * 13)
			if impact_burst:
				impact_burst.spawn_ground_smoke(origin, r * 0.7)
			if lvl >= 3:
				_trigger_impact_frame(origin + Vector3.UP * 1.0, 0.052, true)
		SpellSkill.EffectKind.STRIKE:
			var w := skill.width_for(lvl) if skill else 2.8
			if ground_physics:
				ground_physics.spawn_crater(target_pos, w * 0.9, 0.5 + 0.25 * lvl, tint, lvl * 29)
			if impact_burst:
				impact_burst.spawn_starburst(target_pos + Vector3.UP * 0.9, tint, accent, 2.0 + 0.5 * lvl, lvl * 31)
				impact_burst.spawn_ground_smoke(target_pos, w * 0.9)
			if lvl >= 3:
				_trigger_impact_frame(target_pos + Vector3.UP * 0.9, 0.052, true)
		SpellSkill.EffectKind.SLASH:
			if impact_burst:
				impact_burst.spawn_starburst(origin, tint, accent, 1.45, lvl * 7)
		SpellSkill.EffectKind.BLACK_HOLE:
			if impact_burst:
				impact_burst.spawn_shock_disc(target_pos, Vector3.UP, 3.2, tint)


func _on_secondary_strike(_origin: Vector3, target_pos: Vector3, radius: float, skill: SpellSkill) -> void:
	var tint := skill.color_main if skill else Color(0.6, 0.35, 1.0)
	var accent := skill.color_accent if skill else Color.WHITE
	if ground_physics:
		ground_physics.spawn_crater(target_pos, maxf(radius * 0.7, 2.2), 0.75, tint, int(absf(target_pos.x * 17.0)) + 5)
	if impact_burst:
		impact_burst.spawn_starburst(target_pos + Vector3.UP * 0.6, tint, accent, clampf(radius * 0.45, 1.6, 3.4), 77)
		impact_burst.spawn_ground_smoke(target_pos, radius * 0.6)
	if skill and skill.effect_kind == SpellSkill.EffectKind.BLACK_HOLE:
		_trigger_impact_frame(target_pos, 0.058, true)


func _on_boss_ground_impact(at: Vector3, strength: float) -> void:
	if ground_physics and strength >= 0.4:
		var col := _bound_boss.glow_color if is_instance_valid(_bound_boss) else Color(1.0, 0.4, 0.15)
		ground_physics.spawn_crater(at, 2.4 + 2.0 * strength, strength, col, int(absf(at.x * 11.0 + at.z * 7.0)) + 3)
	if impact_burst and strength >= 0.4:
		impact_burst.spawn_ground_smoke(at, 2.0 + 1.8 * strength)
	if strength >= 0.95:
		_trigger_impact_frame(at + Vector3.UP * 0.8, 0.044, false)


func _on_boss_staggered(active: bool) -> void:
	if not active or not is_instance_valid(_bound_boss):
		return
	var at := _bound_boss.get_lock_point()
	if impact_burst:
		impact_burst.spawn_starburst(at, _bound_boss.glow_color, Color.WHITE, 2.8, 91)
	_trigger_impact_frame(at, 0.055, true)


## `member`: Boss phụ của Hỗn Chiến; bỏ trống là Boss chính.
func _on_boss_defeated_fx(member: Boss = null) -> void:
	var target := member if member else _bound_boss
	if not is_instance_valid(target):
		return
	var at := target.get_lock_point()
	if impact_burst:
		impact_burst.spawn_starburst(at, target.glow_color, Color.WHITE, 3.6, 99)
	_trigger_impact_frame(at, 0.068, true)


func _on_prop_chipped(_prop: DestructibleProp, impact_pos: Vector3, color: Color) -> void:
	if impact_burst:
		impact_burst.spawn_starburst(impact_pos, color, Color.WHITE, 1.15, int(absf(impact_pos.x * 19.0)) + 3)
	_play_combat_sfx(&"play_stone_chip")


func _on_prop_cleaved(prop: DestructibleProp, cut_pos: Vector3, cut_normal: Vector3, _top: RigidBody3D) -> void:
	if impact_burst:
		impact_burst.spawn_starburst(cut_pos, prop.accent_color, Color.WHITE, 2.6, prop.seed_value)
		impact_burst.spawn_shock_disc(cut_pos, cut_normal, 3.0, prop.accent_color)
		impact_burst.spawn_ground_smoke(prop.global_position, 2.8)
	_trigger_impact_frame(cut_pos, 0.048, true)
	_play_combat_sfx(&"play_stone_cleave")


func _on_prop_shattered(prop: DestructibleProp, impact_origin: Vector3) -> void:
	var pos := prop.global_position + Vector3.UP * (prop.prop_size.y * 0.45)
	if impact_burst:
		impact_burst.spawn_starburst(pos, prop.accent_color, Color.WHITE, 2.5, prop.seed_value)
		impact_burst.spawn_ground_smoke(prop.global_position, 3.2)
	if ground_physics:
		ground_physics.spawn_crater(prop.global_position, prop.prop_size.x * 1.45, 0.7, prop.accent_color, prop.seed_value)
	_trigger_impact_frame(impact_origin if impact_origin.is_finite() else pos, 0.044, false)
	_play_combat_sfx(&"play_stone_collapse")


func _on_prop_debris_slammed(impact_pos: Vector3, strength: float) -> void:
	if ground_physics:
		ground_physics.spawn_crater(impact_pos, 2.6, clampf(strength, 0.4, 1.0), Color(0.65, 0.65, 0.7), int(absf(impact_pos.z * 23.0)) + 1)
	if impact_burst:
		impact_burst.spawn_ground_smoke(impact_pos, 2.6)
	if player and player.get_node_or_null("CameraRig"):
		(player.get_node("CameraRig") as CameraRig).shake(0.055 * strength, 0.28)
	_play_combat_sfx(&"play_stone_collapse")


func _trigger_impact_frame(pos: Vector3, dur: float, invert: bool, crimson_tint: float = 0.0) -> void:
	if impact_frame and impact_frame.trigger(pos, dur, invert, crimson_tint):
		_play_combat_sfx(&"play_impact_frame")


func _on_sword_parried(src: Node, _dmg: float) -> void:
	var pos := (src as Node3D).global_position if src is Node3D else (player.global_position + Vector3.UP * 1.25)
	if impact_burst:
		impact_burst.spawn_starburst(pos, GreatswordSkills.ANTI_MAGIC_COLOR, Color.WHITE, 2.4, int(pos.length_squared()) + 3)
		impact_burst.spawn_shock_disc(pos, Vector3.FORWARD, 2.4, GreatswordSkills.ANTI_MAGIC_COLOR)
	_trigger_impact_frame(pos, 0.055, true, 1.0)


func _on_black_asta_activated(origin: Vector3) -> void:
	if ground_physics:
		ground_physics.blast_nearby_debris(origin, GreatswordSkills.BLACK_ASTA_BURST_RADIUS, 16.0)
	if impact_burst:
		impact_burst.spawn_shock_disc(origin, Vector3.UP, 4.4, GreatswordSkills.ANTI_MAGIC_COLOR)
		impact_burst.spawn_starburst(origin, GreatswordSkills.ANTI_MAGIC_COLOR, Color(0.05, 0.01, 0.03), 2.8, 91)
	_trigger_impact_frame(origin, 0.075, true, 1.0)
	if player and player.get_node_or_null("CameraRig"):
		(player.get_node("CameraRig") as CameraRig).shake(0.085, 0.28)


func _on_black_asta_changed(active: bool) -> void:
	_update_black_vignette(0.0, 0, active)


func _on_greatsword_charge_progress(_ratio: float, tier: int) -> void:
	var gs_skills := player.get_node_or_null("GreatswordSkills") as GreatswordSkills if player else null
	var active := gs_skills != null and gs_skills.is_black_asta()
	_update_black_vignette(_ratio, tier, active)


func _update_black_vignette(_ratio: float, tier: int, black_asta: bool) -> void:
	if impact_frame == null:
		return
	var str_val := 0.36 if black_asta else 0.0
	if tier >= 2:
		str_val = maxf(str_val, 0.24 + 0.14 * float(tier - 1))
	impact_frame.set_ambient_vignette(str_val, Color(0.42, 0.01, 0.06))


func _on_greatsword_skill_used(skill_id: int) -> void:
	if player == null:
		return
	var pos := Vector3(player.global_position.x, player.global_position.y + 0.7, player.global_position.z)
	var body_node := player.get_node_or_null("Body") as Node3D
	var fwd := (-body_node.global_basis.z) if body_node else Vector3.FORWARD
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	if skill_id == GreatswordSkills.SkillId.WHIRLWIND:
		if ground_physics:
			var s := int(absf(pos.x * 11.0 + pos.z * 19.0)) + 17
			ground_physics.spawn_gouge_trail(pos - fwd * 1.9, pos + fwd * 1.9, 1.05, GreatswordSkills.ANTI_MAGIC_COLOR, s)
			ground_physics.spawn_gouge_trail(pos - right * 1.9, pos + right * 1.9, 1.05, GreatswordSkills.ANTI_MAGIC_COLOR, s + 31)
			ground_physics.blast_nearby_debris(pos, 4.5, 16.0)
	elif skill_id == GreatswordSkills.SkillId.THRUST:
		_trigger_impact_frame(player.global_position + Vector3.UP * 1.1, 0.062, true, 1.0)
		if ground_physics:
			var p := player.global_position + Vector3.UP * 0.7
			var f := fwd
			get_tree().create_timer(0.18).timeout.connect(func() -> void:
				if is_instance_valid(ground_physics) and is_instance_valid(player):
					var origin := Vector3(player.global_position.x, player.global_position.y + 0.7, player.global_position.z)
					ground_physics.spawn_gouge_trail(p, origin + f * 3.8, 1.25, GreatswordSkills.ANTI_MAGIC_COLOR, 79)
					ground_physics.blast_nearby_debris(origin + f * 1.8, 4.6, 18.0))


func _on_combat_combo_attacked(step: int, finisher: bool, _riposte: bool) -> void:
	if finisher or ground_physics == null or player == null or not _is_sword_slam(Vector3.FORWARD):
		return
	var gs_skills := player.get_node_or_null("GreatswordSkills") as GreatswordSkills
	var black_asta := gs_skills != null and gs_skills.is_black_asta()
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	var charged := combat != null and (bool(combat.get("_gs_is_charged_hit")) or bool(combat.get("_gs_is_dash_slash")))
	if not black_asta and not charged:
		return
	var body_node := player.get_node_or_null("Body") as Node3D
	var fwd := (-body_node.global_basis.z) if body_node else Vector3.FORWARD
	fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	var right := fwd.cross(Vector3.UP).normalized()
	var center := Vector3(player.global_position.x, player.global_position.y + 0.7, player.global_position.z) + fwd * 1.65
	var dir_sign := 1.0 if (step % 2 == 0) else -1.0
	var p0 := center - right * (1.35 * dir_sign) - fwd * 0.35
	var p1 := center + right * (1.35 * dir_sign) + fwd * 0.45
	ground_physics.spawn_gouge_trail(p0, p1, 0.92, GreatswordSkills.ANTI_MAGIC_COLOR, step * 53 + int(absf(center.x * 7.0)) + 9)


func _on_greatsword_wave_launched(origin: Vector3, dir: Vector3) -> void:
	if ground_physics == null:
		return
	var flat_d := Vector3(dir.x, 0.0, dir.z).normalized()
	var start := Vector3(origin.x, origin.y + 0.5, origin.z)
	ground_physics.spawn_gouge_trail(start, start + flat_d * 5.8, 1.48, GreatswordSkills.ANTI_MAGIC_COLOR, int(absf(start.z * 29.0)) + 47)
	ground_physics.blast_nearby_debris(start + flat_d * 2.5, 4.5, 16.0)


## Cú bổ kết đại kiếm là đòn vật lý: impact frame + hố đất + bụi, không chớp nổ phép.
const SWORD_SLAM_FRAME := 0.07
const SWORD_SLAM_CRATER := Color(0.42, 0.38, 0.33)
const SPELL_SLAM_CRATER := Color(1.0, 0.76, 0.35)


func _is_sword_slam(dir: Vector3) -> bool:
	if dir == Vector3.UP or player == null:  # đáp từ trên không giữ hiệu ứng cũ
		return false
	var combat := player.get_node_or_null("Combat") as PlayerCombat
	var item: ItemData = combat.loadout.main_weapon() if combat and combat.loadout else null
	return item != null and item.two_handed_heavy


func _on_combat_heavy_smashed(origin: Vector3, dir: Vector3, power: float) -> void:
	var sword := _is_sword_slam(dir)
	var floor_pos := Vector3(origin.x, 0.0, origin.z)
	if ground_physics:
		var crater_tint := GreatswordSkills.ANTI_MAGIC_COLOR if sword else SPELL_SLAM_CRATER
		ground_physics.spawn_crater(floor_pos, 3.2 * power, clampf(power, 0.7, 1.3),
				crater_tint, int(absf(origin.x * 13.0 + origin.z * 7.0)) + 11)
		if sword:
			var flat_d := Vector3(dir.x, 0.0, dir.z)
			flat_d = flat_d.normalized() if flat_d.length_squared() > 0.001 else Vector3.FORWARD
			var lift_pos := Vector3(origin.x, origin.y + 0.7, origin.z)
			ground_physics.spawn_gouge_trail(lift_pos - flat_d * 0.9, lift_pos + flat_d * (3.2 * power),
					1.35 * clampf(power, 0.85, 1.25), GreatswordSkills.ANTI_MAGIC_COLOR, int(absf(origin.x * 17.0 + origin.z * 23.0)) + 3)
		ground_physics.blast_nearby_debris(origin, 5.2, 22.0)
	if impact_burst:
		if not sword:
			impact_burst.spawn_starburst(origin + Vector3.UP * 0.4, Color(1.0, 0.85, 0.35), Color.WHITE, 2.4 * power, 53)
		impact_burst.spawn_ground_smoke(floor_pos, 3.4 * power)
	var combat := player.get_node_or_null("Combat") as PlayerCombat if player else null
	var allow_impact := (not sword) or combat == null or combat.last_heavy_hit_enemy()
	if allow_impact and (dir == Vector3.UP or power >= 0.9):
		_trigger_impact_frame(origin, SWORD_SLAM_FRAME if sword else 0.052, true, 1.0 if sword else 0.0)
	if player and player.get_node_or_null("CameraRig"):
		(player.get_node("CameraRig") as CameraRig).shake(0.06 * power, 0.26)


func _on_combat_riposte_landed(origin: Vector3, dir: Vector3) -> void:
	if impact_burst:
		impact_burst.spawn_starburst(origin, Color(1.0, 0.92, 0.42), Color.WHITE, 3.0, 67)
		impact_burst.spawn_shock_disc(origin, dir, 2.8, Color(1.0, 0.85, 0.35))
	_trigger_impact_frame(origin, 0.055, true, 1.0 if _is_sword_slam(Vector3.FORWARD) else 0.0)
	if player and player.get_node_or_null("CameraRig"):
		(player.get_node("CameraRig") as CameraRig).shake(0.075, 0.28)


func _on_spell_clash(pos: Vector3, _count: int) -> void:
	if impact_burst:
		impact_burst.spawn_shock_disc(pos, Vector3.UP, 2.2, Color(0.45, 0.92, 1.0))
	_trigger_impact_frame(pos, 0.042, false)


func _on_spell_riposte_cast(_skill: SpellSkill, _level: int) -> void:
	if player:
		_trigger_impact_frame(player.global_position + Vector3.UP * 1.4, 0.048, true)


func _on_kinetic_launched(_count: int, _target_pos: Vector3) -> void:
	if impact_burst and player:
		impact_burst.spawn_shock_disc(player.global_position + Vector3.UP * 1.4, Vector3.UP, 2.1, Color(0.45, 0.9, 1.0))


func _on_kinetic_force_pulsed(origin: Vector3, _count: int) -> void:
	if impact_burst:
		impact_burst.spawn_shock_disc(origin, Vector3.UP, 4.2, Color(0.45, 0.9, 1.0))
		impact_burst.spawn_starburst(origin, Color(0.45, 0.92, 1.0), Color.WHITE, 2.3, 41)
	_trigger_impact_frame(origin, 0.048, true)


func _play_combat_sfx(method_name: StringName) -> void:
	if player == null:
		return
	var audio := player.get_node_or_null("CombatAudio")
	if audio and audio.has_method(method_name):
		audio.call(method_name)


func _disconnect_boss(target_boss: Boss) -> void:
	if not is_instance_valid(target_boss):
		return
	if target_boss.engaged.is_connected(_on_boss_engaged):
		target_boss.engaged.disconnect(_on_boss_engaged)
	if target_boss.defeated.is_connected(_on_boss_defeated):
		target_boss.defeated.disconnect(_on_boss_defeated)
	if target_boss.health and target_boss.health.damaged.is_connected(_on_boss_damaged):
		target_boss.health.damaged.disconnect(_on_boss_damaged)


func _on_boss_engaged() -> void:
	if state == MatchState.READY:
		elapsed_time = 0.0
		damage_dealt = 0.0
		state = MatchState.FIGHTING
		state_changed.emit(state)


func _on_boss_damaged(amount: float, _source: Node) -> void:
	if state == MatchState.READY:
		elapsed_time = 0.0
		damage_dealt = amount
		state = MatchState.FIGHTING
		state_changed.emit(state)
	elif state == MatchState.FIGHTING:
		damage_dealt += amount
	stats_updated.emit(elapsed_time, damage_dealt)


func _on_boss_defeated() -> void:
	if squad and not squad.living().is_empty():
		for survivor in squad.living():
			survivor.enrage()
		_retarget_music.call_deferred()  # sau handler "hạ Boss" của AmbientMusic
		return
	if state == MatchState.READY or state == MatchState.FIGHTING:
		if squad:
			_begin_fusion()
		else:
			_declare_victory()


func _declare_victory() -> void:
	state = MatchState.VICTORY
	stats_updated.emit(elapsed_time, damage_dealt)
	state_changed.emit(state)


## Người chơi bất tử trong chuỗi hợp thể; đạn và vùng cháy còn sót bị dọn.
func _begin_fusion() -> void:
	if fusion.running:
		return  # nhiều con gục cùng khung hình
	_set_player_invulnerable(true)
	_clear_attacks()
	var center := arena_builder.center if arena_builder else Vector3.ZERO
	fusion.start(squad.present(), center, _capture_void_shift())


func _on_fusion_finished() -> void:
	_set_player_invulnerable(false)
	heal_player_and_reset_cooldowns()
	fusion.remove_core()
	_start_void_boss()


func _set_player_invulnerable(value: bool) -> void:
	if is_instance_valid(_player_health):
		_player_health.invulnerable = value


## Đạn và vùng nguy hiểm của Boss còn trên sân.
func _clear_attacks() -> void:
	if _boss_parent:
		for child in _boss_parent.get_children():
			if child is BossProjectile or child is BossHazard:
				child.queue_free()
	for hz in get_tree().get_nodes_in_group(&"boss_hazard"):
		if is_instance_valid(hz):
			hz.queue_free()


func _on_player_died() -> void:
	if mode == Mode.SANDBOX:
		return  # Sandbox giữ cơ chế tự hồi sinh nhanh của Respawner thay vì khóa màn hình GỤC NGÃ
	if fusion.running:
		return  # đang hợp thể thì trận đã thắng phần này
	if state == MatchState.READY or state == MatchState.FIGHTING:
		if player:
			var respawner := player.get_node_or_null("Respawner") as Respawner
			if respawner:
				respawner.cancel_pending()
		state = MatchState.DEFEAT
		stats_updated.emit(elapsed_time, damage_dealt)
		state_changed.emit(state)
