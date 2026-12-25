class_name MatchOverlay
extends Control
## Màn hình kết thúc trận ("ĐÃ HẠ GỤC" / "GỤC NGÃ"): hiện thời gian, sát thương, nút Đấu lại và Chuyển Sandbox.

## Trễ trước khi hiện bảng, để kịp thấy đòn kết liễu / cú ngã (giây).
const VICTORY_DELAY := 1.5
const DEFEAT_DELAY := 1.0

@export var director: ArenaDirector

var _ticket: int = 0  # đổi mỗi lần trận đổi trạng thái; bảng hẹn từ trước bị hủy

var _dim: ColorRect
var _panel_root: CenterContainer
var _title_label: Label
var _stats_label: Label
var _next_boss_btn: Button
var _rematch_btn: Button
var _sandbox_btn: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_set_shown(false)
	if director:
		director.state_changed.connect(_on_state_changed)


func _build() -> void:
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.02, 0.04, 0.58)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_dim)

	_panel_root = CenterContainer.new()
	_panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_root)

	var panel := PanelContainer.new()
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)
	_panel_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(340, 0)
	margin.add_child(box)

	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 32)
	box.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stats_label.add_theme_font_size_override("font_size", 18)
	box.add_child(_stats_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)

	_next_boss_btn = Button.new()
	_next_boss_btn.text = "Boss tiếp theo"
	_next_boss_btn.custom_minimum_size = Vector2(150, 38)
	_next_boss_btn.focus_mode = Control.FOCUS_ALL
	_next_boss_btn.pressed.connect(_on_next_boss_pressed)
	buttons.add_child(_next_boss_btn)

	_rematch_btn = Button.new()
	_rematch_btn.text = "Đấu lại"
	_rematch_btn.custom_minimum_size = Vector2(140, 38)
	_rematch_btn.focus_mode = Control.FOCUS_ALL
	_rematch_btn.pressed.connect(_on_rematch_pressed)
	buttons.add_child(_rematch_btn)

	_sandbox_btn = Button.new()
	_sandbox_btn.text = "Chuyển Sandbox"
	_sandbox_btn.custom_minimum_size = Vector2(160, 38)
	_sandbox_btn.focus_mode = Control.FOCUS_ALL
	_sandbox_btn.pressed.connect(_on_sandbox_pressed)
	buttons.add_child(_sandbox_btn)


func _on_state_changed(new_state: int) -> void:
	_ticket += 1
	_set_shown(false)
	if new_state != ArenaDirector.MatchState.VICTORY and new_state != ArenaDirector.MatchState.DEFEAT:
		return
	var victory := new_state == ArenaDirector.MatchState.VICTORY
	var has_next := _fill_result(victory)  # chốt số liệu ngay, vùng cháy còn lại vẫn đốt Boss sau đó
	var ticket := _ticket
	# process_always = false: mở menu tạm dừng thì độ trễ cũng dừng.
	await get_tree().create_timer(VICTORY_DELAY if victory else DEFEAT_DELAY, false).timeout
	if ticket != _ticket:
		return
	_set_shown(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if has_next and _next_boss_btn:
		_next_boss_btn.grab_focus()
	elif _rematch_btn:
		_rematch_btn.grab_focus()


## Điền tiêu đề và số liệu. Trả true nếu có nút "Boss tiếp theo".
func _fill_result(victory: bool) -> bool:
	var is_boss_rush := director != null and director.mode == ArenaDirector.Mode.BOSS_RUSH
	var has_next := victory and is_boss_rush and director.has_next_boss()
	if _next_boss_btn:
		_next_boss_btn.visible = has_next
	if _rematch_btn:
		_rematch_btn.text = "Đấu lại Hư Không Khôi" if not victory and director.void_phase else "Đấu lại"
	if victory and is_boss_rush and not has_next and director.boss_profiles.size() > 1:
		_title_label.text = "HOÀN THÀNH BOSS RUSH"
	else:
		_title_label.text = "ĐÃ HẠ GỤC" if victory else "GỤC NGÃ"
	_title_label.add_theme_color_override("font_color",
		Color(1.0, 0.85, 0.35) if victory else Color(0.95, 0.28, 0.25))
	var t := director.elapsed_time if director else 0.0
	var dmg := director.damage_dealt if director else 0.0
	_stats_label.text = "Thời gian: %.1f s   ·   Sát thương: %d" % [t, roundi(dmg)]
	if not victory and director:
		_stats_label.text += "\n" + _remaining_health_text()
	return has_next


## Máu còn lại của từng Boss còn sống; Hỗn Chiến thêm số con đã hạ (xác đã hạ tự giải phóng).
func _remaining_health_text() -> String:
	var lines := PackedStringArray()
	var alive := 0
	for member in director.active_bosses():
		if member.health and not member.health.is_dead:
			alive += 1
			# ceili: Boss còn sống không bao giờ hiện 0%.
			lines.append("%s còn %d%% máu" % [member.display_name, ceili(member.health.fraction() * 100.0)])
	if director.mode == ArenaDirector.Mode.RAID and not director.void_phase:
		var total := director.boss_profiles.size()
		lines.append("Đã hạ %d/%d" % [total - alive, total])
	return "\n".join(lines)


func is_open() -> bool:
	return _panel_root != null and _panel_root.visible


func _set_shown(shown: bool) -> void:
	_dim.visible = shown
	_panel_root.visible = shown


func _on_next_boss_pressed() -> void:
	_set_shown(false)
	if director:
		director.advance_next_boss()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_rematch_pressed() -> void:
	_set_shown(false)
	if director:
		director.retry()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_sandbox_pressed() -> void:
	_set_shown(false)
	if director:
		director.set_mode(ArenaDirector.Mode.SANDBOX)
		director.reset_encounter()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
