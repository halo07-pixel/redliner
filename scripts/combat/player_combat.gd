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
## Đại kiếm: chuỗi vung kết thúc tự nhiên khi hết cửa sổ nối đòn (không phát khi bị hủy).
signal greatsword_combo_ended
## Đòn đại kiếm đang vung bị bỏ ngang (lướt, ngã, tháo kiếm...).
signal swing_cancelled
## Đại kiếm: bắt đầu / kết thúc giữ tụ lực (giơ kiếm trên đầu).
signal greatsword_charge_changed(active: bool)
## Đại kiếm: tiến độ tụ lực (0..1) và bậc hiện tại (1..3 khi đang tụ, 0 khi nhả/hủy).
signal greatsword_charge_progress(ratio: float, tier: int)
## Đại kiếm: sóng kiếm khí khi bổ tụ lực bậc 3.
signal greatsword_wave_launched(origin: Vector3, dir: Vector3)
## Đại kiếm: đòn đang lướt tới mục tiêu cách `distance` mét.
signal greatsword_lunged(distance: float)
## Tốc độ đồng hồ đòn đại kiếm đổi (lấy đà nhanh); Animator và vệt chém chạy theo.
signal swing_rate_changed(rate: float)
## Đại kiếm chém trúng (vung, phản đòn, nhảy bổ); `heavy` = đòn kết/tụ lực/nhảy bổ/phản đòn.
signal greatsword_hit(hurtbox: Hurtbox, heavy: bool)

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
const GS_STAMINA: Array[float] = [16.0, 16.0, 22.0]
const GS_STEP_TIME: Array[float] = [0.3, 0.3, 0.45]  # bước tới trong lúc lấy đà
const GS_STEP_SPEED: Array[float] = [2.0, 2.0, 1.4]
const GS_WINDOW := 0.4  # sau GS_CHAIN còn bấm nối được trong bao lâu
const ATTACK_BUFFER_TIME := 0.15
# Đòn 1-2 quét ngang: hộp rộng thay cho quả cầu (lưỡi kiếm quét tới ±1,8 m, tầm trước ~2,2 m).
const GS_SWEEP_SIZE := Vector3(3.6, 1.6, 2.0)
const GS_SWEEP_OFFSET := Vector3(0.0, 0.0, -0.1)  # so với gốc Hitbox
const GS_SLAM_TIME := 0.55  # đòn kết: lúc lưỡi kiếm chạm đất (nứt đất, bụi, tiếng nổ)
const GS_SLAM_REACH := 1.9  # m trước mặt, chỗ mũi kiếm chạm đất
const GS_CHARGE_HOLD := 0.22  # giữ chuột trái đủ lâu khi lấy đà đòn 1 -> vào tụ lực
const GS_CHARGE_MAX := 1.10
const GS_CHARGE_CONTACT := 0.24
const GS_CHARGE_SLAM := 0.30
const GS_CHARGE_LOCK := 0.78
const GS_CHARGE_MULT := 2.4
const GS_CHARGE_KNOCKBACK := 14.0
const GS_CHARGE_POISE := 40.0
const GS_CHARGE_STAMINA := 28.0
const GS_CHARGE_TIER_TIMES: Array[float] = [0.0, 0.45, 0.90]
const GS_CHARGE_MULTS: Array[float] = [1.6, 2.2, 2.8]
const GS_CHARGE_POISES: Array[float] = [25.0, 36.0, 50.0]
const GS_CHARGE_SCALES: Array[float] = [1.25, 1.45, 1.65]
const GS_WAVE_RANGE := 14.0
const GS_WAVE_WIDTH := 2.4
const GS_WAVE_POISE := 15.0
const GS_DASH_CONTACT := 0.16
const GS_DASH_LOCK := 0.56
const GS_DASH_CHAIN := 0.42
const GS_DASH_STEP_TIME := 0.34
const GS_DASH_STEP_SPEED := 13.5
const GS_DASH_DRAG := 38.0
const GS_DASH_MULT := 1.5
const GS_DASH_KNOCKBACK := 9.0
const GS_DASH_POISE := 20.0
const GS_DASH_STAMINA := 20.0
const GS_ROLL_ATK_MULT := 1.35
const GS_ROLL_ATK_CONTACT := 0.20
const GS_ROLL_ATK_ACTIVE := 0.14
const GS_ROLL_ATK_CHAIN := 0.42
const GS_ROLL_ATK_LOCK := 0.54
const GS_ROLL_ATK_STEP_TIME := 0.24
const GS_ROLL_ATK_STEP_SPEED := 8.0
const GS_ROLL_ATK_DRAG := 28.0
const GS_ROLL_ATK_KB := 8.0
const GS_ROLL_ATK_KB_UP := 3.5
const GS_ROLL_ATK_POISE := 22.0
const GS_ROLL_ATK_STAMINA := 18.0
const GS_BACKSTEP_LUNGE_MULT := 1.5
const GS_BACKSTEP_LUNGE_CONTACT := 0.18
const GS_BACKSTEP_LUNGE_ACTIVE := 0.15
const GS_BACKSTEP_LUNGE_CHAIN := 0.42
const GS_BACKSTEP_LUNGE_LOCK := 0.54
const GS_BACKSTEP_LUNGE_STEP_TIME := 0.28
const GS_BACKSTEP_LUNGE_STEP_SPEED := 15.0
const GS_BACKSTEP_LUNGE_DRAG := 36.0
const GS_BACKSTEP_LUNGE_KB := 10.0
const GS_BACKSTEP_LUNGE_KB_UP := 0.5
const GS_BACKSTEP_LUNGE_POISE := 26.0
const GS_BACKSTEP_LUNGE_STAMINA := 20.0
const BATON_ROLL_ATK_MULT := 1.35
const GS_WINDUP_RATE := 1.4  # lấy đà chạy nhanh hơn clip: đòn 1-2 chạm ở ~0,21 s thay vì 0,30 s
const GS_LUNGE_LEAD := 0.04  # tới nơi sớm hơn lúc chạm bấy nhiêu giây

@export var player: Node3D
@export var lock_on: LockOn
@export var barrier: Barrier
@export var sword_guard: SwordGuard
@export var rage: Rage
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
var _attack_buffer_left: float = 0.0
var _gs_slammed: bool = false
var _gs_hold_armed: bool = false
var _gs_charging: bool = false
var _gs_charge_time: float = 0.0
var _gs_charge_via_aim: bool = false
var _gs_charge_release_tier: int = 0
var _gs_is_charged_hit: bool = false
var _gs_is_dash_slash: bool = false
var _gs_roll_attack_kind: int = 0
var _hit_shape: CollisionShape3D
var _base_shape: Shape3D
var _base_shape_pos: Vector3
var _jump_slash_hit_pending: bool = false
var _jump_slash_grounded_done: bool = false
var _gs_riposte_active: bool = false
var _gs_finisher_hit: bool = false
var _last_heavy_hit_enemy: bool = false
var _assist: Node3D  # mục tiêu của đòn đại kiếm đang vung (lao chém)
var _swing_rate: float = 1.0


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
			if sword_guard and sword_guard.has_riposte_window():
				try_riposte()
			elif not try_attack() and not _gs_queued and not _gs_charging:
				_attack_buffer_left = ATTACK_BUFFER_TIME
			return
		if barrier and barrier.has_riposte_window():
			try_riposte()
			return
		_hold_active = true
		_hold_time = 0.0
	elif event.is_action_released(&"attack"):
		_gs_hold_armed = false
		if _gs_charging:
			_release_gs_charge()
			return
		if _hold_active:
			var held := _hold_time
			_hold_active = false
			_hold_time = 0.0
			if held >= CHARGE_HOLD_TIME:
				try_heavy_smash()
			else:
				try_attack()
	elif event.is_action_pressed(&"aim"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
			return
		if blocked or _casting or _spell_selected or _flying or (health and health.is_dead):
			return
		if _greatsword() != null and not _gs_charging:
			if player and player.has_method(&"can_melee") and not bool(player.call(&"can_melee")):
				return
			if sword_guard and sword_guard.is_guarding():
				return
			if stamina and stamina.current < GS_CHARGE_STAMINA:
				return
			_gs_charge_via_aim = true
			_start_gs_charge()
			return
	elif event.is_action_released(&"aim"):
		if _gs_charging and _gs_charge_via_aim:
			_release_gs_charge()
			return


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

	var is_roll_atk := player != null and player.has_method(&"in_roll_attack_window") \
		and bool(player.call(&"in_roll_attack_window")) \
		and player.has_method(&"consume_roll_attack") and int(player.call(&"consume_roll_attack")) != 0
	if is_roll_atk:
		combo_step = 0
	elif _combo_reset_left <= 0.0:
		combo_step = 0
	var step := clampi(combo_step, 0, COMBO_MULT.size() - 1)
	var base_dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	_pending_bonus_poise = 16.0 if step == 2 else 0.0
	var dmg_mult := BATON_ROLL_ATK_MULT if is_roll_atk else COMBO_MULT[step]
	var kb_up := 1.8 if is_roll_atk else (2.0 if step == 2 else 0.0)
	_activate_swing(
		base_dmg * dmg_mult,
		COMBO_KNOCKBACKS[step],
		kb_up,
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
	if blocked or _casting or _spell_selected or _flying:
		return false
	if _greatsword() != null:
		if sword_guard == null or not sword_guard.consume_riposte():
			return false
		return _execute_gs_riposte()
	if barrier == null or not barrier.consume_riposte():
		return false
	return _execute_riposte()


func _execute_gs_riposte() -> bool:
	if health and health.is_dead:
		return false
	var item := _greatsword()
	if item == null or hitbox == null:
		return false
	if sword_guard and sword_guard.is_guarding():
		sword_guard.stop_guard()
	if _active_left > 0.0:
		_end_swing_window()
	var base_dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage)
	_pending_bonus_poise = RIPOSTE_POISE
	_gs_riposte_active = true
	_activate_swing(base_dmg * RIPOSTE_MULT, RIPOSTE_KNOCKBACK, 2.5, GS_HITBOX_SCALE[2], 0.34, true, GS_ACTIVE[2])
	var dir := _attack_forward()
	var origin := _attack_origin(dir)
	_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS, 26.0, 26.0, true)
	greatsword_swung.emit(2)
	attacked.emit()
	combo_attacked.emit(2, true, true)
	riposte_landed.emit(origin, dir)
	return true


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
	if _gs_time < 0.0:
		return false
	var lock_t := GS_LOCK[_gs_step]
	if _gs_is_charged_hit:
		lock_t = GS_CHARGE_LOCK
	elif _gs_is_dash_slash:
		lock_t = GS_DASH_LOCK
	elif _gs_roll_attack_kind == 1:
		lock_t = GS_ROLL_ATK_LOCK
	elif _gs_roll_attack_kind == 2:
		lock_t = GS_BACKSTEP_LUNGE_LOCK
	return _gs_time < lock_t


func is_gs_charging() -> bool:
	return _gs_charging


func is_gs_recovery() -> bool:
	if _gs_time < 0.0 or _gs_charging:
		return false
	return _gs_time >= gs_contact_time() + 0.10


func _black_asta_active() -> bool:
	var p := get_parent()
	if p == null:
		return false
	var sk := p.get_node_or_null("GreatswordSkills")
	return sk != null and sk.has_method(&"is_black_asta") and bool(sk.call(&"is_black_asta"))


func last_heavy_hit_enemy() -> bool:
	return _last_heavy_hit_enemy


## Đòn đang vung là bổ tụ lực (FX phóng to cung chém).
func gs_is_charged_hit() -> bool:
	return _gs_time >= 0.0 and _gs_is_charged_hit


func gs_contact_time() -> float:
	if _gs_is_charged_hit:
		return GS_CHARGE_CONTACT
	if _gs_is_dash_slash:
		return GS_DASH_CONTACT
	if _gs_roll_attack_kind == 1:
		return GS_ROLL_ATK_CONTACT
	if _gs_roll_attack_kind == 2:
		return GS_BACKSTEP_LUNGE_CONTACT
	return GS_CONTACT[_gs_step]


func _gs_chain_time() -> float:
	if _gs_is_charged_hit:
		return GS_CHARGE_LOCK
	if _gs_is_dash_slash:
		return GS_DASH_CHAIN
	if _gs_roll_attack_kind == 1:
		return GS_ROLL_ATK_CHAIN
	if _gs_roll_attack_kind == 2:
		return GS_BACKSTEP_LUNGE_CHAIN
	return GS_CHAIN[_gs_step]


## Nối với `rolled`, `knocked_down` của Player; cũng gọi khi ngã ragdoll, bay, đổi đồ, mở túi.
func cancel_swing() -> void:
	_gs_hold_armed = false
	if _gs_charging:
		_cancel_gs_charge()
	if _gs_time < 0.0:
		return
	_gs_time = -1.0
	_gs_queued = false
	_attack_buffer_left = 0.0
	_gs_is_charged_hit = false
	_gs_charge_release_tier = 0
	_gs_is_dash_slash = false
	_gs_roll_attack_kind = 0
	_assist = null
	_set_swing_rate(1.0)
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


func swing_rate() -> float:
	return _swing_rate


func _set_swing_rate(rate: float) -> void:
	if is_equal_approx(rate, _swing_rate):
		return
	_swing_rate = rate
	swing_rate_changed.emit(rate)


## Khóa chân để vung: có mục tiêu thì quay vào nó và lướt tới đúng tầm lúc chạm, không thì bước tới như cũ.
## `contact` và `lock_time` tính theo đồng hồ clip.
func _step_into_swing(lock_time: float, contact: float, step_time: float, step_speed: float,
		drag: float = -1.0) -> void:
	var rate := 1.0 if _gs_is_charged_hit else GS_WINDUP_RATE
	var real_lock := lock_time - contact * (1.0 - 1.0 / rate)
	_assist = null
	if player and player.is_inside_tree():
		var camera: Camera3D = (camera_rig as CameraRig).camera_node() if camera_rig is CameraRig else null
		_assist = StrikeAssist.find_target(player, camera, lock_on)
	if body:
		body.rotation.y = StrikeAssist.yaw_to(player.global_position, _assist.global_position) if _assist else _yaw
	if player == null or not player.has_method(&"begin_melee_swing"):
		return
	if _assist == null:
		player.call(&"begin_melee_swing", real_lock, step_time, step_speed, drag)
		return
	var distance := StrikeAssist.gap(player.global_position, _assist)
	# Đòn đà (lướt/lăn/lùi) giữ nguyên quãng trượt gốc, chỉ được kéo DÀI khi mục tiêu còn xa hơn thế.
	if drag > 0.0 and distance <= step_speed * step_speed / (2.0 * drag):
		player.call(&"begin_melee_swing", real_lock, step_time, step_speed, drag)
		return
	var plan := StrikeAssist.lunge(distance, contact / rate - GS_LUNGE_LEAD)
	player.call(&"begin_melee_swing", real_lock, step_time, plan.x, plan.y)
	greatsword_lunged.emit(distance)


func _greatsword() -> ItemData:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item if item != null and item.two_handed_heavy else null


func _try_greatsword() -> bool:
	if hitbox == null or (health and health.is_dead) or _gs_charging:
		return false
	if sword_guard and sword_guard.is_guarding():
		return false
	var rushing := player != null and player.has_method(&"is_rushing") and bool(player.call(&"is_rushing"))
	if _gs_time < 0.0 and not rushing and player != null \
			and player.has_method(&"in_roll_attack_window") and bool(player.call(&"in_roll_attack_window")):
		var on_floor := not (player is CharacterBody3D) or (player as CharacterBody3D).is_on_floor()
		var plunging := player.has_method(&"is_plunging") and bool(player.call(&"is_plunging"))
		if on_floor and not plunging:
			return _try_gs_roll_attack()
	if player and player.has_method(&"can_melee") and not bool(player.call(&"can_melee")):
		return false
	if _gs_time < 0.0 and rushing:
		return _try_gs_dash_slash()
	var step := 0
	if _gs_time >= 0.0:
		var chain_t := _gs_chain_time()
		if _gs_time < chain_t:
			_gs_queued = true  # bấm sớm: nối ngay khi tới lượt
			return false
		step = 1 if (_gs_is_dash_slash or _gs_roll_attack_kind > 0) else ((_gs_step + 1) % GS_CONTACT.size())
	return _start_swing(step)


func _try_gs_roll_attack() -> bool:
	var kind := int(player.call(&"roll_attack_kind")) if player.has_method(&"roll_attack_kind") else 0
	if kind != 1 and kind != 2:
		return false
	var cost := GS_BACKSTEP_LUNGE_STAMINA if kind == 2 else GS_ROLL_ATK_STAMINA
	if stamina and not stamina.try_use(cost):
		return false
	var consumed := int(player.call(&"consume_roll_attack")) if player.has_method(&"consume_roll_attack") else 0
	if consumed != 1 and consumed != 2:
		if stamina:
			stamina.restore(cost)
		return false
	if _active_left > 0.0:
		_end_swing_window()
	_gs_step = 0
	_gs_time = 0.0
	_gs_hit_done = false
	_gs_queued = false
	_gs_slammed = false
	_gs_hold_armed = false
	_gs_is_charged_hit = false
	_gs_charge_release_tier = 0
	_gs_is_dash_slash = false
	_gs_roll_attack_kind = consumed
	var lock_t := GS_BACKSTEP_LUNGE_LOCK if consumed == 2 else GS_ROLL_ATK_LOCK
	var step_time := GS_BACKSTEP_LUNGE_STEP_TIME if consumed == 2 else GS_ROLL_ATK_STEP_TIME
	var step_speed := GS_BACKSTEP_LUNGE_STEP_SPEED if consumed == 2 else GS_ROLL_ATK_STEP_SPEED
	var drag := GS_BACKSTEP_LUNGE_DRAG if consumed == 2 else GS_ROLL_ATK_DRAG
	var step_emit := 6 if consumed == 2 else 5
	var contact := GS_BACKSTEP_LUNGE_CONTACT if consumed == 2 else GS_ROLL_ATK_CONTACT
	_step_into_swing(lock_t, contact, step_time, step_speed, drag)
	greatsword_swung.emit(step_emit)
	return true


func _try_gs_dash_slash() -> bool:
	if stamina and not stamina.try_use(GS_DASH_STAMINA):
		return false
	if _active_left > 0.0:
		_end_swing_window()
	_gs_step = 0
	_gs_time = 0.0
	_gs_hit_done = false
	_gs_queued = false
	_gs_slammed = false
	_gs_hold_armed = false
	_gs_is_charged_hit = false
	_gs_charge_release_tier = 0
	_gs_is_dash_slash = true
	_gs_roll_attack_kind = 0
	_step_into_swing(GS_DASH_LOCK, GS_DASH_CONTACT, GS_DASH_STEP_TIME, GS_DASH_STEP_SPEED, GS_DASH_DRAG)
	greatsword_swung.emit(4)
	return true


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
	_gs_is_charged_hit = false
	_gs_charge_release_tier = 0
	_gs_is_dash_slash = false
	_gs_roll_attack_kind = 0
	_gs_hold_armed = (step == 0)
	_step_into_swing(GS_LOCK[step], GS_CONTACT[step], GS_STEP_TIME[step], GS_STEP_SPEED[step])
	greatsword_swung.emit(step)
	return true


func _gs_tier_for_time(t: float) -> int:
	if t >= GS_CHARGE_TIER_TIMES[2]:
		return 3
	if t >= GS_CHARGE_TIER_TIMES[1]:
		return 2
	return 1


func _start_gs_charge() -> void:
	_gs_hold_armed = false
	_gs_time = -1.0
	_gs_queued = false
	_attack_buffer_left = 0.0
	_gs_roll_attack_kind = 0
	if _active_left > 0.0:
		_end_swing_window()
	if player and player.has_method(&"cancel_melee_swing"):
		player.call(&"cancel_melee_swing")
	swing_cancelled.emit()
	_gs_charging = true
	_gs_charge_time = 0.0
	greatsword_charge_changed.emit(true)
	greatsword_charge_progress.emit(0.0, 1)


func _cancel_gs_charge() -> void:
	if not _gs_charging:
		return
	_gs_charging = false
	_gs_charge_time = 0.0
	_gs_charge_via_aim = false
	greatsword_charge_changed.emit(false)
	greatsword_charge_progress.emit(0.0, 0)


func _release_gs_charge() -> void:
	if not _gs_charging:
		return
	var tier := _gs_tier_for_time(_gs_charge_time)
	var cost := GS_CHARGE_STAMINA if _gs_charge_via_aim else maxf(GS_CHARGE_STAMINA - GS_STAMINA[0], 0.0)
	_gs_charging = false
	_gs_charge_time = 0.0
	_gs_charge_via_aim = false
	greatsword_charge_changed.emit(false)
	greatsword_charge_progress.emit(0.0, 0)
	if stamina and cost > 0.0 and not stamina.try_use(cost):
		return
	if _active_left > 0.0:
		_end_swing_window()
	_gs_step = 2
	_gs_time = 0.0
	_gs_hit_done = false
	_gs_queued = false
	_gs_slammed = false
	_gs_is_charged_hit = true
	_gs_charge_release_tier = tier
	_gs_is_dash_slash = false
	_gs_roll_attack_kind = 0
	_step_into_swing(GS_CHARGE_LOCK, GS_CHARGE_CONTACT, 0.22, 1.8)
	greatsword_swung.emit(2)


func _process_greatsword(delta: float) -> void:
	var item := _greatsword()
	if _gs_charging:
		if item == null or blocked or _casting or _spell_selected or _flying or (health and health.is_dead):
			_cancel_gs_charge()
			return
		_gs_charge_time += delta
		greatsword_charge_progress.emit(clampf(_gs_charge_time / GS_CHARGE_MAX, 0.0, 1.0), _gs_tier_for_time(_gs_charge_time))
		var hold_action := &"aim" if _gs_charge_via_aim else &"attack"
		if _gs_charge_time >= GS_CHARGE_MAX or not Input.is_action_pressed(hold_action):
			_release_gs_charge()
		return
	if _gs_time < 0.0:
		return
	if item == null or (health and health.is_dead) or _flying:
		cancel_swing()
		return
	var holding := _gs_hold_armed and Input.is_action_pressed(&"attack")  # giữ để tụ lực thì không tăng tốc
	_set_swing_rate(1.0 if (_gs_hit_done or holding or _gs_is_charged_hit) else GS_WINDUP_RATE)
	_gs_time += delta * _swing_rate
	if _gs_hold_armed and _gs_step == 0 and not _gs_is_dash_slash and not _gs_is_charged_hit and _gs_roll_attack_kind == 0:
		if Input.is_action_pressed(&"attack") and _gs_time >= GS_CHARGE_HOLD:
			if stamina == null or stamina.current >= maxf(GS_CHARGE_STAMINA - GS_STAMINA[0], 0.0):
				_start_gs_charge()
				return
		elif not Input.is_action_pressed(&"attack"):
			_gs_hold_armed = false
	var contact_t := gs_contact_time()
	if not _gs_hit_done and _gs_time >= contact_t:
		_gs_hit_done = true
		_land_swing(item, _gs_step)
	var slam_t := GS_CHARGE_SLAM if _gs_is_charged_hit else GS_SLAM_TIME
	if _gs_step == GS_CONTACT.size() - 1 and not _gs_slammed and _gs_time >= slam_t:
		_gs_slammed = true
		_slam_ground()
	var chain_t := _gs_chain_time()
	if _gs_finisher_hit and (_gs_step == GS_CONTACT.size() - 1 or _gs_is_charged_hit):
		chain_t = maxf(chain_t - 0.15, slam_t)
	if _gs_queued and _gs_time >= chain_t:
		var next_step := 1 if (_gs_is_dash_slash or _gs_roll_attack_kind > 0) else ((_gs_step + 1) % GS_CONTACT.size())
		_start_swing(next_step)
	elif _gs_time >= chain_t + GS_WINDOW:
		_gs_time = -1.0
		_assist = null
		_gs_is_charged_hit = false
		_gs_charge_release_tier = 0
		_gs_is_dash_slash = false
		_gs_roll_attack_kind = 0
		greatsword_combo_ended.emit()


func _land_swing(item: ItemData, step: int) -> void:
	_gs_finisher_hit = false
	var finisher := (step == GS_CONTACT.size() - 1) or _gs_is_charged_hit
	var tier_idx := clampi(_gs_charge_release_tier - 1, 0, GS_CHARGE_MULTS.size() - 1)
	var mult := GS_DAMAGE_MULT[step]
	var kb := GS_KNOCKBACK[step]
	var kb_up := 2.0 if finisher else 0.0
	var poise := GS_POISE[step]
	var active_dur := GS_ACTIVE[step]
	if _gs_is_charged_hit:
		mult = GS_CHARGE_MULTS[tier_idx]
		kb = GS_CHARGE_KNOCKBACK
		poise = GS_CHARGE_POISES[tier_idx]
	elif _gs_is_dash_slash:
		mult = GS_DASH_MULT
		kb = GS_DASH_KNOCKBACK
		poise = GS_DASH_POISE
	elif _gs_roll_attack_kind == 1:
		mult = GS_ROLL_ATK_MULT
		kb = GS_ROLL_ATK_KB
		kb_up = GS_ROLL_ATK_KB_UP
		poise = GS_ROLL_ATK_POISE
		active_dur = GS_ROLL_ATK_ACTIVE
	elif _gs_roll_attack_kind == 2:
		mult = GS_BACKSTEP_LUNGE_MULT
		kb = GS_BACKSTEP_LUNGE_KB
		kb_up = GS_BACKSTEP_LUNGE_KB_UP
		poise = GS_BACKSTEP_LUNGE_POISE
		active_dur = GS_BACKSTEP_LUNGE_ACTIVE
	var hb_scale := (GS_CHARGE_SCALES[tier_idx] + 0.20) if _gs_is_charged_hit else GS_HITBOX_SCALE[step]
	var black_asta := _black_asta_active()
	if black_asta:
		mult *= GreatswordSkills.BLACK_ASTA_DAMAGE_MULT
	_pending_bonus_poise = poise
	if (not finisher or _gs_is_dash_slash) and _hit_shape:
		var box := BoxShape3D.new()
		box.size = GS_SWEEP_SIZE
		_hit_shape.shape = box
		_hit_shape.position = GS_SWEEP_OFFSET
	_activate_swing(loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) * mult,
			kb, kb_up, hb_scale, 0.0, false, active_dur)
	if not finisher or _gs_is_dash_slash:
		var sdir := _attack_forward()
		var sorigin := _attack_origin(sdir)
		_sweep_debris_and_projectiles(sorigin, sdir, DEBRIS_SWEEP_RADIUS, 18.0, 16.0, black_asta)
	attacked.emit()
	combo_attacked.emit(step, finisher, false)


func _slam_ground() -> void:
	var dir := _attack_forward()
	var origin := _attack_origin(dir) + dir * (GS_SLAM_REACH - 1.4)
	var affect_proj := _gs_is_charged_hit or (_gs_step == GS_CONTACT.size() - 1)
	_last_heavy_hit_enemy = _gs_finisher_hit
	_sweep_debris_and_projectiles(origin, dir, DEBRIS_SWEEP_RADIUS, 22.0, 22.0, affect_proj)
	if _gs_is_charged_hit and _gs_charge_release_tier == 3:
		_launch_gs_blade_wave(origin, dir)
	heavy_smashed.emit(origin, dir, 1.0)


func _launch_gs_blade_wave(origin: Vector3, dir: Vector3) -> void:
	var flat_dir := Vector3(dir.x, 0.0, dir.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
	var space := hitbox.get_world_3d().direct_space_state if hitbox and hitbox.get_world_3d() else null
	var item := _greatsword()
	var base := item.damage if item else 18.0
	var dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, base) if loadout else base
	var hit_any := false
	if space:
		var box := BoxShape3D.new()
		box.size = Vector3(GS_WAVE_WIDTH, 2.4, GS_WAVE_RANGE)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.transform = Transform3D(Basis.looking_at(flat_dir, Vector3.UP), origin + flat_dir * (GS_WAVE_RANGE * 0.5))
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
			hit_any = true
			hb.hit(dmg, flat_dir * 10.0, player if player else self)
			var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
			if owner_node and owner_node.has_method(&"add_poise_damage"):
				owner_node.call(&"add_poise_damage", GS_WAVE_POISE)
	if hit_any:
		_last_heavy_hit_enemy = true
	greatsword_wave_launched.emit(origin, flat_dir)


func trigger_jump_slash(_target: Node3D = null) -> void:
	var item := _greatsword()
	if item == null or hitbox == null or (health and health.is_dead):
		return
	if _active_left > 0.0:
		_end_swing_window()
	_jump_slash_hit_pending = true
	_jump_slash_grounded_done = false
	_pending_bonus_poise = 20.0
	var dmg := loadout.stat(StatModifier.Stat.MELEE_DAMAGE, item.damage) * 1.25
	_activate_swing(dmg, 8.0, 0.0, 1.3, 0.25, false, 0.22)
	if player and is_inside_tree():
		var origin := player.global_position + Vector3.UP * 1.0
		for node in get_tree().get_nodes_in_group(&"boss_projectile"):
			if node is BossProjectile and is_instance_valid(node) and node.global_position.distance_to(origin) <= 2.8:
				(node as BossProjectile).shatter_by_clash(Color(0.88, 0.10, 0.22))
	greatsword_swung.emit(3)
	attacked.emit()
	combo_attacked.emit(0, false, false)


func _end_swing_window() -> void:
	_active_left = 0.0
	_jump_slash_hit_pending = false
	_jump_slash_grounded_done = false
	_gs_riposte_active = false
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
	var hit_any := false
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
			hit_any = true
			var away := hb.global_position - world_pos
			away.y = 0.0
			var dir := away.normalized() if away.length_squared() > 0.001 else Vector3.FORWARD
			hb.hit(dmg, dir * 13.0 + Vector3.UP * 2.5, player if player else self)
			var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
			if owner_node and owner_node.has_method(&"add_poise_damage"):
				owner_node.call(&"add_poise_damage", 36.0)
	_blast_radial_debris_and_props(world_pos, PLUNGE_RADIUS, dmg)
	_cooldown_left = 0.42
	_last_heavy_hit_enemy = hit_any
	heavy_smashed.emit(world_pos, Vector3.UP, clampf(fall_speed / 24.0, 0.9, 1.35))


func _activate_swing(dmg: float, kb: float, kb_up: float, hb_scale: float, cd: float, face_camera := true,
		duration := -1.0) -> void:
	hitbox.damage = dmg
	hitbox.knockback = kb
	hitbox.knockback_up = kb_up
	hitbox.scale = _hitbox_base_scale * hb_scale
	if body and face_camera:
		var assisted := _greatsword() != null and is_instance_valid(_assist)
		body.rotation.y = StrikeAssist.yaw_to(body.global_position, _assist.global_position) if assisted else _yaw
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
	if hb == null:
		return
	if is_swinging() or _gs_riposte_active:
		_gs_finisher_hit = true
	var owner_node := hb.health.get_parent() if hb.health else hb.get_parent()
	if _jump_slash_hit_pending and not _jump_slash_grounded_done:
		if owner_node and owner_node.has_method(&"register_jump_slash_hit"):
			_jump_slash_grounded_done = true
			owner_node.call(&"register_jump_slash_hit")
	if _greatsword() != null and (is_swinging() or _gs_riposte_active or _jump_slash_hit_pending):
		greatsword_hit.emit(hb, _gs_is_charged_hit or _gs_riposte_active or _jump_slash_hit_pending
				or _gs_step == GS_CONTACT.size() - 1)
	if rage and _greatsword() != null and (is_swinging() or _gs_riposte_active or _jump_slash_hit_pending):
		var gain := 25.0 if (_gs_is_charged_hit or _gs_riposte_active) else (
			18.0 if (_gs_step == 2 or _gs_is_dash_slash or _jump_slash_hit_pending or _gs_roll_attack_kind > 0) else 12.0)
		rage.add(gain)
	if _pending_bonus_poise <= 0.0:
		return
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
	var burst_col := Color(0.92, 0.12, 0.25) if _greatsword() != null else Color(1.0, 0.72, 0.25)
	var proj_col := Color(0.92, 0.12, 0.25) if _greatsword() != null else Color(1.0, 0.85, 0.35)
	for node in tree.get_nodes_in_group(&"destructible_prop"):
		if node is DestructibleProp and is_instance_valid(node):
			var prop := node as DestructibleProp
			if prop.is_intact() and prop.global_position.distance_to(center) <= radius + 1.2:
				prop.apply_impact(dmg, center, 15.0, burst_col)
	for node in tree.get_nodes_in_group(&"boss_projectile"):
		if node is BossProjectile and is_instance_valid(node):
			var p := node as BossProjectile
			if p.global_position.distance_to(center) <= radius:
				p.shatter_by_clash(proj_col)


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
	if _attack_buffer_left > 0.0:
		_attack_buffer_left = maxf(_attack_buffer_left - delta, 0.0)
		if _greatsword() != null and _gs_time < 0.0 and not _gs_charging:
			if try_attack():
				_attack_buffer_left = 0.0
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
