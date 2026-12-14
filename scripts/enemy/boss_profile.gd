class_name BossProfile
extends Resource
## Hồ sơ cấu hình một Boss (chỉ số, tạo hình, bộ chiêu, màu hiệu ứng, đấu trường ưu tiên).

@export var id: StringName = &"iron_warden"
@export var display_name: String = "Thiết Khôi"
@export var max_health: float = 300.0
@export var model_scale: float = 1.6
@export var chase_speed: float = 3.2
@export var enraged_speed_multiplier: float = 1.4
@export_range(0.0, 1.0) var enrage_fraction: float = 0.5

@export_group("Màu & Tạo hình")
@export var body_color: Color = Color(0.17, 0.16, 0.18)
@export var joint_color: Color = Color(0.42, 0.07, 0.05)
@export var eye_color: Color = Color(1.0, 0.25, 0.1)
@export var glow_color: Color = Color(1.0, 0.18, 0.08)
@export var preferred_theme: ArenaTheme
@export var model_scene: PackedScene
## Chỉ ghi đè màu vật liệu ngoài .glb khi bật; mặc định giữ nguyên vật liệu PBR sinh từ Blender.
@export var override_colors: bool = false

@export_group("Bộ chiêu")
@export var attacks: Array[BossAttack] = []
