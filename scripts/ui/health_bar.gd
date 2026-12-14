class_name HealthBar
extends Control
## Thanh máu: tên + số máu + thanh. Chỉ lắng nghe signal `changed` của Health.

@export var health: Health
## Dùng cho thanh thể lực: nếu không gán `health` thì đọc từ đây.
@export var stamina: Stamina
## Dùng cho thanh mana: nếu không gán `health` và `stamina` thì đọc từ đây.
@export var mana: Mana
@export var title: String = ""
@export var fill_color: Color = Color(0.78, 0.16, 0.16)

var _label: Label
var _bar: ProgressBar
var _fill_style: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_label = Label.new()
	box.add_child(_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 16)
	_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill_style = StyleBoxFlat.new()
	_fill_style.bg_color = fill_color
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0, 0, 0, 0.55)
	_bar.add_theme_stylebox_override("fill", _fill_style)
	_bar.add_theme_stylebox_override("background", background)
	box.add_child(_bar)
	if health:
		health.changed.connect(_on_changed)
		_on_changed(health.current, health.max_health)
	elif stamina:
		stamina.changed.connect(_on_changed)
		_on_changed(stamina.current, stamina.max_stamina)
	elif mana:
		mana.changed.connect(_on_changed)
		_on_changed(mana.current, mana.max_mana)


func set_fill_color(color: Color) -> void:
	fill_color = color
	if _fill_style:
		_fill_style.bg_color = color


func set_title(new_title: String) -> void:
	title = new_title
	if _bar and _label:
		_on_changed(_bar.value, _bar.max_value)


func _on_changed(current: float, maximum: float) -> void:
	_bar.max_value = maximum
	_bar.value = current
	_label.text = "%s  %d / %d" % [title, ceili(current), ceili(maximum)]
