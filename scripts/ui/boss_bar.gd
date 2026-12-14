class_name BossBar
extends Control
## Thanh máu boss ở đầu màn hình: hiện khi boss bắt đầu đuổi, ẩn khi boss mất dấu hoặc bị hạ.

@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)

var _bar: HealthBar
var _bound: Boss


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_bar = HealthBar.new()
	_bar.fill_color = Color(0.6, 0.1, 0.1)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bar)
	if boss:
		_bind_boss_internal(boss)


func bind_boss(new_boss: Boss) -> void:
	boss = new_boss
	if is_inside_tree():
		_bind_boss_internal(new_boss)


func _bind_boss_internal(new_boss: Boss) -> void:
	if _bound == new_boss and is_instance_valid(_bound):
		return
	_disconnect_bound()
	_bound = new_boss
	visible = false
	if not is_instance_valid(_bound):
		return
	if _bar:
		_bar.health = _bound.health
		_sync_from_boss()
		if _bar.has_method(&"_ready"):
			_bar.health.changed.connect(_bar._on_changed)
			_bar._on_changed(_bar.health.current, _bar.health.max_health)
	_bound.engaged.connect(_on_engaged)
	_bound.disengaged.connect(_on_disengaged)
	_bound.defeated.connect(_on_defeated)
	_bound.profile_applied.connect(_on_profile_applied)


func _disconnect_bound() -> void:
	if is_instance_valid(_bound):
		if _bar and _bound.health and _bound.health.changed.is_connected(_bar._on_changed):
			_bound.health.changed.disconnect(_bar._on_changed)
		if _bound.engaged.is_connected(_on_engaged):
			_bound.engaged.disconnect(_on_engaged)
		if _bound.disengaged.is_connected(_on_disengaged):
			_bound.disengaged.disconnect(_on_disengaged)
		if _bound.defeated.is_connected(_on_defeated):
			_bound.defeated.disconnect(_on_defeated)
		if _bound.profile_applied.is_connected(_on_profile_applied):
			_bound.profile_applied.disconnect(_on_profile_applied)
	_bound = null


func _sync_from_boss() -> void:
	if _bar == null or not is_instance_valid(_bound):
		return
	_bar.set_fill_color(_bound.glow_color.darkened(0.3))
	_bar.set_title(_bound.display_name)
	if _bound.health:
		_bar._on_changed(_bound.health.current, _bound.health.max_health)


func _on_profile_applied(_p: BossProfile) -> void:
	_sync_from_boss()


func _on_engaged() -> void:
	visible = true


func _on_disengaged() -> void:
	visible = false


func _on_defeated() -> void:
	visible = false
