class_name ArenaTheme
extends Resource
## Chủ đề thị giác & bố cục kiến trúc cho đấu trường: màu đá/sàn, vòng cổ ngữ, đuốc, bầu trời, sương và quy mô sân.

enum Layout { TWILIGHT_RUINS, FROST_SANCTUM, EMBER_CITADEL }

@export var display_name: String = "Tàn tích Chạng vạng"
@export var layout: Layout = Layout.TWILIGHT_RUINS
@export_range(24.0, 75.0, 1.0) var arena_radius: float = 44.0
## Bán kính vòng 3 cụm che chắn cho sân rộng (chỉ bố cục TWILIGHT_RUINS); 0 = không có.
@export var outer_cover_radius: float = 0.0
@export var floor_color: Color = Color(0.62, 0.63, 0.69)
@export var stone_color: Color = Color(0.55, 0.56, 0.62)
@export var rune_glow_color: Color = Color(0.35, 0.72, 1.0)
@export var secondary_glow_color: Color = Color(0.45, 0.78, 1.0)
@export var torch_color: Color = Color(1.0, 0.62, 0.30)
@export var sky_top_color: Color = Color(0.10, 0.15, 0.30)
@export var sky_horizon_color: Color = Color(0.32, 0.42, 0.60)
@export var sun_color: Color = Color(1.0, 0.88, 0.72)
@export var sun_energy: float = 1.25
@export var fog_color: Color = Color(0.34, 0.44, 0.62)
@export var fog_density: float = 0.0025
@export var ambient_particle_color: Color = Color(0.75, 0.85, 1.0, 0.55)
