class_name BossProfile
extends Resource
## Hồ sơ cấu hình một Boss (chỉ số, tạo hình, bộ chiêu, nội tại, điểm yếu và hành vi không chiến).

enum TraitKind { NONE, IRON_COLOSSUS, FROST_DOMAIN, SKY_SERAPH }

@export var id: StringName = &"iron_warden"
@export var display_name: String = "Thiết Khôi"
@export var max_health: float = 300.0
@export var model_scale: float = 1.6
@export var chase_speed: float = 3.2
@export var enraged_speed_multiplier: float = 1.4
@export_range(0.0, 1.0) var enrage_fraction: float = 0.5

@export_group("Nội tại & Điểm yếu")
@export var trait_kind: TraitKind = TraitKind.NONE
@export var poise_max: float = 120.0
@export var core_height: float = 0.0
@export var aerial_phase2: bool = false

@export_group("Màu & Tạo hình")
@export var body_color: Color = Color(0.17, 0.16, 0.18)
@export var joint_color: Color = Color(0.42, 0.07, 0.05)
@export var eye_color: Color = Color(1.0, 0.25, 0.1)
@export var glow_color: Color = Color(1.0, 0.18, 0.08)
@export var preferred_theme: ArenaTheme
## Màu vùng báo đòn; alpha 0 = theo `glow_color`.
@export var telegraph_color: Color = Color(0.0, 0.0, 0.0, 0.0)
@export var model_scene: PackedScene
@export var override_colors: bool = false

@export_group("Bộ chiêu")
@export var attacks: Array[BossAttack] = []
