class_name DamageFlash
extends ColorRect
## Nháy đỏ mờ toàn màn hình khi người chơi bị trúng đòn.

@export var health: Health
@export var strength: float = 0.35


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(0.8, 0.05, 0.05, 0.0)
	if health:
		health.damaged.connect(_on_damaged)


func _on_damaged(_amount: float, _source: Node) -> void:
	color.a = strength
	create_tween().tween_property(self, "color:a", 0.0, 0.35)
