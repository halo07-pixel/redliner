class_name BossTactics
extends RefCounted
## Chiến thuật đối phó Player của một Boss: nối đòn, cắt ngang khi niệm, đòn trễ, chống thả diều.
## Giữ trạng thái riêng; `Boss` vẫn là nơi ra đòn và di chuyển.

const CHAIN_CHANCE := 0.72
## Người chơi niệm quá lâu chừng này thì Boss cắt ngang; sau đó nghỉ CAST_PUNISH_COOLDOWN.
const CAST_PUNISH_DELAY := 0.35
const CAST_PUNISH_COOLDOWN := 6.0
## Đạn đón đầu một phần để vẫn né được bằng cách đổi hướng.
const LEAD_STRENGTH := 0.6
const LEAD_MAX_YAW := deg_to_rad(20.0)
## Đòn trễ: giơ tay chậm lại rồi bung ở tốc độ thường DELAY_SNAP giây (theo clip) trước khi trúng.
const DELAY_CHANCE := 0.35
const DELAY_FACTOR := 0.55
const DELAY_SNAP := 0.3
## Chống thả diều: ở xa hơn KITE_DIST quá KITE_TIME thì Boss tăng tốc rồi dùng đòn áp sát.
const KITE_DIST := 9.0
const KITE_TIME := 4.0
const KITE_SPEED_MULT := 1.7
const KITE_MAX_SPEED := 7.5  ## Thấp hơn tốc độ chạy của người chơi (8) để vẫn thoát được.

var chained: bool = false
var cast_seen: float = 0.0
var punish_cd: float = 0.0
var windup_factor: float = 1.0
var kite_time: float = 0.0


## Đổi hồ sơ Boss. `chained` và `windup_factor` thuộc về đòn đang đánh, `begin_attack` tự đặt lại.
func reset() -> void:
	punish_cd = 0.0
	cast_seen = 0.0
	kite_time = 0.0


func begin_attack() -> void:
	chained = false
	cast_seen = 0.0
	windup_factor = 1.0


func tick(delta: float) -> void:
	punish_cd = maxf(punish_cd - delta, 0.0)


func track_kite(delta: float, dist: float) -> bool:
	kite_time = kite_time + delta if dist > KITE_DIST else 0.0
	return kite_time >= KITE_TIME


func kite_speed(speed: float) -> float:
	return minf(speed * KITE_SPEED_MULT, KITE_MAX_SPEED)


func try_gap_close(boss: Boss, ctx: BossAI.Context, target: Node3D, flat: Vector3) -> bool:
	var closer := BossAI.choose_skill(BossAI.gap_closers(boss.attacks), ctx, boss._last_attack,
		boss._repeat_count, boss._rng.randf())
	if closer == null:
		return false
	kite_time = 0.0
	boss._start_attack(closer, target, flat)
	return true


func try_punish_cast(boss: Boss, delta: float, ctx: BossAI.Context, target: Node3D, flat: Vector3) -> bool:
	cast_seen = cast_seen + delta if ctx.player_casting else 0.0
	if cast_seen < CAST_PUNISH_DELAY or punish_cd > 0.0 or not boss._is_facing(flat, 0.55):
		return false
	var chosen := BossAI.choose_interrupt(boss.attacks, ctx, boss._last_attack, boss._repeat_count, boss._rng.randf())
	if chosen == null:
		return false
	punish_cd = CAST_PUNISH_COOLDOWN
	boss._start_attack(chosen, target, flat)
	return true


## Chỉ nối một đòn: chuỗi 3 đòn có thể lấy gần hết máu người chơi.
func try_chain(boss: Boss, finished: BossAttack, target: Node3D, flat: Vector3, dist: float) -> bool:
	if finished == null or chained or target == null or boss._pending_enrage:
		return false
	var next := finished.follow_up
	if not BossAI.can_chain(next, boss.attacks, boss._build_ai_context(target, dist)) or boss._rng.randf() >= CHAIN_CHANCE:
		return false
	boss._start_attack(next, target, flat)
	chained = true
	return true


## Chỉ đòn cận chiến do Boss tự chọn mới được trễ; đòn cắt ngang và đòn nối giữ nhịp gốc.
func can_delay(a: BossAttack) -> bool:
	return a.melee_enabled and a.damage > 0.0 and a.hit_times[0] > DELAY_SNAP * 2.0  # đòn nhảy có mốc 0 nên tự bị loại


## Trả về true đúng khung hết giờ tay, để Boss trả animation về nhịp thường.
func end_delay(attack_time: float, first_hit_time: float) -> bool:
	if windup_factor >= 1.0 or attack_time < first_hit_time - DELAY_SNAP:
		return false
	windup_factor = 1.0
	return true
