class_name Toast
extends Label
## Dòng chữ nhắc ngắn ở cuối màn hình, tự mờ dần. Nối signal bất kỳ có một chuỗi vào `show_message`.

@export var duration: float = 2.2

var _tween: Tween


func _ready() -> void:
	text = ""
	modulate.a = 0.0


func show_message(message: String) -> void:
	text = message
	modulate.a = 1.0
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_interval(duration)
	_tween.tween_property(self, "modulate:a", 0.0, 0.4)
