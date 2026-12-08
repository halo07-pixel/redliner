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

var blocked: bool = false
var phase: int = Phase.IDLE
var level: int = 1
var charge_time: float = 0.0
## Kỹ năng đang dùng (null khi IDLE).
var active_skill: SpellSkill
## Chỉ đọc: góc chúc của phép (radian, dương = lên) và phép có đang ngắm trên không không.
var aim_pitch: float = 0.0
var aim_airborne: bool = false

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


func set_crouching(value: bool) -> void:
	_crouching = value


## Nối với `rolled`, `knocked_down`, `ragdoll_started` của Player.
func cancel(_ignored: Variant = null) -> void:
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
		_cooldowns[active_skill.id] = CANCEL_COOLDOWN
	_enter(Phase.IDLE)
	if was_charging:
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
	for slot in SkillBar.SLOT_COUNT:
		var action := "skill_%d" % (slot + 1)
		if not InputMap.has_action(action):
			continue
		if event.is_action_pressed(action):
			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_deny("Bấm vào cửa sổ game để khóa chuột, rồi bấm phím phép lại.")
				return
			try_cast_slot(slot)
			return
		if event.is_action_released(action) and slot == _active_slot:
			set_held(false)
			return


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
	if _crouching:
		_deny("Đứng dậy mới dùng được phép.")
		return false
	if health and health.is_dead:
		return false
	if stamina and skill.stamina_cost > 0.0 and stamina.current <= 0.0:
		_deny("Hết thể lực.")
		return false
	if skill.challenge and (challenge == null or RuneSequence.error_for(skill.sequence) != ""):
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
	aim_pitch = 0.0
	aim_airborne = false
	_enter(Phase.CAST)
	if skill.challenge:
		_enter(Phase.CHALLENGE)  # gõ được ngay, vòng phép mọc song song
		challenge.start(skill.sequence, skill.challenge)
	return true


func _tick_cooldowns(delta: float) -> void:
	for id: StringName in _cooldowns.keys():
		var left: float = _cooldowns[id] - delta
		if left <= 0.0:
			_cooldowns.erase(id)
		else:
			_cooldowns[id] = left


func _on_loadout_changed() -> void:
	if phase != Phase.IDLE and not loadout.can_cast():
		cancel()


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
				_enter(Phase.CHARGE if _held else Phase.RELEASE)
		Phase.CHARGE:
			charge_time += delta
			var new_level := skill.level_for_time(charge_time)
			if new_level != level:
				level = new_level
				phase_changed.emit(phase, level)
			charge_updated.emit(skill.progress_for_time(charge_time), level)
			if not _held or charge_time >= skill.max_hold_time:
				_enter(Phase.RELEASE)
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
			casting_changed.emit(true, skill.charge_move_speed if skill else 1.5)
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
	_enter(Phase.IDLE)


## Trên không: đang bay, hoặc lượt bắt đầu khi bay và còn đang rơi.
func _update_aim() -> void:
	aim_airborne = air_aim != null and (_is_flying() or (_cast_in_air and not air_aim.on_floor()))
	if not aim_airborne:
		aim_pitch = 0.0
		return
	var solution := air_aim.solve(beam_height)
	_aim_yaw = solution["yaw"]
	aim_pitch = solution["pitch"]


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
	_update_aim()
	var yaw := _aim_yaw if aim_airborne else _yaw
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
	released.emit(level, yaw)
	shake_requested.emit(0.03 + 0.025 * level, 0.35 + 0.1 * level)


func _spell_damage(skill: SpellSkill) -> float:
	var base := skill.damage_for(level)
	return loadout.stat(StatModifier.Stat.SPELL_DAMAGE, base) if loadout else base


func _on_yaw_changed(yaw: float) -> void:
	_yaw = yaw


func _on_damaged(_amount: float, _source: Node) -> void:
	if _is_winding_up():
		cancel()
