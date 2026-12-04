class_name BossBar
extends Control
## Thanh máu boss ở đầu màn hình: hiện khi boss bắt đầu đuổi, ẩn khi boss mất dấu hoặc bị hạ.

@export var boss: Boss


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	if boss == null:
		return
	var bar := HealthBar.new()
	bar.health = boss.health
	bar.title = boss.display_name
	bar.fill_color = Color(0.6, 0.1, 0.1)
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bar)
	boss.engaged.connect(_set_shown.bind(true))
	boss.disengaged.connect(_set_shown.bind(false))
	boss.defeated.connect(_set_shown.bind(false))


func _set_shown(value: bool) -> void:
	visible = value
