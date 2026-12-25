class_name BossDash
extends RefCounted
## Cú lướt của Boss, mỗi con một kiểu: Thiên Khôi lướt ngang / áp sát (giai đoạn 2 lướt đôi zíc zắc),
## Thiết Khôi khuỵu rồi xung phong thẳng, Băng Vệ lướt lùi / lướt ngang.
## Không gây sát thương, không đổi va chạm; bị làm chậm, choáng hay đang ra đòn thì không lướt.

const SKY_FAR_DIST := 14.0
const SKY_FAR_DELAY := 1.0  ## Người chơi ở xa đủ lâu mới lướt áp sát
const SKY_HOP_GAP := 0.08
const IRON_FAR_DIST := 12.0
const IRON_WINDUP := 0.35
const IRON_SPEED := 20.0
const IRON_MAX_TIME := 0.5
const IRON_COOLDOWN := 5.0
const IRON_GLOW := 0.9
const IRON_LOCK := 0.12  ## Chốt hướng sớm chừng này: vệt trên đất đứng yên = lúc né
const IRON_LINE_WIDTH := 1.8
const FROST_NEAR_DIST := 5.0
const FROST_SPEED := 18.0
const FROST_TIME := 0.25
const FROST_COOLDOWN := 4.0
const FROST_FIELD_RADIUS := 2.5
const FROST_FIELD_TIME := 2.0
const STOP_DIST := 3.5  ## Lướt áp sát dừng trước người chơi
const PROBE_LIFT := 0.55  ## Nhấc thân dò qua được bậc thềm 0.48 m, vẫn chạm lan can
const PROBE_DROP := 4.0
const WORLD_MASK := 1 | 16

var cd: float = 0.0
var left: float = 0.0
var field: BossHazard  ## Vùng băng Băng Vệ để lại
var _dir: Vector3
var _speed: float = 0.0
var _time: float = 0.0
var _windup: float = 0.0
var _hops: int = 0
var _gap: float = 0.0
var _next_dir: Vector3
var _seen: float = 0.0
var _far: float = 0.0
var _locked: float = -1.0  ## Quãng lao đã chốt; < 0 là còn bám người chơi
var _line: Telegraph


func reset() -> void:
	cancel()
	cd = 0.0
	_seen = 0.0
	_far = 0.0


## Ngắt cú lướt đang dở (ra đòn, choáng, gầm).
func cancel() -> void:
	left = 0.0
	if _windup > 0.0 and is_instance_valid(_line):
		_line.clear()
	_windup = 0.0
	_hops = 0


func tick(delta: float) -> void:
	cd = maxf(cd - delta, 0.0)


## Trả về true khi cú lướt đang giữ quyền di chuyển (đã tự đặt vận tốc ngang).
func update(boss: Boss, delta: float, ctx: BossAI.Context, flat: Vector3) -> bool:
	if boss.profile == null:
		return false
	if boss._chill_left > 0.0:
		cancel()
		return false
	if _windup > 0.0:
		return _tick_windup(boss, delta, flat)
	if left > 0.0:
		return _move(boss, delta)
	if _hops > 0:
		_gap -= delta
		if _gap <= 0.0:
			_hops -= 1
			_launch(boss, _next_dir, _speed, _time)
			return _move(boss, delta)
		_stop(boss)
		return true
	var dist := flat.length()
	match boss.profile.trait_kind:
		BossProfile.TraitKind.SKY_SERAPH:
			return _try_sky(boss, delta, ctx, flat, dist)
		BossProfile.TraitKind.IRON_COLOSSUS:
			return _try_iron(boss, flat, dist)
		_:
			return _try_frost(boss, delta, ctx, flat, dist)


func _try_sky(boss: Boss, delta: float, ctx: BossAI.Context, flat: Vector3, dist: float) -> bool:
	_seen = _seen + delta if ctx.player_casting else 0.0
	_far = _far + delta if dist > SKY_FAR_DIST else 0.0
	if cd > 0.0:
		return false
	var toward := flat.normalized()
	var side := toward.cross(Vector3.UP) * _coin(boss)
	var time := BossTactics.DODGE_TIME
	var speed := BossTactics.DODGE_SPEED
	var first: Vector3
	var second: Vector3
	if _seen >= BossTactics.DODGE_DELAY:
		if not _clear(boss, side, speed * time):
			side = -side
		first = side
		second = (toward - side).normalized()
	elif _far >= SKY_FAR_DELAY:
		first = (toward + side * 0.6).normalized()
		second = (toward - side * 0.6).normalized()
	else:
		return false
	if not _clear(boss, first, speed * time):
		return false
	cd = BossTactics.DODGE_COOLDOWN
	_far = 0.0
	if boss._phase >= 2:
		_hops = 1
		_gap = SKY_HOP_GAP
		_next_dir = second
	_launch(boss, first, speed, time)
	return _move(boss, delta)


func _try_iron(boss: Boss, flat: Vector3, dist: float) -> bool:
	# Xung phong là chủ động áp sát nên phải còn lượt trong Hỗn Chiến.
	if cd > 0.0 or dist < IRON_FAR_DIST or boss._state != Boss.State.CHASE or not boss.has_turn() \
			or not boss._is_facing(flat, 0.55):
		return false
	cd = IRON_COOLDOWN
	_windup = IRON_WINDUP
	_locked = -1.0
	_line = boss._telegraph
	_stop(boss)
	boss._set_glow(IRON_GLOW)
	boss._play(&"idle")
	boss.tactical_cue.emit(&"charge")
	_mark(boss, flat)
	return true


func _tick_windup(boss: Boss, delta: float, flat: Vector3) -> bool:
	_windup -= delta
	_stop(boss)
	boss._set_glow(IRON_GLOW)
	_mark(boss, flat)
	if _windup > 0.0:
		return true
	_windup = 0.0
	if is_instance_valid(_line):
		_line.clear()
	var time := _locked / IRON_SPEED
	if time <= 0.0 or not _clear(boss, _dir, _locked):
		return false
	_launch(boss, _dir, IRON_SPEED, time)
	return _move(boss, delta)


## Vệt báo đường lao: bám người chơi rồi đứng yên IRON_LOCK giây cuối.
func _mark(boss: Boss, flat: Vector3) -> void:
	if _locked < 0.0:
		_dir = flat.normalized()
		var length := clampf(flat.length() - STOP_DIST, 0.0, IRON_SPEED * IRON_MAX_TIME)
		if _windup <= IRON_LOCK:
			_locked = length
		_draw_line(boss, length)
	else:
		_draw_line(boss, _locked)


func _draw_line(boss: Boss, length: float) -> void:
	if not is_instance_valid(_line):
		return
	var at := boss.global_position
	at.y = boss._ground_height(at)
	_line.show_line(at, atan2(-_dir.x, -_dir.z), length, IRON_LINE_WIDTH,
			1.0 - clampf(_windup / IRON_WINDUP, 0.0, 1.0))


func _try_frost(boss: Boss, delta: float, ctx: BossAI.Context, flat: Vector3, dist: float) -> bool:
	var near := dist < FROST_NEAR_DIST
	_seen = _seen + delta if ctx.player_casting or near else 0.0
	if cd > 0.0 or _seen < BossTactics.DODGE_DELAY:
		return false
	var side := flat.normalized().cross(Vector3.UP) * _coin(boss)
	var dir := -flat.normalized() if near else side
	var length := FROST_SPEED * FROST_TIME
	if not _clear(boss, dir, length):
		dir = side if near else -side
		if not _clear(boss, dir, length):
			return false
	cd = FROST_COOLDOWN
	if boss._phase >= 2:
		_leave_field(boss)
	_launch(boss, dir, FROST_SPEED, FROST_TIME)
	return _move(boss, delta)


func _leave_field(boss: Boss) -> void:
	if boss.get_parent() == null:
		return
	field = BossHazard.new()
	boss.get_parent().add_child(field)
	var at := boss.global_position
	at.y = boss._ground_height(at)
	field.setup_chill_field(boss, at, FROST_FIELD_RADIUS, FROST_FIELD_TIME, boss.danger_color())
	boss._track_hazard(field)


func _launch(boss: Boss, dir: Vector3, speed: float, time: float) -> void:
	_dir = dir
	_speed = speed
	_time = time
	left = time
	boss.dashed.emit(dir, time)


func _move(boss: Boss, delta: float) -> bool:
	# Đâm vào thứ gì đó giữa chừng thì dừng lướt, không cày vào tường.
	if left < _time and boss.is_on_wall():
		left = 0.0
		_hops = 0
		return false
	left = maxf(left - delta, 0.0)
	# Nhịp cuối phanh về tốc độ đuổi, không thì trượt thêm cả giây theo đà.
	var speed := _speed if left > 0.0 else boss._speed()
	boss.velocity.x = _dir.x * speed
	boss.velocity.z = _dir.z * speed
	if boss._has_clip(&"sky_dash"):
		boss._play(&"sky_dash", 1.2)
	else:
		boss._play(&"run", 1.6)
	return true


func _stop(boss: Boss) -> void:
	boss.velocity.x = 0.0
	boss.velocity.z = 0.0


func _coin(boss: Boss) -> float:
	return 1.0 if boss._rng.randf() < 0.5 else -1.0


## Cả thân Boss (không chỉ một tia) đi được hết đường, và nếu đang đứng đất thì đích vẫn còn sàn.
func _clear(boss: Boss, dir: Vector3, length: float) -> bool:
	var from := boss.global_transform
	from.origin.y += PROBE_LIFT
	if boss.test_move(from, dir * length):
		return false
	var space := boss._space_state()
	if space == null or boss._state == Boss.State.AERIAL:
		return true
	var to := from.origin + dir * length
	var ray := PhysicsRayQueryParameters3D.create(to, to + Vector3.DOWN * PROBE_DROP, WORLD_MASK, [boss.get_rid()])
	return not space.intersect_ray(ray).is_empty()


## Đang khuỵu lấy đà (đứng yên có chủ ý).
func winding() -> bool:
	return _windup > 0.0
