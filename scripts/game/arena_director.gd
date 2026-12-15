class_name ArenaDirector
extends Node
## Điều phối trận đấu (Boss Rush / Sandbox): trạng thái READY/FIGHTING/VICTORY/DEFEAT,
## đếm thời gian + sát thương, reset trận sạch, đóng băng AI Boss, đổi ArenaTheme và mở phép.

enum Mode { SANDBOX, BOSS_RUSH }
enum MatchState { READY, FIGHTING, VICTORY, DEFEAT }

signal mode_changed(mode: int)
signal state_changed(state: int)
signal stats_updated(elapsed_time: float, damage_dealt: float)
signal boss_replaced(new_boss: Boss)
signal boss_changed(index: int, profile: BossProfile)
signal dummy_toggled(enabled: bool)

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

var mode: Mode = Mode.BOSS_RUSH
var state: MatchState = MatchState.READY
var elapsed_time: float = 0.0
var damage_dealt: float = 0.0
var boss_ai_enabled: bool = true
var current_boss_index: int = 0
var dummy_enabled: bool = false

var _player_spawn: Transform3D
var _boss_spawn: Transform3D
var _boss_parent: Node
var _player_health: Health
var _bound_boss: Boss
var _dummy: TrainingDummy


func _ready() -> void:
	if player:
		_player_spawn = player.global_transform
		_player_health = player.get_node_or_null("Health") as Health
		if _player_health:
			_player_health.died.connect(_on_player_died)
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
	if state == MatchState.FIGHTING:
		elapsed_time += delta


func set_mode(new_mode: Mode) -> void:
	if mode == new_mode:
		return
	mode = new_mode
	mode_changed.emit(mode)


func set_boss_ai_enabled(enabled: bool) -> void:
	boss_ai_enabled = enabled
	if is_instance_valid(boss):
		boss.set_ai_enabled(enabled)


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
	if arena_builder:
		arena_builder.apply_theme(theme)
	if lighting_rig:
		lighting_rig.apply_theme(theme)


func reset_encounter() -> void:
	if player:
		var respawner := player.get_node_or_null("Respawner") as Respawner
		if respawner:
			respawner.cancel_pending()
		heal_player_and_reset_cooldowns()
		var elemental := player.get_node_or_null("ElementalArsenal") as ElementalArsenal
		if elemental:
			elemental.clear_active()
		if player.has_method(&"reset_to_spawn"):
			player.call(&"reset_to_spawn", _player_spawn)
		var lock_on := player.get_node_or_null("LockOn") as LockOn
		if lock_on and lock_on.target != null:
			lock_on.toggle()
	if _boss_parent:
		for child in _boss_parent.get_children():
			if child is BossProjectile:
				child.queue_free()
	if is_instance_valid(_dummy):
		_dummy.reset_stats()
	_respawn_boss()
	if ambient_music:
		ambient_music.set_mode(&"idle", 0.5)
	elapsed_time = 0.0
	damage_dealt = 0.0
	state = MatchState.READY
	stats_updated.emit(elapsed_time, damage_dealt)
	state_changed.emit(state)


func current_profile() -> BossProfile:
	if current_boss_index >= 0 and current_boss_index < boss_profiles.size():
		return boss_profiles[current_boss_index]
	return null


func select_boss(index: int, apply_preferred_theme: bool = true) -> void:
	if boss_profiles.is_empty():
		return
	current_boss_index = clampi(index, 0, boss_profiles.size() - 1)
	var prof := current_profile()
	if apply_preferred_theme and prof and prof.preferred_theme:
		apply_theme(prof.preferred_theme)
	reset_encounter()
	boss_changed.emit(current_boss_index, prof)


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


func _respawn_boss() -> void:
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
	var prof := current_profile()
	if prof:
		fresh.apply_profile(prof)
	fresh.set_ai_enabled(boss_ai_enabled)
	boss = fresh
	_bind_boss(fresh)
	_rebind_world_listeners(fresh)
	boss_replaced.emit(fresh)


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


func _bind_boss(target_boss: Boss) -> void:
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
	if state == MatchState.READY or state == MatchState.FIGHTING:
		state = MatchState.VICTORY
		stats_updated.emit(elapsed_time, damage_dealt)
		state_changed.emit(state)


func _on_player_died() -> void:
	if mode == Mode.SANDBOX:
		return  # Sandbox giữ cơ chế tự hồi sinh nhanh của Respawner thay vì khóa màn hình GỤC NGÃ
	if state == MatchState.READY or state == MatchState.FIGHTING:
		if player:
			var respawner := player.get_node_or_null("Respawner") as Respawner
			if respawner:
				respawner.cancel_pending()
		state = MatchState.DEFEAT
		stats_updated.emit(elapsed_time, damage_dealt)
		state_changed.emit(state)
