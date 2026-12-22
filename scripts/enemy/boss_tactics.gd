class_name BossTactics
extends RefCounted
## Chiến thuật đối phó Player của một Boss: nối đòn, cắt ngang khi niệm, đòn trễ, chống thả diều,
## và (Thiết Khôi) phạt nấp cột: đi tới đập vỡ cột người chơi đang nấp rồi phát sóng xung kích.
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
## Nấp sau cột (cách mép cột không quá HIDE_NEAR) đủ HIDE_DELAY thì Thiết Khôi đi phá cột đó.
const HIDE_DELAY := 2.0
const HIDE_NEAR := 4.0
const HIDE_RAY_HEIGHT := 1.2
const SMASH_MAX_PER_FIGHT := 3
const SMASH_COOLDOWN := 15.0
const SMASH_REACH := 4.2  ## Tâm Boss tới tâm cột thì vung chuỳ.
const SMASH_STEER_DIST := 7.0  ## Xa hơn thì né vật cản; gần hơn thì đi thẳng vào cột.
const SMASH_GIVE_UP := 6.0
const SMASH_ATTACK := &"slam"
const SMASH_SHOCK_DAMAGE := 18.0
const SMASH_SHOCK_SPEED := 11.0

var chained: bool = false
var cast_seen: float = 0.0
var punish_cd: float = 0.0
var windup_factor: float = 1.0
var kite_time: float = 0.0
var hide_time: float = 0.0
var smash_count: int = 0
var smash_cd: float = 0.0
var hunting: DestructibleProp  ## Cột Boss đang đi tới
var smashing: DestructibleProp  ## Cột sẽ vỡ khi đòn đang đánh tới mốc trúng
var _hunt_time: float = 0.0


## Đổi hồ sơ Boss. `chained` và `windup_factor` thuộc về đòn đang đánh, `begin_attack` tự đặt lại.
func reset() -> void:
	punish_cd = 0.0
	cast_seen = 0.0
	kite_time = 0.0
	hide_time = 0.0
	smash_count = 0
	smash_cd = 0.0
	hunting = null
	smashing = null


func begin_attack() -> void:
	chained = false
	cast_seen = 0.0
	windup_factor = 1.0
	smashing = null


func tick(delta: float) -> void:
	punish_cd = maxf(punish_cd - delta, 0.0)
	smash_cd = maxf(smash_cd - delta, 0.0)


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


## Đếm thời gian nấp ở mọi trạng thái, để nhịp đánh dày của Boss không che mất việc người chơi đang trốn.
func watch_cover(boss: Boss, delta: float, target: Node3D) -> void:
	var cover: DestructibleProp = null
	if target and smash_cd <= 0.0 and smash_count < SMASH_MAX_PER_FIGHT \
			and boss.profile and boss.profile.trait_kind == BossProfile.TraitKind.IRON_COLOSSUS:
		cover = _find_cover(boss, target)
	# Lùi dần thay vì về 0: Boss đi vòng nên đường nhìn hay hở trong chốc lát.
	hide_time = minf(hide_time + delta, HIDE_DELAY) if cover else maxf(hide_time - delta, 0.0)


## Trả về true khi Boss đang bận đi phá cột (đã tự di chuyển hoặc ra đòn trong khung này).
func hunt_cover(boss: Boss, delta: float, target: Node3D) -> bool:
	if hunting == null:
		if hide_time < HIDE_DELAY:
			return false
		hunting = _find_cover(boss, target)
		_hunt_time = 0.0
		if hunting == null:
			return false
	_hunt_time += delta
	if not is_instance_valid(hunting) or not hunting.is_intact() or not _is_near(target, hunting):
		hunting = null
		return false
	if _hunt_time > SMASH_GIVE_UP:
		_end_hunt()
		return false
	var to_prop := hunting.global_position - boss.global_position
	to_prop.y = 0.0
	boss._face(to_prop, delta)
	if to_prop.length() > SMASH_REACH:
		var dir := to_prop.normalized()
		if to_prop.length() > SMASH_STEER_DIST:
			dir = BossAI.steer_around_obstacles(boss.global_position, dir, boss._space_state(), [boss.get_rid()])
		boss._apply_move(dir * boss._speed(), delta)
		boss._play(&"walk", 1.1)
		return true
	boss._apply_move(Vector3.ZERO, delta)
	if boss._is_facing(to_prop, 0.4):
		var attack := _smash_attack(boss)
		if attack == null:
			_end_hunt()
			return false
		var prop := hunting
		hunting = null
		boss._start_attack(attack, target, to_prop)
		smashing = prop
	return true


## Gọi đúng mốc trúng của đòn: cột vỡ và sóng xung kích lan ra (nhảy lên để né).
func resolve_smash(boss: Boss) -> void:
	if smashing == null:
		return
	var prop := smashing
	smashing = null
	if not is_instance_valid(prop) or not prop.is_intact():
		return
	prop.shatter(boss.global_position, 15.0)
	smash_count += 1
	_end_hunt()
	var scale := boss.enraged_damage_scale if boss._phase > 1 else 1.0
	boss._spawn_shockwave(SMASH_SHOCK_SPEED, SMASH_SHOCK_DAMAGE * scale)
	boss.ground_impact.emit(prop.global_position, 1.0)


func _end_hunt() -> void:
	hunting = null
	hide_time = 0.0
	smash_cd = SMASH_COOLDOWN


func _smash_attack(boss: Boss) -> BossAttack:
	for entry in boss.attacks:
		var a := entry as BossAttack
		if a and a.id == SMASH_ATTACK:
			return a
	return null


## Đại trụ còn nguyên đang chắn giữa Boss và người chơi, người chơi đứng sát nó.
func _find_cover(boss: Boss, target: Node3D) -> DestructibleProp:
	var space := boss._space_state()
	if space == null:
		return null
	var up := Vector3.UP * HIDE_RAY_HEIGHT
	var query := PhysicsRayQueryParameters3D.create(boss.global_position + up, target.global_position + up, 1)
	query.exclude = [boss.get_rid()]
	var prop := space.intersect_ray(query).get("collider") as DestructibleProp
	if prop == null or prop.visual_kind != DestructibleProp.VisualKind.RUNE_PILLAR \
			or not prop.is_intact() or not _is_near(target, prop):
		return null
	return prop


func _is_near(target: Node3D, prop: DestructibleProp) -> bool:
	var d := Vector2(target.global_position.x - prop.global_position.x, target.global_position.z - prop.global_position.z)
	return d.length() - prop.prop_size.x * 0.5 <= HIDE_NEAR
