class_name SpellCaster
extends Node
## Máy trạng thái kỹ năng phép: bấm phím 1-5 (ô trên thanh phép) thi triển.
## Cần mặc gậy ở tay (Loadout.can_cast). Hồi chiêu tính riêng từng phép.
##   Có mini game:   IDLE -> CAST -> CHALLENGE -> (READY) -> RELEASE -> RECOVER -> IDLE
##   Nạp kiểu cũ:    IDLE -> CAST -> CHARGE -> RELEASE -> RECOVER -> IDLE (giữ phím để nạp)
## Chỉ chứa logic (thời gian, thể lực, sát thương). Hình ảnh nằm ở SpellRig, tư thế ở animator,
## rung camera ở CameraRig: tất cả chỉ nghe signal của node này.

enum Phase { IDLE, CAST, CHARGE, RELEASE, RECOVER, CHALLENGE, READY }

## Hồi chiêu ngắn của phép vừa bị hủy giữa chừng (giây).
const CANCEL_COOLDOWN := 0.5
## Tốc độ di chuyển tối thiểu khi đang gồng phép lúc bay (giữ không chiến mượt, không khựng đứng).
const AIR_CAST_MIN_SPEED := 4.8
## Điểm ngắm của Vạn Pháp Trận: cao so với chân mục tiêu, và khoảng cách phía trước khi chưa khóa ai (m).
const BARRAGE_TARGET_HEIGHT := 1.5
const BARRAGE_AIM_DISTANCE := 12.0

const SLASH_ROTATIONS: Array[float] = [0.0, 35.0, 90.0, -35.0]
const CLASH_MANA_REFUND := 5.0

signal phase_changed(phase: int, level: int)
## Mỗi khung vật lý lúc đang nạp: tiến độ 0..1 và cấp hiện tại.
signal charge_updated(progress: float, level: int)
## Lúc tia thật sự bắn ra. yaw = hướng bắn (radian).
signal released(level: int, yaw: float)
signal interrupted
## active = đang thi triển/nạp (nhân vật đi chậm, quay mặt theo camera); speed = tốc độ đi tối đa.
signal casting_changed(active: bool, speed: float)
signal shake_requested(strength: float, duration: float)
## Bấm Z nhưng không dùng được: lý do bằng tiếng Việt (giao diện hiện lên màn hình).
signal denied(reason: String)
## Mỗi chữ gõ đúng trong mini game.
signal beat
## Chữ tắt trước khi được bấm: phép hỏng.
signal fizzled
## Phép tác dụng lên bản thân gõ xong (không phát `released` nên không có tia).
signal buff_released(skill: SpellSkill, level: int)
## Ô phép đang chọn trên thanh 1-5 (-1 = không chọn, chuột trái về đánh gậy).
signal selected_slot_changed(slot: int)
signal mode_rotated(slash_deg: float, spread: bool)
signal clash_triggered(pos: Vector3, count: int)
signal riposte_cast(skill: SpellSkill, level: int)

@export var loadout: Loadout
## Chạy lượt gõ chuỗi cho phép có `challenge`.
@export var challenge: CastChallenge
@export var skill_bar: SkillBar
@export var stamina: Stamina
@export var mana: Mana
@export var health: Health
## Node xoay mặt nhân vật (Body).
@export var body: Node3D
@export var camera_rig: Node
@export var beam_hitbox: Hitbox
@export var beam_shape: CollisionShape3D
## Độ cao (so với chân) và độ lùi của hộp sát thương so với Body.
@export var beam_height: float = 1.2
## Phép bay: đang bay thì bấm lại phím để tắt, phép khác bị từ chối.
@export var flight: FlightController
## Ngắm chéo khi ở trên không. Không gán thì luôn bắn ngang.
@export var air_aim: FlightAim
## Khóa mục tiêu: Vạn Pháp Trận bay về mục tiêu đang khóa (không khóa thì ngắm thẳng phía trước).
@export var lock_on: LockOn
## Bộ thực thi 5 phép nguyên tố (NOVA, STRIKE, SLASH, PRISON, SIPHON).
@export var elemental: ElementalArsenal
@export var barrier: Barrier
## Đàn vòng phép của phép BARRAGE. Mỗi `bolt_hit` gây sát thương qua Hurtbox.
@export var barrage: BarrageRig:
	set(value):
		if barrage and barrage.bolt_hit.is_connected(_on_bolt_hit):
			barrage.bolt_hit.disconnect(_on_bolt_hit)
		barrage = value
		if barrage:
			barrage.bolt_hit.connect(_on_bolt_hit)

## Chế độ RUNE cho phép 1-5 (tạm tắt mặc định, bật bằng công tắc trong menu Tab). Phím F vẫn dùng RUNE.
@export var rune_enabled: bool = false
## Chế độ RUNE toàn Z: mọi phép gõ chuỗi chỉ gồm phím Z (độ dài giữ nguyên). Chỉ đổi chuỗi đem ra gõ,
## không sửa dữ liệu phép. Đổi giữa chừng thì áp từ lượt niệm sau. Bật bằng menu Tab (PauseMenu).
var all_z: bool = true
var blocked: bool = false
var selected_slot: int = -1
var phase: int = Phase.IDLE
var level: int = 1
var charge_time: float = 0.0
## Kỹ năng đang dùng (null khi IDLE).
var active_skill: SpellSkill
## Chỉ đọc: góc chúc của phép (radian, dương = lên) và phép có đang ngắm trên không không.
var aim_pitch: float = 0.0
var aim_airborne: bool = false
## Lượt thi triển hiện tại bắt đầu lúc đang bay (đặt trong `begin`, chỉ đọc bên ngoài). SpellRig bỏ các vòng
## lớn khi cờ này bật; AirCastRig vẽ vòng cổ tay thay thế.
var air_cast: bool = false
var slash_angle_index: int = 0
var slash_angle_deg: float = 0.0
var spread_mode: bool = false

var _held: bool = false
var _phase_time: float = 0.0
var _fired: bool = false
var _hit_left: float = 0.0
var _cooldowns: Dictionary = {}  # id phép -> giây hồi chiêu còn lại
var _active_slot: int = -1
var _lock_left: float = 0.0
var _crouching: bool = false
var _down: bool = false
var _yaw: float = 0.0
## Cấp đã gõ ra, đang chờ vòng mọc đủ `cast_time` (0 = chưa gõ xong).
var _pending_level: int = 0
## Phép đã cất cánh: hồi chiêu của nó tính từ lúc bay kết thúc.
var _flight_skill: SpellSkill
var _aim_yaw: float = 0.0
## Lượt này bắt đầu lúc đang bay: hết giờ giữa chừng vẫn ngắm được khi đang rơi.
var _cast_in_air: bool = false
## Ngắm hút nhẹ về mục tiêu (LockOn hoặc AimAssist khi giữ chuột phải) dù đang đứng đất.
var _has_aim_target: bool = false
## Cấp đàn vòng đang dựng (0 = chưa dựng), để chỉ dựng lại khi lên cấp.
var _barrage_level: int = 0


func _ready() -> void:
	if camera_rig and camera_rig.has_signal(&"yaw_changed"):
		camera_rig.connect(&"yaw_changed", _on_yaw_changed)
	if health:
		health.damaged.connect(_on_damaged)
	if loadout:
		loadout.changed.connect(_on_loadout_changed)
	if challenge:
		challenge.glyph_hit.connect(_on_glyph_hit)
		challenge.finished.connect(_on_challenge_finished)
	if flight:
		flight.ended.connect(_on_flight_ended)
	if skill_bar:
		skill_bar.changed.connect(_on_skill_bar_changed)


## Menu tạm dừng không dừng đồng hồ thực của mini game, nên phải hủy lượt gõ (và phép đang chờ ngắm).
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and (phase == Phase.CHALLENGE or phase == Phase.READY):
		cancel()


# ------------------------------------------------------------ nối từ bên ngoài (signal)
## Nối với `opened` của InventoryUI: mở túi đồ thì hủy phép.
func set_blocked(value: bool) -> void:
	blocked = value
	if value:
		cancel()


## Nối từ PauseMenu.all_z_changed.
func set_all_z(value: bool) -> void:
	all_z = value


## Nối từ PauseMenu.rune_enabled_changed.
func set_rune_enabled(value: bool) -> void:
	rune_enabled = value


func set_crouching(value: bool) -> void:
	_crouching = value


## Nối với `rolled`, `knocked_down`, `ragdoll_started` của Player.
func cancel(_ignored: Variant = null, full_cooldown: bool = false) -> void:
	if phase == Phase.IDLE:
		return
	var was_charging := _is_winding_up()
	_held = false
	_pending_level = 0
	if challenge:
		challenge.abort()
	if beam_hitbox:
		beam_hitbox.deactivate()
	_hit_left = 0.0
	if active_skill:
		_cooldowns[active_skill.id] = maxf(active_skill.cooldown, CANCEL_COOLDOWN) if full_cooldown else CANCEL_COOLDOWN
	_enter(Phase.IDLE)
	if was_charging:
		_dismiss_barrage()
		interrupted.emit()


## Nối với `rolled`: lăn thì hủy phép và khóa ngắn.
func on_rolled() -> void:
	_lock_left = 0.6
	cancel()


func on_knocked_down() -> void:
	_down = true
	cancel()


func on_ragdoll(_velocity: Vector3) -> void:
	_down = true
	cancel()


func on_recovered() -> void:
	_down = false


# ------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	if item != null and item.two_handed_heavy:
		return
	for slot in SkillBar.SLOT_COUNT:
		var action := "skill_%d" % (slot + 1)
		if not InputMap.has_action(action):
			continue
		if event.is_action_pressed(action):
			select_slot(slot)
			get_viewport().set_input_as_handled()
			return
	if selected_slot < 0:
		return
	if event.is_action_pressed(&"spell_rotate"):
		rotate_spell_mode(1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _is_aiming() or phase in [Phase.CAST, Phase.CHARGE, Phase.CHALLENGE, Phase.READY]:
				rotate_spell_mode(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				get_viewport().set_input_as_handled()
				return
	if event.is_action_pressed(&"attack"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			return
		try_cast_slot(selected_slot)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_released(&"attack"):
		set_held(false)


func rotate_spell_mode(step: int = 1) -> void:
	slash_angle_index = posmod(slash_angle_index + step, SLASH_ROTATIONS.size())
	slash_angle_deg = SLASH_ROTATIONS[slash_angle_index]
	spread_mode = not spread_mode
	if barrage and barrage.has_method(&"set_spread_mode"):
		barrage.call(&"set_spread_mode", spread_mode)
	mode_rotated.emit(slash_angle_deg, spread_mode)


## Chọn / bỏ chọn ô phép `slot` (0-4). Bấm lại đúng ô đang chọn thì bỏ chọn (chuột trái về đánh gậy).
func select_slot(slot: int) -> bool:
	if blocked or _down or phase != Phase.IDLE:
		return false
	if slot < 0 or slot >= SkillBar.SLOT_COUNT:
		_set_selected_slot(-1)
		return false
	if selected_slot == slot:
		_set_selected_slot(-1)
		return false
	var skill: SpellSkill = skill_bar.skill_at(slot) if skill_bar else null
	if skill == null:
		_deny("Ô phép trống.")
		return false
	_set_selected_slot(slot)
	return true


func _set_selected_slot(slot: int) -> void:
	if selected_slot == slot:
		return
	selected_slot = slot
	selected_slot_changed.emit(slot)


func _on_skill_bar_changed() -> void:
	if selected_slot >= 0 and (skill_bar == null or skill_bar.skill_at(selected_slot) == null):
		_set_selected_slot(-1)


## Bấm ô phép `slot` (0-4). Ô rỗng thì báo lý do; còn lại như `begin`.
func try_cast_slot(slot: int) -> bool:
	if phase == Phase.READY and slot == _active_slot:
		_enter(Phase.RELEASE)
		return true
	var skill: SpellSkill = skill_bar.skill_at(slot) if skill_bar else null
	if _is_flying() and skill and skill.effect_kind == SpellSkill.EffectKind.SELF_BUFF:
		flight.stop(FlightController.Reason.TOGGLED)
		return true
	var started := begin(skill)
	if started:
		_active_slot = slot
	return started


## Thời gian hồi chiêu còn lại (giây) của phép `id`; 0 nếu dùng được.
func cooldown_left(id: StringName) -> float:
	return _cooldowns.get(id, 0.0)


func reset_cooldowns() -> void:
	_cooldowns.clear()
	_lock_left = 0.0


## Bắt đầu thi triển. Trả về false nếu không được (đang bận, hết mana, chưa mặc gậy, ...).
## Các lý do người chơi có thể sửa được thì báo qua `denied`; còn lại (đang hồi chiêu, đang bị chặn) im lặng.
func begin(skill: SpellSkill) -> bool:
	if phase != Phase.IDLE:
		return false
	if skill == null:
		_deny("Ô phép trống.")
		return false
	if _is_flying() and flight.is_sustaining():
		_deny("Đang gia hạn bay.")
		return false
	if loadout and not loadout.can_cast():
		_deny("Cần mặc gậy ở tay (mở túi T) để dùng phép.")
		return false
	if blocked or _down or cooldown_left(skill.id) > 0.0 or _lock_left > 0.0:
		return false
	if _is_barrage(skill) and barrage and barrage.is_busy():
		return false  # đàn vòng trước còn đang bắn hoặc đang tan
	if _crouching:
		_deny("Đứng dậy mới dùng được phép.")
		return false
	if health and health.is_dead:
		return false
	if stamina and skill.stamina_cost > 0.0 and stamina.current <= 0.0:
		_deny("Hết thể lực.")
		return false
	if _use_challenge(skill) and (challenge == null or RuneSequence.error_for(skill.sequence) != ""):
		_deny("Phép này đang lỗi chuỗi phím.")
		return false
	if mana and not mana.try_use(skill.mana_cost):
		_deny("Hết mana.")
		return false
	if stamina:
		stamina.try_use(skill.stamina_cost)
	active_skill = skill
	_held = true
	level = 1
	charge_time = 0.0
	_fired = false
	_pending_level = 0
	_cast_in_air = _is_flying()
	air_cast = _cast_in_air
	aim_pitch = 0.0
	aim_airborne = false
	_barrage_level = 0
	if skill.effect_kind != SpellSkill.EffectKind.SELF_BUFF and barrier and barrier.consume_riposte():
		level = maxi(level, 2)
		_pending_level = level
		if _is_barrage(skill):
			_summon_barrage(level)
		_enter(Phase.RELEASE)
		riposte_cast.emit(skill, level)
		return true
	_enter(Phase.CAST)
	if _use_challenge(skill):
		_enter(Phase.CHALLENGE)  # gõ được ngay, vòng phép mọc song song
		challenge.start(RuneSequence.effective(skill.sequence, all_z), skill.challenge)
		_summon_barrage(1)
	else:
		_summon_barrage(1)
	return true


func _use_challenge(skill: SpellSkill) -> bool:
	return rune_enabled and skill != null and skill.challenge != null


func _tick_cooldowns(delta: float) -> void:
	for id: StringName in _cooldowns.keys():
		var left: float = _cooldowns[id] - delta
		if left <= 0.0:
			_cooldowns.erase(id)
		else:
			_cooldowns[id] = left


func _on_loadout_changed() -> void:
	if not loadout.can_cast():
		if phase != Phase.IDLE:
			cancel()
		if selected_slot >= 0:
			_set_selected_slot(-1)


func _deny(reason: String) -> void:
	push_warning("Phép: " + reason)
	denied.emit(reason)


## Giữ / nhả phím.
func set_held(value: bool) -> void:
	_held = value


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để kiểm thử bằng cách gọi trực tiếp.
func tick(delta: float) -> void:
	_tick_cooldowns(delta)
	_lock_left = maxf(_lock_left - delta, 0.0)
	if phase == Phase.IDLE or active_skill == null:
		return
	var skill := active_skill
	if not _fired:
		_update_aim()
	match phase:
		Phase.CAST:
			_phase_time += delta
			if _phase_time >= skill.cast_time:
				if _held:
					_enter(Phase.CHARGE)
				else:
					_enter(Phase.READY if skill.ready_hold else Phase.RELEASE)
		Phase.CHARGE:
			charge_time += delta
			var new_level := skill.level_for_time(charge_time)
			if new_level != level:
				level = new_level
				_summon_barrage(level)
				phase_changed.emit(phase, level)
			charge_updated.emit(skill.progress_for_time(charge_time), level)
			if charge_time >= skill.max_hold_time:
				_enter(Phase.RELEASE)
			elif not _held:
				_enter(Phase.READY if skill.ready_hold else Phase.RELEASE)
		Phase.CHALLENGE:
			_phase_time += delta
			if _pending_level > 0 and _phase_time >= skill.cast_time:
				_finish_challenge()
		Phase.READY:
			_phase_time += delta
			if _phase_time >= skill.max_hold_time:
				_enter(Phase.RELEASE)
		Phase.RELEASE:
			_phase_time += delta
			if not _fired and _phase_time >= skill.fire_delay:
				_fire(skill)
			if _hit_left > 0.0:
				_hit_left -= delta
				if _hit_left <= 0.0 and beam_hitbox:
					beam_hitbox.deactivate()
			if _phase_time >= skill.release_time:
				_enter(Phase.RECOVER)
		Phase.RECOVER:
			_phase_time += delta
			if _phase_time >= skill.recover_time:
				_cooldowns[skill.id] = skill.cooldown
				_enter(Phase.IDLE)


func _enter(next: int) -> void:
	phase = next
	_phase_time = 0.0
	var skill := active_skill
	match next:
		Phase.CAST, Phase.CHARGE, Phase.CHALLENGE, Phase.READY:
			var move_speed := skill.charge_move_speed if skill else 1.5
			if _is_flying():
				move_speed = maxf(move_speed, AIR_CAST_MIN_SPEED)
			casting_changed.emit(true, move_speed)
		Phase.RELEASE:
			casting_changed.emit(true, 0.0)
		Phase.RECOVER:
			casting_changed.emit(true, 1.5)
		Phase.IDLE:
			casting_changed.emit(false, 0.0)
	phase_changed.emit(next, level)


# ------------------------------------------------------------ mini game
## Lên cấp phải phát `phase_changed(CHARGE)` TRƯỚC `charge_updated` thì vòng phép mới xung.
func _on_glyph_hit(index: int, _ratio: float) -> void:
	if phase != Phase.CHALLENGE:
		return
	beat.emit()
	var projected := challenge.projected_level()
	if projected > level:
		level = projected
		_summon_barrage(level)
		phase_changed.emit(Phase.CHARGE, level)
	var total := RuneSequence.normalize(active_skill.sequence).length()
	charge_updated.emit(float(index + 1) / total, level)


func _on_challenge_finished(result: ChallengeResult) -> void:
	if phase != Phase.CHALLENGE:
		return  # kết quả đến trễ
	if result.level <= 0:
		_fail_spell()
		return
	level = result.level
	_summon_barrage(level)
	_pending_level = result.level
	if _phase_time >= active_skill.cast_time:
		_finish_challenge()


func _finish_challenge() -> void:
	_pending_level = 0
	_enter(Phase.READY if active_skill.ready_hold else Phase.RELEASE)


## Hỏng: mana đã tốn không hoàn, hồi chiêu nhân lên và khóa thi triển một lúc.
func _fail_spell() -> void:
	var profile := active_skill.challenge
	_cooldowns[active_skill.id] = active_skill.cooldown * profile.fizzle_cooldown_multiplier
	_lock_left = maxf(_lock_left, profile.fizzle_lock_time)
	fizzled.emit()
	_dismiss_barrage()
	_enter(Phase.IDLE)


## Trên không hoặc đang ngắm có mục tiêu (LockOn / AimAssist khi giữ chuột phải).
func _update_aim() -> void:
	var aiming := _is_aiming()
	aim_airborne = air_aim != null and (_is_flying() or (_cast_in_air and not air_aim.on_floor()))
	_has_aim_target = false
	if air_aim == null:
		aim_pitch = 0.0
		return
	if aim_airborne:
		var solution := air_aim.solve(beam_height, aiming)
		_aim_yaw = solution["yaw"]
		aim_pitch = solution["pitch"]
		return
	if aiming or (lock_on != null and is_instance_valid(lock_on.target)):
		var target := _assisted_target(aiming)
		if target:
			var chest := (body.global_position if body else Vector3.ZERO) + Vector3.UP * beam_height
			var angles := FlightAim.angles_to(chest, CameraRig.lock_point_of(target))
			_aim_yaw = angles.x
			aim_pitch = angles.y
			_has_aim_target = true
			return
	aim_pitch = 0.0


func _is_aiming() -> bool:
	return camera_rig != null and camera_rig.has_method(&"is_aiming") and bool(camera_rig.call(&"is_aiming"))


func _assisted_target(use_assist: bool) -> Node3D:
	if lock_on and is_instance_valid(lock_on.target):
		return lock_on.target
	if not use_assist or camera_rig == null or not camera_rig.has_method(&"camera_node"):
		return null
	var cam := camera_rig.call(&"camera_node") as Camera3D
	return AimAssist.find_target(cam, get_tree() if is_inside_tree() else null, lock_on)


## Đang thi triển, gõ chuỗi hoặc chờ ngắm (chưa bắn): bị đánh hay hủy thì tính là bị ngắt.
func is_winding_up() -> bool:
	return _is_winding_up()


## Các pha trước khi bắn: bị đánh hay hủy thì tính là bị ngắt.
func _is_winding_up() -> bool:
	return phase in [Phase.CAST, Phase.CHARGE, Phase.CHALLENGE, Phase.READY]


func _is_flying() -> bool:
	return flight != null and flight.is_flying()


func _on_flight_ended(_reason: int) -> void:
	if _flight_skill:
		_cooldowns[_flight_skill.id] = _flight_skill.cooldown
		_flight_skill = null


func _fire(skill: SpellSkill) -> void:
	_fired = true
	if skill.effect_kind == SpellSkill.EffectKind.SELF_BUFF:
		_flight_skill = skill
		_enter(Phase.IDLE)
		buff_released.emit(skill, level)
		return
	if skill.effect_kind == SpellSkill.EffectKind.BARRAGE:
		_fire_barrage()
		return
	if skill.effect_kind >= SpellSkill.EffectKind.NOVA:
		_update_aim()
		var elemental_yaw := _aim_yaw if (aim_airborne or _has_aim_target) else _yaw
		if body:
			body.rotation.y = elemental_yaw
		if elemental:
			elemental.execute(skill, level, elemental_yaw, aim_pitch, slash_angle_deg, spread_mode)
		shake_requested.emit(0.03 + 0.025 * level, 0.3 + 0.08 * level)
		return
	_update_aim()
	var yaw := _aim_yaw if (aim_airborne or _has_aim_target) else _yaw
	if body:
		body.rotation.y = yaw
	var length := skill.length_for(level)
	var width := skill.width_for(level)
	if beam_hitbox:
		beam_hitbox.damage = _spell_damage(skill)
		beam_hitbox.knockback = skill.knockback_for(level)
		var along := Basis(Vector3.RIGHT, aim_pitch) * Vector3(0.0, 0.0, -length * 0.5 - 0.6)
		beam_hitbox.position = Vector3(0.0, beam_height, 0.0) + along
		beam_hitbox.rotation = Vector3(aim_pitch, 0.0, 0.0)
		if beam_shape and beam_shape.shape is BoxShape3D:
			(beam_shape.shape as BoxShape3D).size = Vector3(width, 2.4, length)
		beam_hitbox.activate()
		_hit_left = skill.hit_time
	_clash_projectiles_along_beam(yaw, aim_pitch, length, width, skill.color_main)
	released.emit(level, yaw)
	shake_requested.emit(0.03 + 0.025 * level, 0.35 + 0.1 * level)


# ------------------------------------------------------------ Vạn Pháp Trận
func _is_barrage(skill: SpellSkill) -> bool:
	return skill != null and skill.effect_kind == SpellSkill.EffectKind.BARRAGE


## Dựng (hoặc dựng lại khi lên cấp) đàn vòng cho phép BARRAGE đang niệm.
func _summon_barrage(for_level: int) -> void:
	if barrage == null or not _is_barrage(active_skill) or for_level == _barrage_level:
		return
	_barrage_level = for_level
	if barrage.has_method(&"set_airborne"):
		barrage.call(&"set_airborne", air_cast)
	barrage.summon(for_level, randi())
	if barrage.has_method(&"set_target_getter"):
		barrage.call(&"set_target_getter", _barrage_target)


func _dismiss_barrage() -> void:
	if barrage and _is_barrage(active_skill):
		barrage.dismiss()


func _fire_barrage() -> void:
	if barrage:
		if barrage.has_method(&"set_spread_mode"):
			barrage.call(&"set_spread_mode", spread_mode)
		barrage.unleash(_barrage_target)


func _clash_projectiles_along_beam(yaw: float, pitch: float, length: float, width: float, color: Color) -> void:
	var tree := get_tree() if is_inside_tree() else null
	if tree == null or body == null:
		return
	var dir := Basis.from_euler(Vector3(pitch, yaw, 0.0)) * Vector3.FORWARD
	var start := body.global_position + Vector3.UP * beam_height + dir * 0.6
	var hit_radius := width * 0.72 + 0.5
	var clashed := 0
	var last_pos := start
	for node in tree.get_nodes_in_group(&"boss_projectile"):
		if not (node is BossProjectile) or not is_instance_valid(node):
			continue
		var p := node as BossProjectile
		var rel := p.global_position - start
		var t := clampf(rel.dot(dir), 0.0, length)
		var closest := start + dir * t
		if closest.distance_to(p.global_position) <= hit_radius + p.radius:
			last_pos = p.global_position
			p.shatter_by_clash(color)
			clashed += 1
	if clashed > 0:
		if mana:
			mana.refund(CLASH_MANA_REFUND * float(clashed))
		clash_triggered.emit(last_pos, clashed)


## Điểm đích toàn cục, được rig hỏi mỗi khung.
func _barrage_target() -> Vector3:
	var target := _assisted_target(_is_aiming())
	if target:
		return CameraRig.lock_point_of(target)
	var origin := body.global_position if body else Vector3.ZERO
	var forward := Basis.from_euler(Vector3(aim_pitch, _yaw, 0.0)) * Vector3.FORWARD
	return origin + forward * BARRAGE_AIM_DISTANCE + Vector3.UP * BARRAGE_TARGET_HEIGHT


## Mũi đạn trúng một Hurtbox: sát thương theo SPELL_DAMAGE như phép khác, không đẩy lùi.
func _on_bolt_hit(_index: int, _position: Vector3, damage: float, hurtbox: Object) -> void:
	var target := hurtbox as Hurtbox
	if target == null:
		return
	var amount := loadout.stat(StatModifier.Stat.SPELL_DAMAGE, damage) if loadout else damage
	target.hit(amount, Vector3.ZERO, body)


func _spell_damage(skill: SpellSkill) -> float:
	var base := skill.damage_for(level)
	return loadout.stat(StatModifier.Stat.SPELL_DAMAGE, base) if loadout else base


func _on_yaw_changed(yaw: float) -> void:
	_yaw = yaw


func _on_damaged(_amount: float, _source: Node) -> void:
	if _is_winding_up():
		cancel(null, true)
