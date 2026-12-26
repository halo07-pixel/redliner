class_name BossAI
extends RefCounted
## Bộ não chiến thuật 3D cho Boss: đánh giá khoảng cách ngang/dọc, trạng thái bay/khiên/vùng đốt của Player,
## điều phối strafe vòng cung, né chướng ngại vật, chọn kỹ năng hỗ trợ và nối chuỗi combo.


class Context:
	var flat_dist: float = 0.0
	var height_diff: float = 0.0
	var player_flying: bool = false
	var player_casting: bool = false
	var player_shield_up: bool = false
	var in_player_zone: bool = false
	var blocked_streak: int = 0
	var guard_cooldown: float = 0.0
	var reposition_cooldown: float = 0.0
	var support_cooldown: float = 0.0
	var aerial_mode: bool = false
	var phase: int = 1
	var active_hazards: int = 0


## Kiểm tra Boss có nên lập tức lùi/lướt thoát vùng nguy hiểm hoặc Player đang gồng sát cạnh.
static func should_reposition(ctx: Context) -> bool:
	if ctx.reposition_cooldown > 0.0:
		return false
	if ctx.in_player_zone:
		return true
	return ctx.player_casting and ctx.flat_dist < 4.4 and ctx.phase >= 1


## Chọn chiêu chiến thuật dựa trên ngữ cảnh 3D + trọng số động.
static func choose_skill(attacks: Array, ctx: Context, last: BossAttack,
		repeat_count: int, roll: float) -> BossAttack:
	var pool: Array[BossAttack] = []
	var weights: Array[float] = []
	var total := 0.0
	var player_high := _is_player_high(ctx)
	var eff_dist := _effective_dist(ctx)

	for entry in attacks:
		var a := entry as BossAttack
		if a == null or a.min_phase > ctx.phase:
			continue
		if a == last and repeat_count >= 2:
			continue
		if not _skill_allowed(a, ctx, eff_dist, player_high):
			continue
		var w := maxf(a.weight, 0.05)
		if player_high and a.anti_air:
			w *= 2.2
		if ctx.blocked_streak >= 2 and a.guard_bypass:
			w *= 2.5
		if ctx.player_shield_up and a.guard_bypass:
			w *= 1.6
		if a.skill_kind == BossAttack.SkillKind.REPOSITION and ctx.in_player_zone:
			w *= 3.0
		if a.skill_kind == BossAttack.SkillKind.SUMMON_HAZARD and ctx.active_hazards == 0:
			w *= 1.5
		pool.append(a)
		weights.append(w)
		total += w

	if pool.is_empty():
		return null
	var pick := clampf(roll, 0.0, 0.9999) * total
	for i in pool.size():
		pick -= weights[i]
		if pick <= 0.0:
			return pool[i]
	return pool[pool.size() - 1]


## Chiêu nối tiếp chỉ chạy khi Boss này có chiêu đó (dữ liệu chiêu dùng chung giữa các Boss),
## đủ giai đoạn và đúng tầm.
static func can_chain(next: BossAttack, attacks: Array, ctx: Context) -> bool:
	if next == null or not attacks.has(next) or next.min_phase > ctx.phase:
		return false
	return _skill_allowed(next, ctx, _effective_dist(ctx), _is_player_high(ctx))


## Chiêu cắt ngang khi Player đang niệm: chỉ đòn gây sát thương, bỏ đòn nhảy vì tới quá chậm.
static func choose_interrupt(attacks: Array, ctx: Context, last: BossAttack,
		repeat_count: int, roll: float) -> BossAttack:
	var quick := attacks.filter(func(entry: Variant) -> bool:
		var a := entry as BossAttack
		return a != null and a.skill_kind == BossAttack.SkillKind.ATTACK and a.damage > 0.0 and not a.is_jump())
	return choose_skill(quick, ctx, last, repeat_count, roll)


## Góc lệch (radian) phải xoay thêm để đạn đón đầu mục tiêu. Mục tiêu đứng yên thì bằng 0,
## nên đạn giữ nguyên hướng khoá như cũ.
static func lead_yaw(from: Vector3, target_pos: Vector3, target_vel: Vector3, projectile_speed: float,
		strength: float, max_yaw: float) -> float:
	var now := Vector2(target_pos.x - from.x, target_pos.z - from.z)
	if projectile_speed <= 0.0 or now.length_squared() < 0.01:
		return 0.0
	var flight_time := now.length() / projectile_speed
	var later := now + Vector2(target_vel.x, target_vel.z) * flight_time * strength
	# Vector2(x, z) quay ngược chiều với Vector3.rotated quanh trục UP, nên đổi dấu.
	return clampf(-now.angle_to(later), -max_yaw, max_yaw)


## Chiêu áp sát (lao hoặc nhảy) dùng khi Player giữ khoảng cách quá lâu.
static func gap_closers(attacks: Array) -> Array:
	return attacks.filter(func(entry: Variant) -> bool:
		var a := entry as BossAttack
		return a != null and a.skill_kind == BossAttack.SkillKind.ATTACK and (a.dash_speed > 0.0 or a.is_jump()))


static func _is_player_high(ctx: Context) -> bool:
	return ctx.height_diff > 2.2 or ctx.player_flying


static func _effective_dist(ctx: Context) -> float:
	if _is_player_high(ctx):
		return sqrt(ctx.flat_dist * ctx.flat_dist + ctx.height_diff * ctx.height_diff)
	return ctx.flat_dist


static func _skill_allowed(a: BossAttack, ctx: Context, dist: float, player_high: bool) -> bool:
	if dist < a.min_range or dist > a.max_range:
		return false
	match a.skill_kind:
		BossAttack.SkillKind.GUARD:
			return ctx.guard_cooldown <= 0.0 and not ctx.aerial_mode
		BossAttack.SkillKind.REPOSITION:
			return ctx.reposition_cooldown <= 0.0
		BossAttack.SkillKind.BUFF, BossAttack.SkillKind.SUMMON_HAZARD:
			return ctx.support_cooldown <= 0.0 and ctx.active_hazards < 4
		_:
			if player_high and not a.anti_air and a.projectile_count <= 0 and a.hover_height <= 0.0 and not a.is_jump():
				return false
			return true


## Hướng đi vòng lượn quanh Player (-1 trái, +1 phải), đổi chiều mượt mỗi ~3.4 s.
static func strafe_sign(clock: float, seed_val: int = 0) -> float:
	var phase := int(floor((clock + float(seed_val) * 0.7) / 3.4))
	return 1.0 if phase % 2 == 0 else -1.0


## Bắn 3 chùm tia tầm thấp/vai phía trước mặt đất để lách cột đá, trụ đuốc & lan can.
static func steer_around_obstacles(origin: Vector3, desired_dir: Vector3,
		space: PhysicsDirectSpaceState3D, exclude_rids: Array[RID]) -> Vector3:
	var dir := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if dir.length_squared() < 0.0001 or space == null:
		return desired_dir
	dir = dir.normalized()
	var probe_origin := origin + Vector3.UP * 0.68
	var side := Vector3(-dir.z, 0.0, dir.x) * 0.62
	var probe_dist := 3.6
	var left_dir := dir.rotated(Vector3.UP, deg_to_rad(32.0))
	var right_dir := dir.rotated(Vector3.UP, deg_to_rad(-32.0))

	var hit_center := _ray_blocked(space, probe_origin, dir * probe_dist, exclude_rids) \
		or _ray_blocked(space, probe_origin + side, dir * (probe_dist * 0.85), exclude_rids) \
		or _ray_blocked(space, probe_origin - side, dir * (probe_dist * 0.85), exclude_rids)
	if not hit_center:
		return dir
	var hit_left := _ray_blocked(space, probe_origin, left_dir * probe_dist, exclude_rids)
	var hit_right := _ray_blocked(space, probe_origin, right_dir * probe_dist, exclude_rids)
	if not hit_left and hit_right:
		return left_dir.rotated(Vector3.UP, deg_to_rad(28.0))
	if not hit_right and hit_left:
		return right_dir.rotated(Vector3.UP, deg_to_rad(-28.0))
	if not hit_left:
		return left_dir.rotated(Vector3.UP, deg_to_rad(28.0))
	# Cả ba tia đều chặn (vd. góc lan can + đá vụn): chỉ rẽ sang hướng đã dò là thoáng, không bẻ mù vào tường.
	for degrees: float in [78.0, -78.0, 110.0, -110.0]:
		var candidate := dir.rotated(Vector3.UP, deg_to_rad(degrees))
		if not _ray_blocked(space, probe_origin, candidate * probe_dist, exclude_rids):
			return candidate
	return dir


static func _ray_blocked(space: PhysicsDirectSpaceState3D, from: Vector3, delta_vec: Vector3,
		exclude_rids: Array[RID]) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, from + delta_vec, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	query.exclude = exclude_rids
	var res := space.intersect_ray(query)
	return not res.is_empty()
