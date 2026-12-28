class_name WardCaster
extends Node
## Ô phòng thủ (phím F): dựng Thất Tinh Kết Giới cấp 1 ngay, rồi mở một lượt gõ RUNE ngắn (2-3 chữ) để gia cố lên cấp 2/3.
## F cũng hủy phép đang niệm. Không dùng được khi ngã, ragdoll, lăn, mở túi, đang chết, đang hồi chiêu hoặc kết giới còn.
## Hồi chiêu tính từ lúc kết giới hết giờ hoặc vỡ. Chỉ chứa logic: hình ảnh ở WardRig, hút đòn ở Barrier.

signal denied(reason: String)

const MANA_COST := 25.0
const COOLDOWN := 8.0
## Lăn khóa ngắn (giây), khớp roll_duration của Player.
const ROLL_LOCK := 0.6
const ACTION := &"defense"

@export var barrier: Barrier
@export var mana: Mana
@export var health: Health
## Node CastChallenge riêng của ô F (không dùng chung với SpellCaster hay phép bay).
@export var challenge: CastChallenge
## Có thì F hủy phép đang niệm.
@export var spell_caster: SpellCaster
@export var loadout: Loadout
## Chuỗi 2-3 phím gia cố và độ khó của nó.
@export var sequence: String = "CXZ"
@export var profile: ChallengeProfile

var _cooldown: float = 0.0
var _lock_left: float = 0.0
var _down: bool = false
var _blocked: bool = false
var _reinforcing: bool = false


func _ready() -> void:
	if barrier:
		barrier.expired.connect(_on_barrier_ended)
		barrier.broken.connect(_on_barrier_ended)
	if challenge:
		challenge.finished.connect(_on_challenge_finished)
		challenge.aborted.connect(_on_challenge_aborted)
	if health:
		health.died.connect(abort_reinforce)


## Menu tạm dừng không dừng đồng hồ thực của mini game, nên phải hủy lượt gõ.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		abort_reinforce()


func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION) or not event.is_action_pressed(ACTION):
		return
	if _is_heavy_weapon():
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_deny("Bấm vào cửa sổ game để khóa chuột, rồi bấm F lại.")
		return
	try_use(true)


func _physics_process(delta: float) -> void:
	tick(delta)


## Tách khỏi _physics_process để test.
func tick(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_lock_left = maxf(_lock_left - delta, 0.0)


func cooldown_left() -> float:
	return _cooldown


func reset_cooldown() -> void:
	_cooldown = 0.0
	_lock_left = 0.0
	abort_reinforce()


func is_reinforcing() -> bool:
	return _reinforcing


## Bấm F. Trả về true nếu kết giới đã dựng. Điều kiện sai thì im lặng, riêng thiếu mana thì báo lý do.
func try_use(allow_parry: bool = false) -> bool:
	if not _can_use():
		return false
	if mana and not mana.try_use(MANA_COST):
		_deny("Hết mana.")
		return false
	if spell_caster and spell_caster.is_winding_up():
		spell_caster.cancel()
	barrier.raise(1, allow_parry)
	if challenge:
		_reinforcing = true
		challenge.start(sequence, profile)
	return true


## Hủy lượt gõ gia cố (kết giới giữ nguyên ở cấp hiện tại).
func abort_reinforce() -> void:
	if challenge and _reinforcing:
		challenge.abort()
	_reinforcing = false


func set_blocked(value: bool) -> void:
	_blocked = value
	if value:
		abort_reinforce()


## Nối với `rolled` của Player: lăn khóa ngắn và hủy lượt gõ.
func on_rolled() -> void:
	_lock_left = ROLL_LOCK
	abort_reinforce()


func on_knocked_down() -> void:
	_down = true
	abort_reinforce()


func on_ragdoll(_velocity: Vector3) -> void:
	_down = true
	abort_reinforce()


func on_recovered() -> void:
	_down = false


func _is_heavy_weapon() -> bool:
	var item: ItemData = loadout.main_weapon() if loadout else null
	return item != null and item.two_handed_heavy


func _can_use() -> bool:
	if _is_heavy_weapon():
		return false
	if barrier == null or barrier.is_up() or _reinforcing:
		return false
	if _blocked or _down or _lock_left > 0.0 or _cooldown > 0.0:
		return false
	return health == null or not health.is_dead


func _on_barrier_ended() -> void:
	_cooldown = COOLDOWN
	abort_reinforce()


func _on_challenge_finished(result: ChallengeResult) -> void:
	if not _reinforcing:
		return
	_reinforcing = false
	if barrier:
		barrier.upgrade(result.level)


func _on_challenge_aborted() -> void:
	_reinforcing = false


func _deny(reason: String) -> void:
	denied.emit(reason)
