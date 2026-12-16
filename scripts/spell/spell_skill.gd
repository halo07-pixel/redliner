class_name SpellSkill
extends Resource
## Dữ liệu một kỹ năng phép ba pha: thi triển -> chờ (giữ phím, nạp theo cấp) -> bắn.
## Phép là thứ học được: nằm trong catalog của SpellBook, gán vào thanh phép (phím 1-5).
## Thêm kỹ năng mới = thêm một file .tres, không phải sửa code.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
## Tầng độ hoành tráng 1-3 (phép càng lớn càng nhiều nốt khi có mini game).
@export_range(1, 3) var tier: int = 1

## BEAM bắn tia; SELF_BUFF tác dụng lên chính mình (phép bay); BARRAGE xả đàn vòng phép bay
## truy đuổi và bắn từng mũi (Vạn Pháp Trận, sát thương theo `BarragePlan`);
## NOVA/STRIKE/SLASH/PRISON/SIPHON thực thi qua ElementalArsenal. Chỉ thêm mục mới ở cuối.
enum EffectKind { BEAM, SELF_BUFF, BARRAGE, NOVA, STRIKE, SLASH, PRISON, SIPHON, BLACK_HOLE }
@export var effect_kind: EffectKind = EffectKind.BEAM

@export_group("Mini game")
## Chuỗi phím phải gõ khi thi triển (2-8 ký tự trong Z X V B G C, được lặp). Rỗng = nạp kiểu cũ.
@export var sequence: String = ""
## Độ khó (data/challenges/*.tres). Đi cùng `sequence`.
@export var challenge: ChallengeProfile
## Gõ xong thì chờ ngắm (bấm lại phím phép để bắn). Chỉ phép lớn bật.
@export var ready_hold: bool = false

@export_group("Thời gian và thể lực")
@export var stamina_cost: float = 25.0
## Mana tốn khi bắt đầu thi triển (0 = không tốn).
@export var mana_cost: float = 0.0
## Pha thi triển: các vòng phép mọc ra.
@export var cast_time: float = 0.6
## Số giây giữ phím (tính từ lúc bắt đầu chờ) để lên cấp 2, cấp 3, ...
@export var level_times: PackedFloat32Array = PackedFloat32Array([1.1, 2.3])
## Giữ quá lâu thì tự bắn.
@export var max_hold_time: float = 5.0
## Từ lúc nhả phím tới lúc tia thật sự bắn (đoạn dồn lực ngắn).
@export var fire_delay: float = 0.14
@export var release_time: float = 1.05
@export var recover_time: float = 0.35
@export var cooldown: float = 0.6
## Tốc độ đi (m/s) khi đang thi triển / chờ.
@export var charge_move_speed: float = 1.6
## Thời gian Hitbox của tia bật sau khi bắn.
@export var hit_time: float = 0.4

@export_group("Theo cấp (cấp 1 là phần tử đầu)")
@export var damage_levels: PackedFloat32Array = PackedFloat32Array([30.0, 70.0, 130.0])
@export var beam_length_levels: PackedFloat32Array = PackedFloat32Array([14.0, 20.0, 28.0])
@export var beam_width_levels: PackedFloat32Array = PackedFloat32Array([1.4, 2.2, 3.4])
@export var knockback_levels: PackedFloat32Array = PackedFloat32Array([6.0, 10.0, 16.0])
@export var effect_duration_levels: PackedFloat32Array = PackedFloat32Array()

@export_group("Màu")
@export var color_main: Color = Color(0.25, 1.0, 0.7, 1.0)
@export var color_accent: Color = Color(0.9, 1.0, 1.0, 1.0)
## Vòng ở xa và vệ tinh ngả sang màu này (vàng nhạt như ảnh tham khảo).
@export var color_far: Color = Color(1.0, 0.86, 0.5, 1.0)


func level_count() -> int:
	return level_times.size() + 1


## Cấp (1..level_count) ứng với số giây đã giữ.
func level_for_time(held: float) -> int:
	var level := 1
	for threshold in level_times:
		if held >= threshold:
			level += 1
	return level


## Tiến độ nạp 0..1: 1 khi đạt cấp cao nhất.
func progress_for_time(held: float) -> float:
	if level_times.is_empty():
		return 1.0
	return clampf(held / level_times[level_times.size() - 1], 0.0, 1.0)


func damage_for(level: int) -> float:
	return _at(damage_levels, level)


func length_for(level: int) -> float:
	return _at(beam_length_levels, level)


func width_for(level: int) -> float:
	return _at(beam_width_levels, level)


func knockback_for(level: int) -> float:
	return _at(knockback_levels, level)


func duration_for(level: int) -> float:
	return _at(effect_duration_levels, level)


func _at(values: PackedFloat32Array, level: int) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(level - 1, 0, values.size() - 1)]
