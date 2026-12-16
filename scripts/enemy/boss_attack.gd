class_name BossAttack
extends Resource
## Một chiêu hoặc kỹ năng hỗ trợ của Boss (data/boss/*.tres).
## Mốc thời gian tính từ lúc bắt đầu chiêu; clip animation trong .glb phải khớp (frame = 1 + 30 * giây).

enum TelegraphShape { NONE, CIRCLE, LINE }
enum SkillKind { ATTACK, GUARD, BUFF, SUMMON_HAZARD, REPOSITION }

@export var id: StringName = &""
@export var clip: StringName = &""
@export var weight: float = 1.0
@export var min_phase: int = 1
@export var min_range: float = 0.0
@export var max_range: float = 3.5

@export_group("Phân loại Chiến thuật")
@export var skill_kind: SkillKind = SkillKind.ATTACK
@export var anti_air: bool = false
@export var guard_bypass: bool = false
@export var follow_up: BossAttack

@export_group("Thời gian")
@export var hit_times: PackedFloat32Array = PackedFloat32Array([0.9])
@export var active: float = 0.25
@export var recover: float = 0.8
@export var turn_until: float = 0.6

@export_group("Sát thương")
@export var damage: float = 20.0
@export var damage_multipliers: PackedFloat32Array = PackedFloat32Array()
@export var knockback: float = 7.0

@export_group("Vùng đòn (hệ trục Body: mặt trước là -Z)")
@export var hit_offset: Vector3 = Vector3(0.0, 1.0, -1.5)
@export var hit_radius: float = 1.5
@export var hit_box_size: Vector3 = Vector3.ZERO

@export_group("Cảnh báo dưới sàn")
@export var telegraph: TelegraphShape = TelegraphShape.CIRCLE
@export var telegraph_offset: Vector3 = Vector3(0.0, 0.0, -1.5)
@export var telegraph_radius: float = 1.5
@export var telegraph_length: float = 3.0
@export var telegraph_width: float = 2.0

@export_group("Di chuyển")
@export var dash_speed: float = 0.0
@export var launch_time: float = 0.0
@export var launch_velocity: float = 0.0
@export var max_jump_distance: float = 9.0

@export_group("Tầm xa & Không chiến")
@export var projectile_count: int = 0
@export var projectile_speed: float = 16.0
@export var projectile_spread_deg: float = 0.0
@export var projectile_radius: float = 0.35
@export var projectile_color: Color = Color(0.4, 0.85, 1.0)
@export var projectile_turn_rate: float = 0.0
@export var melee_enabled: bool = true
@export var hover_height: float = 0.0

@export_group("Kỹ năng Hỗ trợ & Nguy hiểm")
@export var support_duration: float = 3.0
@export var reposition_velocity: Vector3 = Vector3.ZERO
@export var hazard_kind: int = 0
@export var hazard_count: int = 0
@export var shockwave_speed: float = 0.0


func damage_for_hit(index: int) -> float:
	var scale := damage_multipliers[index] if index < damage_multipliers.size() else 1.0
	return damage * scale


func is_jump() -> bool:
	return launch_velocity > 0.0


## Chọn chiêu theo khoảng cách và giai đoạn, trọng số; không cho một chiêu lặp quá 2 lần liền.
static func choose(attacks: Array, distance: float, phase: int, last: BossAttack,
		repeat_count: int, roll: float) -> BossAttack:
	var pool: Array[BossAttack] = []
	var total := 0.0
	for entry in attacks:
		var attack := entry as BossAttack
		if attack == null or attack.min_phase > phase:
			continue
		if distance < attack.min_range or distance > attack.max_range:
			continue
		if attack == last and repeat_count >= 2:
			continue
		pool.append(attack)
		total += attack.weight
	if pool.is_empty():
		return null
	var pick := roll * total
	for attack in pool:
		pick -= attack.weight
		if pick <= 0.0:
			return attack
	return pool[pool.size() - 1]
