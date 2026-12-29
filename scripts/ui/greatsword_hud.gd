class_name GreatswordHud
extends Control
## HUD riêng khi cầm đại kiếm: thanh Nộ (0..100) và 2 ô kỹ năng phím 1-2. Ẩn khi cầm gậy.

const CELL_SIZE := Vector2(108, 60)
const CELL_GAP := 10.0
const RAGE_HEIGHT := 14.0
const RAGE_GAP := 8.0
const BOTTOM_MARGIN := 20.0
const DIM_ALPHA := 0.4
const COOLDOWN_COLOR := Color(0, 0, 0, 0.6)
const CELL_BG := Color(0.08, 0.06, 0.05, 0.78)
const RAGE_COLOR := Color(0.95, 0.32, 0.14)

@export var loadout: Loadout
@export var rage: Rage
@export var stamina: Stamina
@export var skills: GreatswordSkills
@export var combat: PlayerCombat

const CHARGE_HEIGHT := 10.0
const CHARGE_TICKS := [0.41, 0.82]
const CHARGE_COLORS: Array[Color] = [
	Color(0.95, 0.72, 0.18),
	Color(1.0, 0.45, 0.10),
	Color(1.0, 0.96, 0.75),
]

var _rage_bar: ProgressBar
var _rage_label: Label
var _charge_bar: ProgressBar
var _charge_fill: StyleBoxFlat
var _cells: Array[Control] = []
var _overlays: Array[ColorRect] = []
var _asta_cell: Control
var _asta_glow: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	if loadout:
		loadout.changed.connect(_refresh)
	if rage:
		rage.changed.connect(_on_rage_changed)
	if stamina:
		stamina.changed.connect(func(_c: float, _m: float) -> void: _refresh())
	if combat and combat.has_signal(&"greatsword_charge_progress"):
		combat.connect(&"greatsword_charge_progress", _on_charge_progress)
	if skills and skills.has_signal(&"black_asta_changed"):
		skills.connect(&"black_asta_changed", func(_active: bool) -> void: _refresh())
	_refresh()


func _process(_delta: float) -> void:
	if not visible:
		return
	for i in GreatswordSkills.SKILL_COUNT:
		var cd := skills.cooldown_left(i) if skills else 0.0
		var frac := clampf(cd / GreatswordSkills.COOLDOWNS[i], 0.0, 1.0)
		var h := CELL_SIZE.y * frac
		_overlays[i].size.y = h
		_overlays[i].position.y = CELL_SIZE.y - h
		_cells[i].modulate.a = 1.0 if _is_usable(i) else DIM_ALPHA
	if _asta_cell:
		var active := skills != null and skills.is_black_asta()
		var ready_asta := rage != null and rage.current >= GreatswordSkills.BLACK_ASTA_MIN_RAGE
		_asta_cell.modulate.a = 1.0 if (active or ready_asta) else DIM_ALPHA
		if _asta_glow:
			_asta_glow.visible = active
			if active:
				_asta_glow.color.a = 0.38 + 0.24 * sin(float(Time.get_ticks_msec()) * 0.012)


func _is_usable(i: int) -> bool:
	var enough_rage := rage == null or rage.current >= GreatswordSkills.RAGE_COSTS[i]
	var enough_stam := stamina == null or stamina.current >= GreatswordSkills.STAMINA_COSTS[i]
	return enough_rage and enough_stam


func _build() -> void:
	var total_slots := GreatswordSkills.SKILL_COUNT + 1
	var width := CELL_SIZE.x * total_slots + CELL_GAP * (total_slots - 1)
	var total_h := CHARGE_HEIGHT + RAGE_GAP + RAGE_HEIGHT + RAGE_GAP + CELL_SIZE.y
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -width * 0.5
	offset_right = width * 0.5
	offset_top = -(total_h + BOTTOM_MARGIN)
	offset_bottom = -BOTTOM_MARGIN

	var vbox := VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_theme_constant_override("separation", int(RAGE_GAP))
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vbox)

	_charge_bar = ProgressBar.new()
	_charge_bar.show_percentage = false
	_charge_bar.custom_minimum_size = Vector2(width, CHARGE_HEIGHT)
	_charge_bar.max_value = 1.0
	_charge_bar.step = 0.0
	_charge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_charge_bar.visible = false
	_charge_fill = StyleBoxFlat.new()
	_charge_fill.bg_color = CHARGE_COLORS[0]
	var charge_bg := StyleBoxFlat.new()
	charge_bg.bg_color = Color(0, 0, 0, 0.72)
	_charge_bar.add_theme_stylebox_override("fill", _charge_fill)
	_charge_bar.add_theme_stylebox_override("background", charge_bg)
	for tick: float in CHARGE_TICKS:
		var div := ColorRect.new()
		div.color = Color(0.05, 0.05, 0.05, 0.9)
		div.mouse_filter = Control.MOUSE_FILTER_IGNORE
		div.anchor_left = tick
		div.anchor_right = tick
		div.anchor_top = 0.0
		div.anchor_bottom = 1.0
		div.offset_left = -1.0
		div.offset_right = 1.0
		_charge_bar.add_child(div)
	vbox.add_child(_charge_bar)

	_rage_bar = ProgressBar.new()
	_rage_bar.show_percentage = false
	_rage_bar.custom_minimum_size = Vector2(width, RAGE_HEIGHT)
	_rage_bar.max_value = Rage.MAX_RAGE
	_rage_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = RAGE_COLOR
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.65)
	_rage_bar.add_theme_stylebox_override("fill", fill)
	_rage_bar.add_theme_stylebox_override("background", bg)
	vbox.add_child(_rage_bar)

	_rage_label = Label.new()
	_rage_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rage_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rage_label.add_theme_font_size_override("font_size", 11)
	_rage_bar.add_child(_rage_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(CELL_GAP))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(row)
	for i in GreatswordSkills.SKILL_COUNT:
		var cell := _build_cell(i)
		row.add_child(cell)
		_cells.append(cell)
	_asta_cell = _build_black_asta_cell()
	row.add_child(_asta_cell)


func _build_black_asta_cell() -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = CELL_SIZE
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.color = Color(0.11, 0.03, 0.05, 0.84)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(back)
	_asta_glow = ColorRect.new()
	_asta_glow.color = Color(0.92, 0.08, 0.22, 0.45)
	_asta_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_asta_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_asta_glow.visible = false
	cell.add_child(_asta_glow)
	var key := Label.new()
	key.text = "E  (%d Nộ)" % int(GreatswordSkills.BLACK_ASTA_MIN_RAGE)
	key.position = Vector2(6, 2)
	key.add_theme_font_size_override("font_size", 11)
	key.add_theme_color_override("font_color", Color(1.0, 0.42, 0.48))
	cell.add_child(key)
	var title := Label.new()
	title.text = "Black Asta"
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_top = 18.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.98, 0.82, 0.86))
	cell.add_child(title)
	return cell


func _build_cell(idx: int) -> Control:
	var cell := Control.new()
	cell.custom_minimum_size = CELL_SIZE
	cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := ColorRect.new()
	back.color = CELL_BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(back)
	var key := Label.new()
	key.text = "%d  (%d Nộ)" % [idx + 1, int(GreatswordSkills.RAGE_COSTS[idx])]
	key.position = Vector2(6, 2)
	key.add_theme_font_size_override("font_size", 11)
	cell.add_child(key)
	var title := Label.new()
	title.text = GreatswordSkills.SKILL_NAMES[idx]
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_top = 18.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cell.add_child(title)
	var overlay := ColorRect.new()
	overlay.color = COOLDOWN_COLOR
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.size = Vector2(CELL_SIZE.x, 0.0)
	overlay.position = Vector2(0.0, CELL_SIZE.y)
	cell.add_child(overlay)
	_overlays.append(overlay)
	return cell


func _on_charge_progress(ratio: float, tier: int) -> void:
	if not _charge_bar:
		return
	if tier <= 0:
		_charge_bar.visible = false
		_charge_bar.value = 0.0
		return
	_charge_bar.visible = true
	_charge_bar.value = clampf(ratio, 0.0, 1.0)
	_charge_fill.bg_color = CHARGE_COLORS[clampi(tier - 1, 0, CHARGE_COLORS.size() - 1)]


func _on_rage_changed(cur: float, maximum: float) -> void:
	if _rage_bar:
		_rage_bar.max_value = maximum
		_rage_bar.value = cur
	if _rage_label:
		_rage_label.text = "Nộ %d / %d" % [int(cur), int(maximum)]
	_refresh()


func _refresh() -> void:
	var item: ItemData = loadout.main_weapon() if loadout else null
	visible = item != null and item.two_handed_heavy
	if rage and _rage_bar:
		_rage_bar.value = rage.current
		_rage_label.text = "Nộ %d / %d" % [int(rage.current), int(rage.max_rage)]
	for i in _cells.size():
		_cells[i].modulate.a = 1.0 if _is_usable(i) else DIM_ALPHA
	if _asta_cell:
		var active := skills != null and skills.is_black_asta()
		var ready_asta := rage != null and rage.current >= GreatswordSkills.BLACK_ASTA_MIN_RAGE
		_asta_cell.modulate.a = 1.0 if (active or ready_asta) else DIM_ALPHA
		if _asta_glow:
			_asta_glow.visible = active
