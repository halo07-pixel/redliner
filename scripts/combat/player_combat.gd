class_name PlayerCombat
extends Node
## Người chơi đánh (chuột trái): cần đang mặc món có `damage` > 0 ở tay (xem Loadout.main_weapon).
## Chỉ bật Hitbox trong `active_time` rồi chờ hết `cooldown`; animation vung gậy do Animator phát khi nhận signal `attacked`, kèm một
## vệt cung sáng (swing, shader swing_arc) báo vùng đánh.

signal attacked
signal combo_attacked(step: int, is_heavy: bool, is_riposte: bool)
signal heavy_smashed(origin: Vector3, dir: Vector3, power: float)
signal riposte_landed(origin: Vector3, dir: Vector3)
## Đại kiếm: bắt đầu vung đòn thứ `step` (0, 1, 2); `attacked`/`combo_attacked` phát sau, đúng lúc lưỡi kiếm quét tới.
signal greatsword_swung(step: int)
## Đòn đại kiếm đang vung bị bỏ ngang (lướt, ngã, tháo kiếm...).
signal swing_cancelled

const COMBO_WINDOW := 0.78
const CHARGE_HOLD_TIME := 0.28
const COMBO_MULT: Array[float] = [1.0, 1.18, 1.65]
const COMBO_COOLDOWNS: Array[float] = [0.34, 0.34, 0.56]
const COMBO_KNOCKBACKS: Array[float] = [5.0, 6.5, 10.5]
const COMBO_SCALES: Array[float] = [1.0, 1.1, 1.32]
const HEAVY_MULT := 1.85
const HEAVY_KNOCKBACK := 12.0
const HEAVY_POISE := 28.0
const RIPOSTE_MULT := 2.2
const RIPOSTE_KNOCKBACK := 14.0
const RIPOSTE_POISE := 45.0
const PLUNGE_RADIUS := 4.4
const DEBRIS_SWEEP_RADIUS := 4.0
# Đại kiếm (item.two_handed_heavy), theo đòn: chém chéo phải, chém chéo trái, bổ kết. Thời gian tính từ lúc bấm (s),
# khớp clip gs/attack1-3 trong tools/bake_greatsword.gd.
const GS_CONTACT: Array[float] = [0.30, 0.30, 0.49]  # lúc bật hitbox
const GS_ACTIVE: Array[float] = [0.14, 0.14, 0.14]
const GS_CHAIN: Array[float] = [0.55, 0.55, 1.05]  # sớm nhất được ra đòn kế
const GS_LOCK: Array[float] = [0.62, 0.62, 1.05]  # hết khóa chân
const GS_DAMAGE_MULT: Array[float] = [1.0, 1.0, 2.0]
const GS_KNOCKBACK: Array[float] = [6.0, 6.0, 12.0]
const GS_POISE: Array[float] = [8.0, 8.0, 30.0]
const GS_HITBOX_SCALE: Array[float] = [1.0, 1.0, 1.5]
const GS_STAMINA: Array[float] = [20.0, 20.0, 25.0]
const GS_STEP_TIME: Array[float] = [0.3, 0.3, 0.45]  # bước tới trong lúc lấy đà
const GS_STEP_SPEED: Array[float] = [2.0, 2.0, 1.4]
const GS_WINDOW := 0.4  # sau GS_CHAIN còn bấm nối được trong bao lâu
# Đòn 1-2 quét ngang: hộp rộng thay cho quả cầu (lưỡi kiếm quét tới ±1,8 m, tầm trước ~2,2 m).
const GS_SWEEP_SIZE := Vector3(3.6, 1.6, 2.0)
const GS_SWEEP_OFFSET := Vector3(0.0, 0.0, -0.1)  # so với gốc Hitbox
const GS_SLAM_TIME := 0.55  # đòn kết: lúc lưỡi kiếm chạm đất (nứt đất, bụi, tiếng nổ)
const GS_SLAM_REACH := 1.9  # m trước mặt, chỗ mũi kiếm chạm đất

@export var player: Node3D
@export var barrier: Barrier
@export var kinetic: KineticGrasp
@export var hitbox: Hitbox
@export var loadout: Loadout
@export var health: Health
@export var stamina: Stamina
@export var attack_stamina_cost: float = 20.0
## Node xoay mặt nhân vật (Body); khi đánh thì quay về hướng camera nhìn.
@export var body: Node3D
@export var camera_rig: Node
@export var swing: Node3D
@export var cooldown: float = 0.5
@export var active_time: float = 0.25
## Màu và độ dài đuôi vệt cung theo từng đòn (luân phiên, khớp clip attack_a/attack_b).
@export var swing_tints: Array[Color] = [Color(1.0, 0.85, 0.4), Color(0.55, 0.9, 1.0)]
@export var swing_trails: Array[float] = [4.5, 3.2]

var blocked: bool = false
var combo_step: int = 0
var _casting: bool = false
var _spell_selected: bool = false
var _flying: bool = false
var _yaw: float = 0.0
var _cooldown_left: float = 0.0
var _active_left: float = 0.0
var _swing_count: int = 0
var _combo_reset_left: float = 0.0
var _hold_active: bool = false
var _hold_time: float = 0.0
var _hitbox_base_scale: Vector3 = Vector3.ONE
var _pending_bonus_poise: float = 0.0
var _active_total: float = 0.25
var _gs_time: float = -1.0  # < 0: không vung đại kiếm
var _gs_step: int = 0
var _gs_hit_done: bool = false
var _gs_queued: bool = false
var _gs_slammed: bool = false
var _hit_shape: CollisionShape3D
var _base_shape: Shape3D
var _base_shape_pos: Vector3


func _ready() -> void:
	if camera_rig and camera_rig.has_signal(&"yaw_changed"):
		camera_rig.connect(&"yaw_changed", _on_yaw_changed)
	if swing:
		swing.visible = false
	if hitbox:
		_hitbox_base_scale = hitbox.scale
		_hit_shape = hitbox.get_node_or_null("Shape") as CollisionShape3D
		if _hit_shape:
			_base_shape = _hit_shape.shape
			_base_shape_pos = _hit_shape.position
		if not hitbox.hit_landed.is_connected(_on_hitbox_hit_landed):
			hitbox.hit_landed.connect(_on_hitbox_hit_landed)
	if player and player.has_signal(&"plunge_landed"):
		player.connect(&"plunge_landed", _on_player_plunge_landed)


## Nối với signal `opened` của InventoryUI để không đánh khi đang mở bảng túi đồ.
func set_blocked(value: bool) -> void:
	blocked = value
	if value:
		cancel_swing()
		_hold_active = false
		_hold_time = 0.0


## Nối với `casting_changed` của SpellCaster: đang thi triển / nạp / bắn phép thì không vung gậy.
func on_casting_changed(active: bool, _speed: float) -> void:
	_casting = active
	if active:
		_hold_active = false
		_hold_time = 0.0


## Nối với `flight_changed` của Player: đang bay thì không vung gậy.
func set_flying(value: bool) -> void:
	_flying = value


## Nối với `selected_slot_changed` của SpellCaster: đang chọn phép thì chuột trái dùng cho phép.
func set_spell_selected(slot: int) -> void:
	_spell_selected = slot >= 0
	if _spell_selected:
		_hold_active = false
		_hold_time = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"attack"):
		# Chuột chưa khóa thì cú click này chỉ để camera bắt lại chuột, không tính là đánh.
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
			return
		if blocked or _casting or _spell_selected:
			return
		if kinetic and kinetic.has_held_debris():
			kinetic.launch_all()
			get_viewport().set_input_as_handled()
			return
		if player and player.has_method(&"can_air_plunge") and bool(player.call(&"can_air_plunge")):
			try_air_plunge()
			return
		if _greatsword() != null:
			try_attack()  # đại kiếm: ra đòn ngay khi bấm, chưa có tụ lực / riposte
			return
		if barrier and barrier.has_riposte_window():
			try_riposte()
			return
		_hold_active = true
		_hold_time = 0.0
	elif event.is_action_released(&"attack"):
		if _hold_active:
			var held := _hold_time
			_hold_active = false
			_hold_time = 0.0
			if held >= CHARGE_HOLD_TIME:
				try_heavy_smash()
			else:
				try_attack()


func try_attack() -> bool:
	if blocked or _casting or _spell_selected or _flying:
		return false
	if _greatsword() != null:
		return _try_greatsword()
	if barrier and barrier.consume_riposte():
		return _execute_riposte()
	if _cooldown_left > 0.0:
		return false
	if health and health.is_dead:
		return false
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or hitbox == null:
		return false
	if stamina and not stamina.try_use(attack_stamina_cost):
		return false

	if _combo_reset_left <= 0.0:
		combo_step = 0
	var step := clampi(combo_step, 0, COMBO_MULT.size() - 1)
	var base_dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	_pending_bonus_poise = 16.0 if step == 2 else 0.0
	_activate_swing(
		base_dmg * COMBO_MULT[step],
		COMBO_KNOCKBACKS[step],
		2.0 if step == 2 else 0.0,
		COMBO_SCALES[step],
		COMBO_COOLDOWNS[step]
	)
	if step == 2:
		var dir := _attack_forward()
		var origin := _attack_origin(dir)
		_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS, 18.0, 18.0, false)
	combo_step = (step + 1) % COMBO_MULT.size()
	_combo_reset_left = COMBO_WINDOW
	attacked.emit()
	combo_attacked.emit(step, false, false)
	return true


func try_heavy_smash() -> bool:
	if _greatsword() != null:
		return false
	if blocked or _casting or _spell_selected or _flying or _cooldown_left > 0.0:
		return false
	if health and health.is_dead:
		return false
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or hitbox == null:
		return false
	if stamina and not stamina.try_use(attack_stamina_cost * 1.25):
		return false
	var base_dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	_pending_bonus_poise = HEAVY_POISE
	combo_step = 0
	_combo_reset_left = 0.0
	_activate_swing(base_dmg * HEAVY_MULT, HEAVY_KNOCKBACK, 3.2, 1.45, 0.58)
	var dir := _attack_forward()
	var origin := _attack_origin(dir)
	_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS + 0.6, 28.0, 28.0, true)
	attacked.emit()
	combo_attacked.emit(2, true, false)
	heavy_smashed.emit(origin, dir, 1.0)
	return true


func try_riposte() -> bool:
	if _greatsword() != null:
		return false
	if blocked or _casting or _spell_selected or _flying:
		return false
	if barrier == null or not barrier.consume_riposte():
		return false
	return _execute_riposte()


func _execute_riposte() -> bool:
	if health and health.is_dead:
		return false
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null or hitbox == null:
		return false
	var base_dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	_pending_bonus_poise = RIPOSTE_POISE
	combo_step = 0
	_combo_reset_left = 0.0
	_activate_swing(base_dmg * RIPOSTE_MULT, RIPOSTE_KNOCKBACK, 2.8, 1.5, 0.34)
	var dir := _attack_forward()
	var origin := _attack_origin(dir)
	_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS, 26.0, 26.0, true)
	attacked.emit()
	combo_attacked.emit(2, true, true)
	riposte_landed.emit(origin, dir)
	return true


func is_swinging() -> bool:
	return _gs_time >= 0.0 and _gs_time < GS_LOCK[_gs_step]


## Nối với `rolled`, `knocked_down` của Player; cũng gọi khi ngã ragdoll, bay, đổi đồ, mở túi.
func cancel_swing() -> void:
	if _gs_time < 0.0:
		return
	_gs_time = -1.0
	_gs_queued = false
	if _active_left > 0.0:
		_end_swing_window()
	if player and player.has_method(&"cancel_melee_swing"):
		player.call(&"cancel_melee_swing")
	swing_cancelled.emit()


func on_ragdoll_started(_velocity: Vector3) -> void:
	cancel_swing()


## Nối với `equipment_changed` của Inventory.
func on_equipment_changed(slot: StringName, _item: ItemData) -> void:
	if slot == &"hand_right":
		cancel_swing()


func _greatsword() -> ItemData:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item if item != null and item.two_handed_heavy else null


func _try_greatsword() -> bool:
	if hitbox == null or (health and health.is_dead):
		return false
	if player and player.has_method(&"can_melee") and not bool(player.call(&"can_melee")):
		return false
	var step := 0
	if _gs_time >= 0.0:
		if _gs_time < GS_CHAIN[_gs_step]:
			_gs_queued = true  # bấm sớm: nối ngay khi tới lượt
			return false
		step = (_gs_step + 1) % GS_CONTACT.size()
	return _start_swing(step)


func _start_swing(step: int) -> bool:
	if stamina and not stamina.try_use(GS_STAMINA[step]):
		_gs_queued = false
		return false
	if _active_left > 0.0:
		_end_swing_window()
	_gs_step = step
	_gs_time = 0.0
	_gs_hit_done = false
	_gs_queued = false
	_gs_slammed = false
	if body:
		body.rotation.y = _yaw
	if player and player.has_method(&"begin_melee_swing"):
		player.call(&"begin_melee_swing", GS_LOCK[step], GS_STEP_TIME[step], GS_STEP_SPEED[step])
	greatsword_swung.emit(step)
	return true


func _process_greatsword(delta: float) -> void:
	if _gs_time < 0.0:
		return
	var item := _greatsword()
	if item == null or (health and health.is_dead) or _flying:
		cancel_swing()
		return
	_gs_time += delta
	if not _gs_hit_done and _gs_time >= GS_CONTACT[_gs_step]:
		_gs_hit_done = true
		_land_swing(item, _gs_step)
	if _gs_step == GS_CONTACT.size() - 1 and not _gs_slammed and _gs_time >= GS_SLAM_TIME:
		_gs_slammed = true
		_slam_ground()
	if _gs_queued and _gs_time >= GS_CHAIN[_gs_step]:
		_start_swing((_gs_step + 1) % GS_CONTACT.size())
	elif _gs_time >= GS_CHAIN[_gs_step] + GS_WINDOW:
		_gs_time = -1.0


func _land_swing(item: ItemData, step: int) -> void:
	var finisher := step == GS_CONTACT.size() - 1
	_pending_bonus_poise = GS_POISE[step]
	if not finisher and _hit_shape:
		var box := BoxShape3D.new()
		box.size = GS_SWEEP_SIZE
		_hit_shape.shape = box
		_hit_shape.position = GS_SWEEP_OFFSET
	_activate_swing(loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) * GS_DAMAGE_MULT[step],
			GS_KNOCKBACK[step], 2.0 if finisher else 0.0, GS_HITBOX_SCALE[step], 0.0, false, GS_ACTIVE[step])
	attacked.emit()
	combo_attacked.emit(step, finisher, false)


func _slam_ground() -> void:
	var dir := _attack_forward()
	var origin := _attack_origin(dir) + dir * (GS_SLAM_REACH - 1.4)
	_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS, 22.0, 22.0, false)
	heavy_smashed.emit(origin, dir, 1.0)


func _end_swing_window() -> void:
	_active_left = 0.0
	hitbox.deactivate()
	hitbox.scale = _hitbox_base_scale
	hitbox.knockback_up = 0.0
	if _hit_shape:
		_hit_shape.shape = _base_shape
		_hit_shape.position = _base_shape_pos
	_pending_bonus_poise = 0.0
	if swing:
		swing.visible = false


func try_air_plunge() -> bool:
	if blocked or _casting or _spell_selected:
		return false
	if health and health.is_dead:
		return false
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item == null:
		return false
	if player and player.has_method(&"start_air_plunge"):
		return bool(player.call(&"start_air_plunge"))
	return false


func _on_player_plunge_landed(world_pos: Vector3, fall_speed: float) -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	var base := item.damage if item else 14.0
	var dmg := (loadout.stat(StatModifier.Stat.MELEE_DAMAGE, base) if loadout else base) * 1.95
	var space := hitbox.get_world_3d().direct_space_state if hitbox and hitbox.get_world_3d() else null
	if space:
		var shape := SphereShape3D.new()
		shape.radius = PLUNGE_RADIUS
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, world_pos + Vector3.UP * 1.0)
		q.collision_mask = 4
		q.collide_with_areas = true
		q.collide_with_bodies = false
		var seen: Dictionary = {}
		for hit in space.intersect_shape(q, 24):
			var hb := hit.get("collider") as Hurtbox
			if hb == null:
				continue
			var key := hb.health.get_instance_id() if hb.health else hb.get_instance_id()
			if seen.has(key):
				continue
			seen[key] = true
			var away := hb.global_position - world_pos
			away.y = 0.0
			var dir := away.normalized() if away.length_squared() > 0.001 else Vector3.FORWARD
			hb.hit(dmg, dir * 13.0 + Vector3.UP * 2.5, player if player else self)
			var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
			if owner_node and owner_node.has_method(&"add_poise_damage"):
				owner_node.call(&"add_poise_damage", 36.0)
	_blast_radial_debris_and_props(world_pos, PLUNGE_RADIUS, dmg)
	_cooldown_left = 0.42
	heavy_smashed.emit(world_pos, Vector3.UP, clampf(fall_speed / 24.0, 0.9, 1.35))


func _activate_swing(dmg: float, kb: float, kb_up: float, hb_scale: float, cd: float, face_camera := true,
		duration := -1.0) -> void:
	hitbox.damage = dmg
	hitbox.knockback = kb
	hitbox.knockback_up = kb_up
	hitbox.scale = _hitbox_base_scale * hb_scale
	if body and face_camera:
		body.rotation.y = _yaw
	hitbox.activate()
	if swing and _greatsword() == null:  # đại kiếm có vệt riêng theo lưỡi (GreatswordFX)
		swing.visible = true
		swing.set_instance_shader_parameter(&"progress", 0.0)
		var variant := _swing_count % swing_tints.size()
		swing.set_instance_shader_parameter(&"tint", Vector3(swing_tints[variant].r, swing_tints[variant].g, swing_tints[variant].b))
		swing.set_instance_shader_parameter(&"flip", float(_swing_count % 2))
		swing.set_instance_shader_parameter(&"trail", swing_trails[variant % swing_trails.size()])
	_swing_count += 1
	_cooldown_left = cd
	_active_total = duration if duration > 0.0 else active_time
	_active_left = _active_total


func _on_hitbox_hit_landed(hb: Hurtbox) -> void:
	if _pending_bonus_poise <= 0.0 or hb == null:
		return
	var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
	if owner_node and owner_node.has_method(&"add_poise_damage"):
		owner_node.call(&"add_poise_damage", _pending_bonus_poise)


func _sweep_debris_and_projectiles(origin: Vector3, dir: Vector3, radius: float, speed: float, dmg: float, affect_proj: bool) -> void:
	var tree := get_tree() if is_inside_tree() else null
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"physics_debris"):
		if not (node is PhysicsDebris) or not is_instance_valid(node):
			continue
		var d := node as PhysicsDebris
		if d.is_kinetic_held():
			continue
		if d.global_position.distance_to(origin) <= radius:
			d.arm_projectile(dmg, 24.0, player, 2.5)
			d.linear_velocity = dir * speed + Vector3.UP * 3.0
			d.angular_velocity = Vector3(5.0, 4.0, -4.5)
	if affect_proj:
		for node in tree.get_nodes_in_group(&"boss_projectile"):
			if node is BossProjectile and is_instance_valid(node):
				var p := node as BossProjectile
				if p.global_position.distance_to(origin) <= radius:
					p.deflect_toward(dir, player, 1.55)


func _blast_radial_debris_and_props(center: Vector3, radius: float, dmg: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"destructible_prop"):
		if node is DestructibleProp and is_instance_valid(node):
			var prop := node as DestructibleProp
			if prop.is_intact() and prop.global_position.distance_to(center) <= radius + 1.2:
				prop.apply_impact(dmg, center, 15.0, Color(1.0, 0.72, 0.25))
	for node in tree.get_nodes_in_group(&"boss_projectile"):
		if node is BossProjectile and is_instance_valid(node):
			var p := node as BossProjectile
			if p.global_position.distance_to(center) <= radius:
				p.shatter_by_clash(Color(1.0, 0.85, 0.35))


func _attack_forward() -> Vector3:
	if body:
		var fwd := -body.global_basis.z
		fwd.y = 0.0
		if fwd.length_squared() > 0.001:
			return fwd.normalized()
	return Basis(Vector3.UP, _yaw) * Vector3.FORWARD


func _attack_origin(dir: Vector3) -> Vector3:
	var base := body.global_position if body else (player.global_position if player else Vector3.ZERO)
	return base + Vector3.UP * 1.0 + dir * 1.4


func _physics_process(delta: float) -> void:
	_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	_combo_reset_left = maxf(_combo_reset_left - delta, 0.0)
	if _hold_active:
		if blocked or _casting or _spell_selected or _flying or (health and health.is_dead):
			_hold_active = false
			_hold_time = 0.0
		else:
			_hold_time += delta
			if _hold_time >= CHARGE_HOLD_TIME:
				_hold_active = false
				_hold_time = 0.0
				try_heavy_smash()
	if _active_left > 0.0:
		_active_left -= delta
		if swing:
			swing.set_instance_shader_parameter(&"progress", 1.0 - maxf(_active_left, 0.0) / _active_total)
		if _active_left <= 0.0:
			_end_swing_window()
	_process_greatsword(delta)


func _on_yaw_changed(yaw: float) -> void:
	_yaw = yaw
