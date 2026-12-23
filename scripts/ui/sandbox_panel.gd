class_name SandboxPanel
extends Control
## Bảng điều khiển Sandbox (F1): đổi chế độ Boss Rush/Sandbox, Reset Boss, Ép Phase 2,
## Bật/Tắt AI Boss, Hồi đầy & Reset Cooldown, Mở hết phép, Đổi 3 ArenaTheme, Đổi CharacterVariant.

@export var director: ArenaDirector
@export var player: Node3D
@export var match_overlay: MatchOverlay
@export var themes: Array[ArenaTheme] = []

var _panel: PanelContainer
var _mode_btn: Button
var _ai_toggle: CheckButton
var _dummy_toggle: CheckButton
var _boss_buttons: Array[Button] = []
var _team_btn: Button
var _build_btn: Button
var _open: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	set_open(false)
	if director:
		director.mode_changed.connect(_refresh_labels)
		director.state_changed.connect(_on_match_state_changed)
		director.boss_changed.connect(_refresh_labels)
		director.dummy_toggled.connect(_refresh_labels)


func _unhandled_input(event: InputEvent) -> void:
	var toggled := false
	if InputMap.has_action(&"sandbox") and event.is_action_pressed(&"sandbox"):
		toggled = true
	elif event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_F1:
			toggled = true
	if toggled:
		if not _open and _is_blocked():
			return
		set_open(not _open)
		get_viewport().set_input_as_handled()


func set_open(open: bool) -> void:
	if open and _is_blocked():
		return
	_open = open
	if _panel:
		_panel.visible = open
	_refresh_labels()
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _ai_toggle:
			_ai_toggle.grab_focus()
	elif not _other_ui_wants_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func is_open() -> bool:
	return _open


func _is_blocked() -> bool:
	if get_tree() and get_tree().paused:
		return true
	if match_overlay and match_overlay.is_open():
		return true
	if director and (director.state == ArenaDirector.MatchState.VICTORY or director.state == ArenaDirector.MatchState.DEFEAT):
		return true
	return false


func _other_ui_wants_mouse() -> bool:
	if _is_blocked():
		return true
	if player:
		var inv_ui := player.get_node_or_null("UI/InventoryUI") as InventoryUI
		if inv_ui and inv_ui.is_open():
			return true
	return false


func _on_match_state_changed(new_state: int) -> void:
	if _open and (new_state == ArenaDirector.MatchState.VICTORY or new_state == ArenaDirector.MatchState.DEFEAT):
		set_open(false)


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 0.0
	_panel.offset_left = -336.0
	_panel.offset_top = 12.0
	_panel.offset_right = -16.0
	_panel.offset_bottom = 12.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	box.custom_minimum_size = Vector2(288, 0)
	margin.add_child(box)

	var header := HBoxContainer.new()
	box.add_child(header)
	var title := Label.new()
	title.text = "Sandbox (F1)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 18)
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(set_open.bind(false))
	header.add_child(close_btn)

	_mode_btn = _add_button(box, "Chế độ: Boss Rush", _on_toggle_mode)
	_add_button(box, "Reset Boss", _on_reset_boss)
	_add_button(box, "Hỗn Chiến (3 Boss)", _on_raid)
	_add_button(box, "Ép Phase 2", _on_force_phase_2)

	_ai_toggle = CheckButton.new()
	_ai_toggle.text = "AI Boss"
	_ai_toggle.button_pressed = director.boss_ai_enabled if director else true
	_ai_toggle.focus_mode = Control.FOCUS_ALL
	_ai_toggle.toggled.connect(_on_ai_toggled)
	box.add_child(_ai_toggle)

	_dummy_toggle = CheckButton.new()
	_dummy_toggle.text = "Bia tập DPS"
	_dummy_toggle.button_pressed = director.dummy_enabled if director else false
	_dummy_toggle.focus_mode = Control.FOCUS_ALL
	_dummy_toggle.toggled.connect(_on_dummy_toggled)
	box.add_child(_dummy_toggle)

	_add_button(box, "Hồi đầy & Reset Cooldown", _on_heal_player)
	_add_button(box, "Mở hết phép", _on_unlock_spells)

	if director and not director.boss_profiles.is_empty():
		var boss_title := Label.new()
		boss_title.text = "Chọn Boss"
		box.add_child(boss_title)
		var boss_row := HBoxContainer.new()
		boss_row.add_theme_constant_override("separation", 6)
		box.add_child(boss_row)
		for i in director.boss_profiles.size():
			var prof := director.boss_profiles[i]
			if prof == null:
				continue
			var btn := Button.new()
			btn.text = prof.display_name
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.focus_mode = Control.FOCUS_ALL
			btn.toggle_mode = true
			btn.pressed.connect(_on_boss_selected.bind(i))
			boss_row.add_child(btn)
			_boss_buttons.append(btn)

	var theme_title := Label.new()
	theme_title.text = "Chủ đề Đấu trường"
	box.add_child(theme_title)
	for theme in themes:
		if theme == null:
			continue
		_add_button(box, theme.display_name, _on_theme_selected.bind(theme))

	var variant_title := Label.new()
	variant_title.text = "Biến thể Nhân vật"
	box.add_child(variant_title)
	_team_btn = _add_button(box, "Màu phe", _on_cycle_team)
	_build_btn = _add_button(box, "Dáng người", _on_cycle_build)


func _add_button(parent: VBoxContainer, label: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.focus_mode = Control.FOCUS_ALL
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _refresh_labels(_ignored: Variant = null, _ignored2: Variant = null) -> void:
	if _mode_btn and director:
		var mode_name: String = ["Sandbox", "Boss Rush", "Hỗn Chiến"][director.mode]
		_mode_btn.text = "Chế độ: %s (Đổi)" % mode_name
	if _ai_toggle and director:
		_ai_toggle.set_pressed_no_signal(director.boss_ai_enabled)
	if _dummy_toggle and director:
		_dummy_toggle.set_pressed_no_signal(director.dummy_enabled)
	if director:
		for i in _boss_buttons.size():
			_boss_buttons[i].set_pressed_no_signal(i == director.current_boss_index)
	var variant := _get_variant()
	if variant:
		if _team_btn:
			_team_btn.text = "Màu phe: %s" % variant.team_display_name()
		if _build_btn:
			_build_btn.text = "Dáng người: %s" % variant.build_display_name()


func _get_variant() -> CharacterVariant:
	if player == null:
		return null
	return player.get_node_or_null("Variant") as CharacterVariant


func _on_toggle_mode() -> void:
	if director == null:
		return
	var next := ArenaDirector.Mode.SANDBOX if director.mode == ArenaDirector.Mode.BOSS_RUSH else ArenaDirector.Mode.BOSS_RUSH
	director.set_mode(next)
	_refresh_labels()


func _on_reset_boss() -> void:
	if director:
		director.reset_encounter()


func _on_force_phase_2() -> void:
	if director:
		for b in director.active_bosses():
			b.force_phase_2()


func _on_raid() -> void:
	if director == null:
		return
	if director.mode == ArenaDirector.Mode.RAID:
		director.reset_encounter()
	else:
		director.set_mode(ArenaDirector.Mode.RAID)
	_refresh_labels()


func _on_ai_toggled(enabled: bool) -> void:
	if director:
		director.set_boss_ai_enabled(enabled)


func _on_dummy_toggled(enabled: bool) -> void:
	if director:
		director.set_dummy_enabled(enabled)


func _on_boss_selected(index: int) -> void:
	if director:
		director.select_boss(index, true)
		_refresh_labels()


func _on_heal_player() -> void:
	if director:
		director.heal_player_and_reset_cooldowns()


func _on_unlock_spells() -> void:
	if director:
		director.unlock_all_spells()


func _on_theme_selected(theme: ArenaTheme) -> void:
	if director:
		director.apply_theme(theme)


func _on_cycle_team() -> void:
	var variant := _get_variant()
	if variant:
		variant.cycle_team()
		_refresh_labels()


func _on_cycle_build() -> void:
	var variant := _get_variant()
	if variant:
		variant.cycle_build()
		_refresh_labels()
