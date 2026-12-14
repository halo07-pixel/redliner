class_name BossAttack
extends Resource
## Một chiêu của boss, viết theo dữ liệu (data/boss/*.tres). Mốc thời gian tính từ lúc bắt đầu chiêu;
## clip animation trong boss.glb phải khớp (frame = 1 + 30 * giây).

enum TelegraphShape { NONE, CIRCLE, LINE }

@export var id: StringName = &""
## Tên clip trong AnimationPlayer của model boss.
@export var clip: StringName = &""
@export var weight: float = 1.0
## Dùng từ giai đoạn này trở lên (1 hoặc 2).
@export var min_phase: int = 1
## Chỉ được chọn khi khoảng cách (ngang, tâm tới tâm) tới người chơi nằm trong khoảng này.
@export var min_range: float = 0.0
@export var max_range: float = 3.5

@export_group("Thời gian")
## Giây (từ lúc bắt đầu) mà mỗi đòn trúng bắt đầu. Chiêu nhảy: tính từ lúc tiếp đất.
@export var hit_times: PackedFloat32Array = PackedFloat32Array([0.9])
## Mỗi đòn bật vùng đánh bao lâu.
@export var active: float = 0.25
## Từ khi đòn cuối hết hiệu lực tới khi boss làm được việc khác; trong lúc này boss dễ bị đánh.
@export var recover: float = 0.8
## Boss còn quay theo người chơi tới giây này, sau đó khóa hướng để né được.
@export var turn_until: float = 0.6

@export_group("Sát thương")
@export var damage: float = 20.0
## Hệ số sát thương theo từng đòn (trống = mọi đòn bằng nhau).
@export var damage_multipliers: PackedFloat32Array = PackedFloat32Array()
@export var knockback: float = 7.0

@export_group("Vùng đòn (hệ trục Body: mặt trước là -Z)")
@export var hit_offset: Vector3 = Vector3(0.0, 1.0, -1.5)
@export var hit_radius: float = 1.5
## Khác (0,0,0) thì dùng hộp thay cho hình cầu.
@export var hit_box_size: Vector3 = Vector3.ZERO

@export_group("Cảnh báo dưới sàn")
@export var telegraph: TelegraphShape = TelegraphShape.CIRCLE
## CIRCLE: tâm; LINE: điểm xuất phát (hệ trục Body). Chiêu nhảy: vòng nằm ở chỗ sẽ đáp.
@export var telegraph_offset: Vector3 = Vector3(0.0, 0.0, -1.5)
@export var telegraph_radius: float = 1.5
@export var telegraph_length: float = 3.0
@export var telegraph_width: float = 2.0

@export_group("Di chuyển")
## > 0: lao thẳng về trước với tốc độ này trong lúc các đòn có hiệu lực.
@export var dash_speed: float = 0.0
## launch_velocity > 0: nhảy lên lúc launch_time, đáp xuống gần người chơi (xa nhất max_jump_distance).
@export var launch_time: float = 0.0
@export var launch_velocity: float = 0.0
@export var max_jump_distance: float = 9.0

@export_group("Tầm xa & Không chiến")
## > 0: bắn đạn tại mỗi mốc hit_times.
@export var projectile_count: int = 0
@export var projectile_speed: float = 16.0
@export var projectile_spread_deg: float = 0.0
@export var projectile_radius: float = 0.35
@export var projectile_color: Color = Color(0.4, 0.85, 1.0)
## false cho chiêu thuần bắn tầm xa để không bật Hitbox cận chiến dư thừa.
@export var melee_enabled: bool = true
## > 0: Boss nhấc người lên độ cao này trong lúc tung chiêu rồi hạ xuống khi kết thúc.
@export var hover_height: float = 0.0


func damage_for_hit(index: int) -> float:
	var scale := damage_multipliers[index] if index < damage_multipliers.size() else 1.0
	return damage * scale


func is_jump() -> bool:
	return launch_velocity > 0.0


## Chọn chiêu theo khoảng cách và giai đoạn, trọng số; không cho một chiêu lặp quá 2 lần liền.
## roll: số ngẫu nhiên 0..1 (để test được).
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
