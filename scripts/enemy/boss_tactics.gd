class_name BossTactics
extends RefCounted
## Chiến thuật đối phó Player của một Boss: nối đòn, cắt ngang khi niệm, đòn trễ, chống thả diều,
## (Thiết Khôi) phạt nấp cột: đi tới đập vỡ cột người chơi đang nấp rồi phát sóng xung kích,
## (Băng Vệ) trụ băng để sống lâu thì thả vùng băng dưới chân người chơi,
## và (Thiên Khôi) lướt né khi người chơi niệm, lượn khó đoán, áp sát khi bị thả diều lúc bay.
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
## Trụ băng sống đủ CRYSTAL_MATURE thì cứ PULSE_INTERVAL lại thả một vùng băng (chung một nhịp cho mọi trụ).
const CRYSTAL_MATURE := 4.0
const PULSE_INTERVAL := 4.0
const PULSE_RADIUS := 3.0  ## Chạy bộ (8 m/s) thoát ra trong khoảng một nhịp sát thương.
const PULSE_DURATION := 2.5
const PULSE_FLASH_SCALE := 1.35
const PULSE_FLASH_TIME := 0.4
## Thiên Khôi lướt né: người chơi niệm đủ DODGE_DELAY thì lướt ngang, sau đó hồi DODGE_COOLDOWN.
const DODGE_DELAY := 0.25
const DODGE_COOLDOWN := 3.0
const DODGE_TIME := 0.3
const DODGE_SPEED := 12.0
const ORBIT_FLIP := Vector2(1.2, 3.0)  ## (ngắn nhất, dài nhất) giữa hai lần đổi chiều lượn
const ORBIT_HEIGHT := Vector2(-1.0, 1.4)  ## Độ cao lệch so với độ cao bay chuẩn
## Đang bay mà người chơi ở xa hơn AIR_KITE_DIST quá AIR_KITE_TIME thì lao thẳng tới.
const AIR_KITE_DIST := 14.0
const AIR_KITE_TIME := 2.5
const AIR_KITE_SPEED := 10.0
## Bổ nhào đón đầu một phần quãng người chơi sẽ chạy, chặn ở DIVE_LEAD_MAX để đổi hướng là né được.
const DIVE_ID := &"sky_dive"
const DIVE_LEAD_STRENGTH := 0.6
const DIVE_LEAD_MAX := 6.0
const DIVE_REST := 1.6  ## Đứng dưới đất sau bổ nhào: cửa sổ để người chơi đánh cận chiến.
## Chiêu chỉ nối đòn từ giai đoạn 2.
const LATE_CHAIN_ID := &"sky_barrage"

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
var pulse_cd: float = 0.0
var pulse_field: BossHazard
var dodge_cd: float = 0.0
var dodge_left: float = 0.0
var orbit_sign: float = 1.0
var orbit_height: float = 0.0
var _dodge_seen: float = 0.0
var _dodge_dir: Vector3
var _orbit_left: float = 0.0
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
	pulse_cd = 0.0
	pulse_field = null
	dodge_cd = 0.0
	dodge_left = 0.0
	_dodge_seen = 0.0
	orbit_height = 0.0
	_orbit_left = 0.0


func begin_attack() -> void:
	chained = false
	cast_seen = 0.0
	windup_factor = 1.0
	smashing = null
	dodge_left = 0.0


func tick(delta: float) -> void:
	punish_cd = maxf(punish_cd - delta, 0.0)
	smash_cd = maxf(smash_cd - delta, 0.0)
	pulse_cd = maxf(pulse_cd - delta, 0.0)
	dodge_cd = maxf(dodge_cd - delta, 0.0)


func track_kite(delta: float, dist: float) -> bool:
	kite_time = kite_time + delta if dist > KITE_DIST else 0.0
	return kite_time >= KITE_TIME


func kite_speed(speed: float) -> float:
	return minf(speed * KITE_SPEED_MULT, KITE_MAX_SPEED)


func try_gap_close(boss: Boss, ctx: BossAI.Context, target: Node3D, flat: Vector3) -> bool:
	var closer := BossAI.choose_skill(BossAI.gap_closers(boss.attacks), ctx, boss._last_attack,
		boss._repeat_count, boss._rng.randf())
	if closer == null or not boss.has_turn():
		return false
	kite_time = 0.0
	boss._start_attack(closer, target, flat)
	return true


func try_punish_cast(boss: Boss, delta: float, ctx: BossAI.Context, target: Node3D, flat: Vector3) -> bool:
	cast_seen = cast_seen + delta if ctx.player_casting else 0.0
	if cast_seen < CAST_PUNISH_DELAY or punish_cd > 0.0 or not boss.has_turn() or not boss._is_facing(flat, 0.55):
		return false
	var chosen := BossAI.choose_interrupt(boss.attacks, ctx, boss._last_attack, boss._repeat_count, boss._rng.randf())
	if chosen == null:
		return false
	punish_cd = CAST_PUNISH_COOLDOWN
	boss._start_attack(chosen, target, flat)
	return true


## Chỉ nối một đòn: chuỗi 3 đòn có thể lấy gần hết máu người chơi.
func try_chain(boss: Boss, finished: BossAttack, target: Node3D, flat: Vector3, dist: float) -> bool:
	if finished == null or chained or target == null or boss._pending_enrage or not boss.has_turn():
		return false
	if finished.id == LATE_CHAIN_ID and boss._phase < 2:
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
		if not boss.has_turn():
			return true  # đứng chờ lượt cạnh cột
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


func pulse_crystals(boss: Boss, target: Node3D) -> void:
	if pulse_cd > 0.0 or target == null or boss.get_parent() == null:
		return
	var mature: Array[BossHazard] = []
	for hz in boss._active_hazards:
		if is_instance_valid(hz) and hz.kind == BossHazard.Kind.FROST_CRYSTAL and not hz._broken \
				and hz._age >= CRYSTAL_MATURE:
			mature.append(hz)
	if mature.is_empty():
		return
	pulse_cd = PULSE_INTERVAL
	pulse_field = BossHazard.new()
	boss.get_parent().add_child(pulse_field)
	# Đặt ở độ cao mặt đất của trụ băng, không theo người chơi đang nhảy hay bay.
	var at := Vector3(target.global_position.x, mature[0].global_position.y, target.global_position.z)
	pulse_field.setup_chill_field(boss, at, PULSE_RADIUS, PULSE_DURATION, boss.glow_color)
	boss._track_hazard(pulse_field)
	# Trụ phình lên để người chơi thấy vùng băng đến từ đâu.
	for hz in mature:
		hz.scale = Vector3.ONE * PULSE_FLASH_SCALE
		hz.create_tween().tween_property(hz, "scale", Vector3.ONE, PULSE_FLASH_TIME)
	boss.tactical_cue.emit(&"summon")


## Vùng băng của trụ không tính vào giới hạn hazard khi Boss chọn chiêu triệu hồi.
func hazard_count(boss: Boss) -> int:
	return boss._active_hazards.size() - (1 if is_instance_valid(pulse_field) and boss._active_hazards.has(pulse_field) else 0)


static func is_sky(boss: Boss) -> bool:
	return boss.profile != null and boss.profile.trait_kind == BossProfile.TraitKind.SKY_SERAPH


## Trả về true khi đang lướt né (đã tự đặt vận tốc trong khung này).
func dodge(boss: Boss, delta: float, ctx: BossAI.Context, flat: Vector3) -> bool:
	if not is_sky(boss):
		return false
	_dodge_seen = _dodge_seen + delta if ctx.player_casting else 0.0
	if dodge_left <= 0.0:
		# Đang bị Băng Ngục làm chậm thì không né được.
		if _dodge_seen < DODGE_DELAY or dodge_cd > 0.0 or boss._chill_left > 0.0:
			return false
		var side := flat.cross(Vector3.UP).normalized() * (1.0 if boss._rng.randf() < 0.5 else -1.0)
		var origin := boss.global_position
		if BossAI.steer_around_obstacles(origin, side, boss._space_state(), [boss.get_rid()]).dot(side) < 0.99:
			side = -side  # bên đó vướng, lướt bên còn lại
		_dodge_dir = side
		dodge_left = DODGE_TIME
		dodge_cd = DODGE_COOLDOWN
	dodge_left -= delta
	boss.velocity.x = _dodge_dir.x * DODGE_SPEED
	boss.velocity.z = _dodge_dir.z * DODGE_SPEED
	if boss._has_clip(&"sky_dash"):
		boss._play(&"sky_dash", 1.2)
	return true


## Chiều lượn (-1 / 1). Boss khác giữ nhịp cố định cũ; Thiên Khôi đổi chiều và độ cao ngẫu nhiên.
func orbit(boss: Boss, delta: float, seed_val: int) -> float:
	if not is_sky(boss):
		return BossAI.strafe_sign(boss._clock, seed_val)
	_orbit_left -= delta
	if _orbit_left <= 0.0:
		_orbit_left = boss._rng.randf_range(ORBIT_FLIP.x, ORBIT_FLIP.y)
		orbit_sign = -orbit_sign
		orbit_height = boss._rng.randf_range(ORBIT_HEIGHT.x, ORBIT_HEIGHT.y)
	return orbit_sign


func air_kiting(delta: float, dist: float) -> bool:
	kite_time = kite_time + delta if dist > AIR_KITE_DIST else 0.0
	return kite_time >= AIR_KITE_TIME


## Vector từ Boss tới điểm nhảy xuống, cộng đón đầu nếu là bổ nhào.
func jump_aim(a: BossAttack, target: Node3D, flat: Vector3) -> Vector3:
	var body_target := target as CharacterBody3D
	if a.id != DIVE_ID or body_target == null:
		return flat
	var air_time := 2.0 * a.launch_velocity / ProjectSettings.get_setting("physics/3d/default_gravity") as float
	var lead := Vector3(body_target.velocity.x, 0.0, body_target.velocity.z) * air_time * DIVE_LEAD_STRENGTH
	return flat + lead.limit_length(DIVE_LEAD_MAX)
