class_name VoidSkills
extends Node
## Chiêu riêng của Hư Không Khôi (con của VoidTraits): Vết Nứt, Tàn Ảnh và tuyệt chiêu Sụp Đổ.
## Nghe `Boss.attack_struck`. Mỗi lúc chỉ một loại vùng trễ được chờ nổ (khe HOẶC tàn ảnh).

signal zone_opened(zone: VoidZone)

const RIFT_DELAY := 2.0
const RIFT_DAMAGE := 22.0
const RIFT_RADIUS := 3.0
const MAX_RIFTS := 6
## Vị trí khe theo hệ Boss (x: ngang, z: âm là phía trước), mét.
const RIFT_SPOTS := {
	&"void_slam": [Vector3(0.0, 0.0, -3.5)],
	&"void_lunge": [Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, -10.0)],
	&"void_dive": [Vector3(-5.0, 0.0, 0.0), Vector3(5.0, 0.0, 0.0), Vector3(0.0, 0.0, -5.0)],
}
const ECHO_IDS: Array[StringName] = [&"void_sweep", &"void_lunge", &"void_slam", &"void_dive"]
const ECHO_PHASE := 2
const ECHO_DELAY := 1.2
const ECHO_DAMAGE_SCALE := 0.6

## Sụp Đổ: một lần khi sang giai đoạn 2. Hút (VoidTraits), nổ, 3 sóng rồi để lại vùng băng.
const COLLAPSE: BossAttack = preload("res://data/boss/void_collapse.tres")
const EXTRA_RINGS := 2
const RING_GAP := 1.0  ## đủ để nhảy, đáp rồi nhảy tiếp
const RING_DAMAGE := 20.0
const FIELD_COUNT := 3
const FIELD_DISTANCE := 9.0

var collapse_due := false

var _rings_left := 0
var _ring_timer := 0.0
var _boss: Boss
var _zones: Array[VoidZone] = []
var _echo_turn := true  ## giai đoạn 2: đòn vừa để khe vừa lặp được thì luân phiên


func setup(boss: Boss) -> void:
	_boss = boss
	boss.attack_struck.connect(_on_attack_struck)
	boss.defeated.connect(clear)
	boss.phase_changed.connect(_on_phase_changed)


## Chờ Boss rảnh mới tung; bị choáng ngắt giữa chừng thì tung lại cho tới khi nổ.
func _physics_process(delta: float) -> void:
	if _rings_left > 0:
		_ring_timer -= delta
		if _ring_timer <= 0.0:
			_next_ring()
	if not collapse_due or not _boss.ai_enabled or _boss._state != Boss.State.CHASE:
		return
	var target := get_tree().get_first_node_in_group(&"player") as Node3D
	if target:
		clear()
		var flat := target.global_position - _boss.global_position
		flat.y = 0.0
		_boss._start_attack(COLLAPSE, target, flat)


func _on_phase_changed(phase: int) -> void:
	collapse_due = phase >= ECHO_PHASE


func _next_ring() -> void:
	if _boss._state == Boss.State.DEAD:
		_rings_left = 0
		return
	_rings_left -= 1
	_ring_timer = RING_GAP
	_boss._spawn_shockwave(COLLAPSE.shockwave_speed, RING_DAMAGE)
	if _rings_left == 0:
		for i in FIELD_COUNT:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / FIELD_COUNT) * FIELD_DISTANCE
			_boss._spawn_chill_field(_on_floor(_boss.global_position + offset))


func pending(kind: VoidZone.Kind) -> int:
	var count := 0
	for zone in _zones:
		if is_instance_valid(zone) and not zone.done and zone.kind == kind:
			count += 1
	return count


func clear() -> void:
	_rings_left = 0
	for zone in _zones:
		if is_instance_valid(zone):
			zone.queue_free()
	_zones.clear()


func _on_attack_struck(attack: BossAttack) -> void:
	_zones = _zones.filter(func(z) -> bool: return is_instance_valid(z))
	if attack.id == COLLAPSE.id:
		collapse_due = false
		_rings_left = EXTRA_RINGS  # sóng đầu do Boss thả (shockwave_speed)
		_ring_timer = RING_GAP
	var rifts := RIFT_SPOTS.has(attack.id)
	var echo := _boss._phase >= ECHO_PHASE and attack.id in ECHO_IDS
	if echo and rifts:
		echo = _echo_turn
		rifts = not echo
	if echo:
		if pending(VoidZone.Kind.RIFT) == 0 and pending(VoidZone.Kind.ECHO) == 0:
			_open_echo(attack)
			_echo_turn = false
	elif rifts and pending(VoidZone.Kind.ECHO) == 0:
		_open_rifts(attack)
		_echo_turn = true


func _open_rifts(attack: BossAttack) -> void:
	var yaw := _boss.body.global_rotation.y
	for spot: Vector3 in RIFT_SPOTS[attack.id]:
		if pending(VoidZone.Kind.RIFT) >= MAX_RIFTS:
			return
		var zone := _make(VoidZone.Kind.RIFT, RIFT_DELAY, RIFT_DAMAGE)
		zone.radius = RIFT_RADIUS
		_add(zone, _on_floor(_boss.global_position + spot.rotated(Vector3.UP, yaw)), yaw)


## Lặp đúng vùng báo của đòn vừa đánh, tại chỗ cũ.
func _open_echo(attack: BossAttack) -> void:
	var ratio := _boss.model.scale.x / 1.6
	var yaw := _boss.body.global_rotation.y
	var zone := _make(VoidZone.Kind.ECHO, ECHO_DELAY, attack.damage * ECHO_DAMAGE_SCALE)
	var at := _boss.body.to_global(attack.telegraph_offset * ratio)
	if attack.is_jump():
		at = _boss.global_position
	zone.is_line = attack.telegraph == BossAttack.TelegraphShape.LINE
	zone.radius = attack.telegraph_radius * ratio
	zone.length = attack.telegraph_length * ratio
	zone.width = attack.telegraph_width * ratio
	_add(zone, _on_floor(at), yaw)


func _make(kind: VoidZone.Kind, delay: float, damage: float) -> VoidZone:
	var zone := VoidZone.new()
	zone.kind = kind
	zone.boss = _boss
	zone.delay = delay
	zone.damage = damage
	return zone


func _add(zone: VoidZone, at: Vector3, yaw: float) -> void:
	# Gắn vào sân (không theo Boss) để vùng đứng yên; đặt trước khi vào cây cho vùng báo vẽ đúng chỗ.
	zone.position = at
	zone.rotation.y = yaw
	_boss.get_parent().add_child(zone)
	_zones.append(zone)
	zone_opened.emit(zone)


## Đặt điểm xuống mặt sàn (khe không lơ lửng khi Boss còn trên không hay đứng mép bậc).
func _on_floor(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 8.0, 1)
	query.exclude = [_boss.get_rid()]
	var hit := _boss.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else at
