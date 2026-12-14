class_name DamageNumbers
extends Control
## Hiển thị số sát thương nổi ngắn trên màn hình bằng `Camera3D.unproject_position()` rồi mờ dần.

const FLOAT_PIXELS := 46.0
const DURATION := 0.75
const HIT_HEIGHT := 2.0

const COLOR_NORMAL := Color(1.0, 0.96, 0.86)
const COLOR_HEAVY := Color(0.55, 0.9, 1.0)
const COLOR_PUNISH := Color(1.0, 0.48, 0.22)

@export var boss: Boss:
	set(value):
		boss = value
		if is_inside_tree():
			_bind_boss_internal(value)

var _bound: Boss
var _bound_dummy: Node3D
var _dummy_health: Health


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if boss:
		_bind_boss_internal(boss)


func bind_boss(new_boss: Boss) -> void:
	boss = new_boss
	if is_inside_tree():
		_bind_boss_internal(new_boss)


func bind_dummy(dummy: Node3D) -> void:
	if is_instance_valid(_dummy_health) and _dummy_health.damaged.is_connected(_on_dummy_damaged):
		_dummy_health.damaged.disconnect(_on_dummy_damaged)
	_bound_dummy = dummy
	_dummy_health = dummy.get_node_or_null("Health") as Health if is_instance_valid(dummy) else null
	if _dummy_health and not _dummy_health.damaged.is_connected(_on_dummy_damaged):
		_dummy_health.damaged.connect(_on_dummy_damaged)


func _on_dummy_damaged(amount: float, _source: Node) -> void:
	if amount <= 0.0 or not is_instance_valid(_bound_dummy):
		return
	var pos := _bound_dummy.global_position + Vector3(
		randf_range(-0.3, 0.3),
		1.65 + randf_range(-0.15, 0.25),
		randf_range(-0.3, 0.3)
	)
	show_damage(amount, pos, false)


func _bind_boss_internal(new_boss: Boss) -> void:
	if _bound == new_boss and is_instance_valid(_bound):
		return
	if is_instance_valid(_bound) and _bound.health and _bound.health.damaged.is_connected(_on_boss_damaged):
		_bound.health.damaged.disconnect(_on_boss_damaged)
	_bound = new_boss
	if is_instance_valid(_bound) and _bound.health:
		_bound.health.damaged.connect(_on_boss_damaged)


func _on_boss_damaged(amount: float, _source: Node) -> void:
	if amount <= 0.0 or not is_instance_valid(_bound):
		return
	var is_punish := _bound.health != null and _bound.health.damage_multiplier > 1.01
	var pos := _bound.global_position + Vector3(
		randf_range(-0.4, 0.4),
		HIT_HEIGHT + randf_range(-0.2, 0.35),
		randf_range(-0.4, 0.4)
	)
	show_damage(amount, pos, is_punish)


func show_damage(amount: float, world_pos: Vector3, is_punish: bool = false) -> Label:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(world_pos):
		return null
	var screen_pos := cam.unproject_position(world_pos)
	var label := Label.new()
	label.text = "%d%s" % [maxi(roundi(amount), 1), "!" if is_punish else ""]
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var heavy := amount >= ImpactTier.HEAVY_FROM
	var size := 30 if is_punish else (26 if heavy else 20)
	var tint := COLOR_PUNISH if is_punish else (COLOR_HEAVY if heavy else COLOR_NORMAL)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.08, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	var jitter := Vector2(randf_range(-36.0, 36.0), randf_range(-16.0, 10.0))
	label.position = screen_pos + jitter - Vector2(40.0, 16.0)
	label.custom_minimum_size = Vector2(80.0, 32.0)
	label.pivot_offset = Vector2(40.0, 16.0)
	label.scale = Vector2(1.3, 1.3)
	add_child(label)

	var tw := label.create_tween().set_parallel(true)
	tw.tween_property(label, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "position:y", label.position.y - FLOAT_PIXELS, DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "modulate:a", 0.0, 0.35).set_delay(DURATION - 0.35)
	tw.chain().tween_callback(label.queue_free)
	return label
